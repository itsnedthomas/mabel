/** What was read off a cover, or confirmed on the web. */
export type Named = { title: string; subtitle: string | null; author: string };

const LETTERS: Record<string, string> = { ø: "o", æ: "ae", œ: "oe", ß: "ss", ł: "l", đ: "d" };

export function normalise(text: string): string {
  return text
    .normalize("NFKD")
    .replace(/\p{M}/gu, "")
    .toLowerCase()
    .replace(/[øæœßłđ]/g, (letter) => LETTERS[letter] ?? letter)
    .replace(/['’‘`]/g, "")
    .replace(/&/g, " and ")
    .replace(/[^\p{L}\p{N}]+/gu, " ")
    .trim();
}

// ---------------------------------------------------------------- titles

/** Books about, or cut down from, another book. A real match has these words on both sides or neither. */
const DERIVATIVE = new RegExp(
  [
    "summary", "summaries", "summarized", "summarised", "study guide", "study notes", "workbook", "companion",
    "cliffsnotes", "sparknotes", "supersummary", "digest", "insights", "commentary", "trivia", "analysis",
    "key takeaways", "unofficial", "journal", "calendar", "planner", "teachers guide", "lesson plans?",
    "box(?:ed)? set", "(?:books?|copy) (?:collection )?set", "collection set", "bundle", "omnibus",
    "for teens", "for kids", "for children", "young readers?", "abridged", "graphic novel", "sampler", "excerpt",
  ].map((words) => `\\b${words}\\b`).join("|"),
  "g",
);

const derivatives = (text: string) => new Set(normalise(text).match(DERIVATIVE) ?? []);
const withoutArticle = (text: string) => text.replace(/^(?:the|an|a) (?=.)/, "");

/** "Zero to One: Notes on Startups" and "Pride and Prejudice - Jane Austen" both lead with the title. */
export const mainTitle = (title: string) => title.split(/:|\s[-–—]\s|\(|\[/)[0]?.trim() || title.trim();

export function titlesMatch(
  a: { title: string; subtitle?: string | null },
  b: { title: string; subtitle?: string | null },
): boolean {
  const fullA = `${a.title} ${a.subtitle ?? ""}`;
  const fullB = `${b.title} ${b.subtitle ?? ""}`;
  const markersA = derivatives(fullA);
  const markersB = derivatives(fullB);
  if (markersA.size !== markersB.size || [...markersA].some((marker) => !markersB.has(marker))) return false;

  const mainA = withoutArticle(normalise(mainTitle(a.title)));
  const mainB = withoutArticle(normalise(mainTitle(b.title)));
  if (!mainA || !mainB) return false;
  return (
    mainA === mainB ||
    runsIntoSubtitle(mainA, mainB, withoutArticle(normalise(fullB))) ||
    runsIntoSubtitle(mainB, mainA, withoutArticle(normalise(fullA)))
  );
}

/** One side has the subtitle run on with no punctuation: "Atomic Habits Tiny Changes Remarkable Results". */
const runsIntoSubtitle = (long: string, short: string, shortWithSubtitle: string) =>
  long.startsWith(`${short} `) && (shortWithSubtitle.startsWith(long) || long.startsWith(shortWithSubtitle)) &&
  shortWithSubtitle !== short;

// --------------------------------------------------------------- authors

export const people = (author: string) =>
  author
    .split(/[,;&|/]|\b(?:and|with|by)\b/i)
    .map((name) => name.trim())
    .filter((name) => normalise(name) !== "");

const TITLES_AND_SUFFIXES = new Set(["dr", "prof", "professor", "sir", "phd", "md", "jr", "sr", "ii", "iii"]);

const nameParts = (name: string) => normalise(name).split(" ").filter((part) => !TITLES_AND_SUFFIXES.has(part));

function samePerson(a: string, b: string): boolean {
  const partsA = nameParts(a);
  const partsB = nameParts(b);
  if (!partsA.length || !partsB.length) return false;
  if ([...partsA].sort().join(" ") === [...partsB].sort().join(" ")) return true;
  if (partsA.at(-1) !== partsB.at(-1)) return false;

  const givenA = partsA.slice(0, -1);
  const givenB = partsB.slice(0, -1);
  const firstA = givenA[0];
  const firstB = givenB[0];
  // A cover may print the surname alone.
  if (!firstA || !firstB) return true;
  const initials = (given: string[]) => given.map((part) => part[0]).join("");
  return (
    firstA === firstB ||
    (firstA.length === 1 && firstB.startsWith(firstA)) ||
    (firstB.length === 1 && firstA.startsWith(firstB)) ||
    // "JK Rowling" and "J. K. Rowling"
    firstA === initials(givenB) ||
    firstB === initials(givenA)
  );
}

/** One shared author is enough: catalogues often list only one of several, or add an illustrator. */
export const authorsMatch = (a: string, b: string) =>
  people(a).some((personA) => people(b).some((personB) => samePerson(personA, personB)));

export const sameBook = (
  a: { title: string; subtitle?: string | null; author: string },
  b: { title: string; subtitle?: string | null; author: string },
) => titlesMatch(a, b) && authorsMatch(a.author, b.author);

// ----------------------------------------------------------------- dates

const MONTHS = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"];
const two = (value: number) => String(value).padStart(2, "0");

/** Reads the many ways Open Library writes a date, keeping only the precision that is certain. */
export function parseDate(text: string): string | null {
  const iso = text.match(/^\s*(\d{4})(?:-(\d{2})(?:-(\d{2}))?)?(?=$|\s|T)/);
  if (iso?.[2]) return isoDate(Number(iso[1]), Number(iso[2]), iso[3] ? Number(iso[3]) : null);

  const year = Number(text.match(/(?<!\d)(1[4-9]\d\d|20\d\d)(?!\d)/)?.[1]);
  if (!year) return null;
  const word = text.toLowerCase().match(/[a-z]{3,}/)?.[0];
  const month = word ? MONTHS.findIndex((name) => isEnglishMonth(word, name)) + 1 : 0;
  // Slashed dates could be either way round, so only the year is safe.
  if (!month) return String(year);
  const day = text.replace(String(year), " ").match(/(?<!\d)(\d{1,2})(?!\d)/)?.[1];
  return isoDate(year, month, day ? Number(day) : null);
}

const FULL_MONTHS = [
  "january", "february", "march", "april", "may", "june",
  "july", "august", "september", "october", "november", "december",
];
const isEnglishMonth = (word: string, short: string) =>
  word === short || word === "sept" && short === "sep" || FULL_MONTHS.some((full) => full === word && full.startsWith(short));

function isoDate(year: number, month: number, day: number | null): string {
  if (month < 1 || month > 12) return String(year);
  if (!day || day > new Date(Date.UTC(year, month, 0)).getUTCDate()) return `${year}-${two(month)}`;
  return `${year}-${two(month)}-${two(day)}`;
}

export const isDate = (text: string) => {
  const parsed = parseDate(text);
  return /^\d{4}(-\d{2}(-\d{2})?)?$/.test(text) && parsed === text;
};

export type DateEvidence = {
  /** Release dates of matching Apple Books entries. Often an ebook re-release of an older book. */
  apple: string[];
  /** Dates of every edition Open Library knows, in ISO form at whatever precision it had. */
  editions: string[];
  /** Open Library's own "first published" year, which is sometimes wrong. */
  firstYear: number | null;
};

/**
 * The date both catalogues support, or null when they clash or only one has a view.
 *
 * Neither is trusted alone: for Atomic Habits Open Library says 2016 because of one stray record,
 * and Apple dates Rich Dad Poor Dad (1997) to an ebook from 2015. An exact date on both sides only
 * counts if Open Library has next to nothing earlier, since a re-release date can be on both too.
 */
export function agreedDate({ apple, editions, firstYear }: DateEvidence): string | null {
  const days = [...new Set(apple)].filter((date) => date.length === 10).sort();
  for (const day of days) {
    if (!editions.includes(day)) continue;
    const earlier = editions.filter((date) => date.slice(0, 4) < day.slice(0, 4)).length;
    const sameMonth = editions.filter((date) => date.startsWith(day.slice(0, 7))).length;
    if (earlier === 0 || (earlier === 1 && sameMonth > earlier)) return day;
  }

  const first = days[0];
  if (!first || firstYear !== Number(first.slice(0, 4))) return null;
  const month = first.slice(0, 7);
  return editions.some((date) => date.startsWith(month)) ? month : String(firstYear);
}

/** Every date a settled answer may be drawn from, earliest first and short enough to send to Claude. */
export function dateCandidates({ apple, editions, firstYear }: DateEvidence) {
  return {
    appleBooks: [...new Set(apple)].sort().slice(0, 6),
    openLibraryFirstYear: firstYear,
    openLibraryEditions: [...new Set(editions)].sort().slice(0, 15),
  };
}

/** True when a date is one of the candidates, or a less precise form of one. */
export const isFromCandidates = (date: string, { apple, editions, firstYear }: DateEvidence) =>
  [...apple, ...editions, String(firstYear ?? "")].some((candidate) => candidate.startsWith(date));

// ----------------------------------------------------------------- pages

export const plausiblePages = (pages: unknown): pages is number =>
  typeof pages === "number" && Number.isInteger(pages) && pages >= 20 && pages <= 3_000;

/** The page count most editions share. Open Library's own median is skewed by large print and translations. */
export function commonPages(counts: number[]): number | null {
  const tally = new Map<number, number>();
  for (const count of counts) tally.set(count, (tally.get(count) ?? 0) + 1);
  const [best, second] = [...tally].sort((a, b) => b[1] - a[1]);
  if (!best || best[1] < 2 || best[1] === second?.[1]) return null;
  return best[0];
}
