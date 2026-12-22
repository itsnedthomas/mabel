import { type AppleBook, type CatalogueResult, bestTitle, covers, lookUp, searchApple } from "./catalogue.js";
import { type WebBook, checkOnWeb, readCover, settleDate } from "./claude.js";
import { ApiError } from "./errors.js";
import { log } from "./log.js";
import { type Named, agreedDate } from "./match.js";
import type { Book } from "./validate.js";

export type Identified =
  | { status: "recognised"; book: Book & { artwork?: string[] } }
  | { status: "unrecognised"; reason: "not_a_book" | "unsure" | "no_match" };

const unrecognised = (reason: "not_a_book" | "unsure" | "no_match"): Identified => ({ status: "unrecognised", reason });

/**
 * With `quick`, a book Apple Books knows is returned straight away without its date and pages, which take several
 * seconds more: the app asks `findDetails` for those while the page is already open.
 */
export async function identifyBook(image: string, signal: AbortSignal, quick = false): Promise<Identified> {
  const cover = await readCover(image, signal);
  if (!cover.isBookCover) return unrecognised("not_a_book");
  const title = cover.title?.trim();
  if (cover.confidence === "low" || !title) return unrecognised("unsure");
  const read = { title, subtitle: cover.subtitle?.trim() || null, author: cover.author?.trim() || null };

  // A title alone isn't enough to trust a catalogue match, so with no author the web goes first.
  let web: WebBook | null = null;
  if (!read.author) {
    web = await checkOnWeb(read, null, signal);
    if (!web) return unrecognised("no_match");
  }
  const book: Named = { ...read, author: read.author ?? web?.author ?? "" };

  let apple: AppleBook[] | undefined;
  if (quick) {
    apple = await searchApple(book, signal);
    if (apple.length) {
      return {
        status: "recognised",
        book: {
          title: bestTitle(book, apple) ?? book.title,
          author: fullAuthor(book.author, apple[0]?.author ?? null),
          description: apple.find((entry) => entry.description)?.description ?? null,
          releaseDate: null,
          pages: null,
          artwork: covers(apple),
        },
      };
    }
  }

  const catalogue = await lookUp(book, signal, apple);
  if (!catalogue.matched && !web) {
    web = await checkOnWeb(read, null, signal);
    if (!web) return unrecognised("no_match");
  }

  const details = await settleDetails(book, catalogue, web, signal);
  return {
    status: "recognised",
    book: {
      title: catalogue.title ?? web?.title ?? book.title,
      author: fullAuthor(book.author, catalogue.author),
      description: catalogue.description,
      ...details,
    },
  };
}

/** The date and pages of a book already known to be real. */
export async function findDetails(book: { title: string; author: string }, signal: AbortSignal) {
  const named: Named = { title: book.title, subtitle: null, author: book.author };
  // The American covers, in case the book in hand isn't a British edition.
  const american = searchApple(named, AbortSignal.any([signal, AbortSignal.timeout(6_000)]), ["us"]);
  const details = await settleDetails(named, await lookUp(named, signal), null, signal);
  return { ...details, artwork: covers(await american) };
}

/** Fills in the date and pages. The book is already known to be real, so a failure here only leaves gaps. */
async function settleDetails(book: Named, catalogue: CatalogueResult, web: WebBook | null, signal: AbortSignal) {
  let releaseDate = agreedDate(catalogue.dates);
  let pages = catalogue.pages;
  try {
    if (!pages && !web) web = await checkOnWeb(book, catalogue.dates, signal);
    pages ??= web?.pages ?? null;
    releaseDate ??= web?.releaseDate ?? null;

    const { apple, firstYear } = catalogue.dates;
    if (!releaseDate && (apple.length || firstYear)) releaseDate = await settleDate(book, catalogue.dates, signal);
  } catch (error) {
    log("details_incomplete", { code: error instanceof ApiError ? error.reason : "unexpected" });
  }
  return { releaseDate, pages };
}

/** Covers sometimes print only a surname; the catalogue has the rest. */
const fullAuthor = (printed: string, catalogued: string | null) =>
  catalogued && !printed.includes(" ") ? catalogued : printed;
