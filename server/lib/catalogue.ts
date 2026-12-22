import { log } from "./log.js";
import {
  type DateEvidence, type Named, commonPages, mainTitle, normalise, parseDate, people, plausiblePages, sameBook,
} from "./match.js";

const ATTEMPT_MS = 5_000;
/** Open Library can hang for minutes; past this the scan carries on with whatever it has. */
const TOTAL_MS = 9_000;
const RETRY_PAUSE_MS = 400;
const MAX_DESCRIPTION = 1_500;

export type AppleBook = {
  title: string; author: string; releaseDate: string | null; description: string | null; artwork: string | null;
};
type LibraryBook = {
  title: string; subtitle: string | null; author: string;
  firstYear: number | null; editions: string[]; pages: number | null;
};

export type CatalogueResult = {
  matched: boolean;
  title: string | null;
  author: string | null;
  description: string | null;
  pages: number | null;
  dates: DateEvidence;
};

/** Asks both catalogues at once. Either may be down: that side just comes back empty. */
export async function lookUp(book: Named, signal: AbortSignal, known?: AppleBook[]): Promise<CatalogueResult> {
  const limited = AbortSignal.any([signal, AbortSignal.timeout(TOTAL_MS)]);
  const [apple, library] = await Promise.all([known ?? searchApple(book, limited), searchOpenLibrary(book, limited)]);

  return {
    matched: apple.length > 0 || library !== null,
    title: bestTitle(book, [...apple, ...(library ? [library] : [])]),
    author: apple[0]?.author ?? library?.author ?? null,
    description: apple.find((entry) => entry.description)?.description ?? null,
    pages: library?.pages ?? null,
    dates: {
      apple: apple.flatMap((entry) => entry.releaseDate ?? []),
      editions: library?.editions ?? [],
      firstYear: library?.firstYear ?? null,
    },
  };
}

/** The catalogue's own spelling of the title, without its subtitle. */
export function bestTitle(book: Named, entries: { title: string }[]): string | null {
  const wanted = normalise(book.title), names = entries.map((entry) => mainTitle(entry.title));
  return names.find((name) => normalise(name) === wanted) ?? names[0] ?? null;
}

// ----------------------------------------------------------- Apple Books

export async function searchApple(book: Named, signal: AbortSignal, countries = ["gb", "us"]): Promise<AppleBook[]> {
  for (const country of countries) {
    const url = new URL("https://itunes.apple.com/search");
    url.search = new URLSearchParams({
      term: `${book.title} ${people(book.author)[0] ?? book.author}`,
      entity: "ebook", country, limit: "10",
    }).toString();
    const data = await getJson("apple", url, signal);
    const found = list(data?.results)
      .map((entry) => ({
        title: text(entry.trackName) ?? "",
        author: text(entry.artistName) ?? "",
        releaseDate: text(entry.releaseDate)?.slice(0, 10) ?? null,
        description: plainDescription(text(entry.description)),
        artwork: coverUrl(text(entry.artworkUrl100)),
      }))
      .filter((entry) => sameBook(book, entry));
    if (found.length) return found;
  }
  return [];
}

/** The full-size picture behind Apple's thumbnail. */
function coverUrl(thumbnail: string | null): string | null {
  if (!thumbnail || !/^https:\/\/[\w.-]+\.mzstatic\.com\/.+\/100x100bb\.jpg$/.test(thumbnail)) return null;
  return thumbnail.replace(/100x100bb\.jpg$/, "1000x1000bb.jpg");
}

export const covers = (books: AppleBook[]) => [...new Set(books.flatMap((book) => book.artwork ?? []))].slice(0, 6);

