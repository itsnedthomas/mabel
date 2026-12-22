// Trimmed from what the live catalogues returned on 22 December 2026.
const apple = (trackName: string, artistName: string, date: string, description = "") => ({
  trackName, artistName, releaseDate: `${date}T07:00:00Z`, description, kind: "ebook",
});
const pages = (counts: number[], language = "/languages/eng") =>
  counts.map((number_of_pages) => ({ title: "x", number_of_pages, languages: [{ key: language }] }));

export const atomicHabits = {
  openLibrary: {
    docs: [
      { key: "/works/OL1W", title: "Atomic Habits Workbook", author_name: ["James Clear"], first_publish_year: 2025, edition_count: 60 },
      {
        key: "/works/OL17930368W", title: "Atomic Habits", author_name: ["James Clear"], first_publish_year: 2016,
        number_of_pages_median: 323, edition_count: 44,
        publish_date: ["October 18, 2018", "Oct 16, 2018", "2018-10-16", "2018", "2016", "2019", "2020-01-01", "Januari, 2023"],
      },
    ],
  },
  editions: { entries: [...pages([320, 320, 320, 333, 168, 258]), ...pages([400, 400, 400, 400], "/languages/ita")] },
  appleGb: {
    results: [
      apple("Atomic Habits", "James Clear", "2022-07-15"),
      apple("A Comprehensive Summary of Atomic Habits", "James Clear & Rafat Allam", "2017-01-01"),
      apple("Atomic Habits", "James Clear", "2018-10-18", "<b>Tiny changes</b><br /><br />Clear &amp; simple."),
      apple("The Atomic Habits Workbook", "James Clear", "2025-12-09"),
    ],
  },
};

export const richDad = {
  openLibrary: {
    docs: [
      {
        key: "/works/OL2010879W", title: "Rich Dad, Poor Dad", author_name: ["Robert T. Kiyosaki"], first_publish_year: 1997,
        number_of_pages_median: 243, edition_count: 112,
        publish_date: ["1997", "January 2001", "2001", "May 2, 2003", "June 30, 2004", "Nov 19, 2010", "Apr 11, 2017", "2017"],
      },
    ],
  },
  editions: { entries: pages([336, 336, 207]) },
  appleGb: {
    results: [
      apple("Rich Dad Poor Dad", "Robert T. Kiyosaki", "2015-09-18"),
      apple("Rich Dad Poor Dad", "Robert T. Kiyosaki", "2017-04-11"),
      apple("Rich Dad Poor Dad for Teens", "Robert T. Kiyosaki", "2015-09-18"),
    ],
  },
};