export function plainDescription(html: string | null): string | null {
  if (!html) return null;
  const plain = html
    .replace(/<br\s*\/?>|<\/p>/gi, "\n")
    .replace(/<[^>]*>/g, "")
    .replace(/&nbsp;|&#160;/g, " ")
    .replace(/&quot;/g, '"')
    .replace(/&#39;|&apos;/g, "'")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&amp;/g, "&")
    .replace(/[ \t]+/g, " ")
    .replace(/\s*\n\s*/g, "\n")
    .trim();
  if (plain.length <= MAX_DESCRIPTION) return plain || null;
  return `${plain.slice(0, MAX_DESCRIPTION).replace(/\s+\S*$/, "")}…`;
}

// ---------------------------------------------------------- Open Library

async function searchOpenLibrary(book: Named, signal: AbortSignal): Promise<LibraryBook | null> {
  const url = new URL("https://openlibrary.org/search.json");
  url.search = new URLSearchParams({
    title: mainTitle(book.title),
    author: people(book.author)[0] ?? book.author,
    limit: "5",
    fields: "key,title,subtitle,author_name,first_publish_year,number_of_pages_median,edition_count,publish_date",
  }).toString();
  const data = await getJson("open_library", url, signal);

  const [best] = list(data?.docs)
    .map((doc) => ({
      key: text(doc.key) ?? "",
      title: text(doc.title) ?? "",
      subtitle: text(doc.subtitle),
      author: strings(doc.author_name).join(", "),
      firstYear: typeof doc.first_publish_year === "number" ? doc.first_publish_year : null,
      editions: strings(doc.publish_date).flatMap((date) => parseDate(date) ?? []),
      median: doc.number_of_pages_median,
      count: typeof doc.edition_count === "number" ? doc.edition_count : 0,
    }))
    .filter((doc) => sameBook(book, doc))
    .sort((a, b) => b.count - a.count);
  if (!best) return null;

  // One after the other, never side by side: Open Library refuses parallel requests.
  const pages = await commonEditionPages(best, signal);
  return { ...best, pages: pages ?? (plausiblePages(best.median) ? best.median : null) };
}

async function commonEditionPages(work: { key: string; title: string }, signal: AbortSignal) {
  if (!/^\/works\/OL\d+W$/.test(work.key)) return null;
  const url = new URL(`https://openlibrary.org${work.key}/editions.json?limit=100`);
  const data = await getJson("open_library_editions", url, signal, { retry: false });
  const english = list(data?.entries).filter((edition) => {
    const languages = list(edition.languages).map((language) => language.key);
    return languages.length
      ? languages.includes("/languages/eng")
      : normalise(text(edition.title) ?? "") === normalise(work.title);
  });
  return commonPages(english.map((edition) => edition.number_of_pages).filter(plausiblePages));
}

// --------------------------------------------------------------- helpers

type Json = Record<string, unknown>;

async function getJson(name: string, url: URL, signal: AbortSignal, { retry = true } = {}): Promise<Json | null> {
  const startedAt = Date.now();
  let failure = "timeout";
  for (let attempt = 0; attempt < (retry ? 2 : 1); attempt += 1) {
    if (attempt) await new Promise((resolve) => setTimeout(resolve, RETRY_PAUSE_MS));
    if (signal.aborted) break;
    try {
      const response = await fetch(url, {
        headers: { "user-agent": "book-lookup/1.0", accept: "application/json" },
        signal: AbortSignal.any([signal, AbortSignal.timeout(ATTEMPT_MS)]),
      });
      if (response.ok) return (await response.json()) as Json;
      failure = String(response.status);
      await response.body?.cancel();
    } catch (error) {
      // Refused, timed out or not JSON: try once more, then do without this catalogue.
      failure = error instanceof Error ? error.name : "unknown";
    }
  }
  log("catalogue_down", { code: `${name}_${failure}`, ms: Date.now() - startedAt });
  return null;
}

const list = (value: unknown): Json[] =>
  Array.isArray(value) ? value.filter((item): item is Json => typeof item === "object" && item !== null) : [];
const text = (value: unknown) => (typeof value === "string" && value.trim() ? value.trim() : null);
const strings = (value: unknown) =>
  Array.isArray(value) ? value.filter((item): item is string => typeof item === "string") : [];
