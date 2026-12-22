import { describe, expect, it } from "vitest";
import { plainDescription } from "../lib/catalogue.js";
import { agreedDate, authorsMatch, commonPages, isDate, isFromCandidates, parseDate, titlesMatch } from "../lib/match.js";

const HABITS = { title: "Atomic Habits", subtitle: "An Easy and Proven Way to Build Good Habits" };

describe("titlesMatch", () => {
  it.each([
    ["Rich Dad Poor Dad", "Rich Dad, Poor Dad"],
    ["The Psychology of Money", "Psychology of Money"],
    ["Zero to One", "Zero to One: Notes on Startups, or How to Build the Future"],
    ["Pride and Prejudice", "Pride & Prejudice"],
    ["Pride and Prejudice", "Pride and Prejudice - Jane Austen"],
    ["PRIDE AND PREJUDICE", "Pride and Prejudice (Penguin Classics)"],
    ["Les Misérables", "Les Miserables"],
    ["The Hitchhiker’s Guide to the Galaxy", "The Hitchhiker's Guide to the Galaxy"],
    ["Catch-22", "Catch 22"],
  ])("accepts %s = %s", (a, b) => {
    expect(titlesMatch({ title: a }, { title: b })).toBe(true);
    expect(titlesMatch({ title: b }, { title: a })).toBe(true);
  });

  it("accepts a subtitle run on without punctuation, but only the right one", () => {
    expect(titlesMatch(HABITS, { title: "Atomic Habits An Easy and Proven Way" })).toBe(true);
    expect(titlesMatch(HABITS, { title: "Atomic Habits. Piccole abitudini per grandi cambiamenti" })).toBe(false);
  });

  it.each([
    ["Atomic Habits", "The Atomic Habits Workbook"],
    ["Atomic Habits", "A Comprehensive Summary of Atomic Habits"],
    ["Atomic Habits", "The Atomic Habits Daily Calendar"],
    ["Atomic Habits", "Atomic Habits: Summary & Study Guide"],
    ["Atomic Habits", "Atomic Habits, Deep Work 4 Books Collection Set"],
    ["Rich Dad Poor Dad", "Rich Dad Poor Dad for Teens"],
    ["Rich Dad Poor Dad", "Rich Dad, Poor Dad 2"],
    ["Rich Dad Poor Dad", "Rich Dad's Increase Your Financial IQ"],
    ["Zero to One", "Zero to One Hundred"],
    ["Zero to One", "Study Guide: Zero to One by Peter Thiel"],
    ["Pride and Prejudice", "Pride and Prejudice and Zombies"],
    ["The Psychology of Money", "The Psychology of Money Explained"],
    ["It", "It Ends with Us"],
  ])("rejects %s / %s", (a, b) => {
    expect(titlesMatch({ title: a }, { title: b })).toBe(false);
    expect(titlesMatch({ title: b }, { title: a })).toBe(false);
  });

  it("matches a workbook to itself", () => {
    expect(titlesMatch({ title: "Atomic Habits Workbook" }, { title: "The Atomic Habits Workbook" })).toBe(true);
  });
});

describe("authorsMatch", () => {
  it.each([
    ["Robert Kiyosaki", "Robert T. Kiyosaki"],
    ["R. T. Kiyosaki", "Robert T. Kiyosaki"],
    ["Kiyosaki", "Robert T. Kiyosaki"],
    ["Robert T. Kiyosaki", "Robert T. Kiyosaki, Sharon L. Lechter"],
    ["Peter Thiel with Blake Masters", "Blake Masters & Peter A. Thiel"],
    ["JK Rowling", "J. K. Rowling"],
    ["J.R.R. Tolkien", "John Ronald Reuel Tolkien"],
    ["Gabriel García Márquez", "Gabriel Garcia Marquez"],
    ["James Clear", "James Clear."],
    ["Dr Jordan B. Peterson", "Jordan Peterson"],
    ["Haruki Murakami", "Murakami Haruki"],
  ])("accepts %s = %s", (a, b) => {
    expect(authorsMatch(a, b)).toBe(true);
    expect(authorsMatch(b, a)).toBe(true);
  });

  it.each([
    ["Morgan Housel", "Instant-Summary"],
    ["James Clear", "Claire James"],
    ["Emily Brontë", "Charlotte Brontë"],
    ["Peter Thiel", "SuperSummary"],
    ["", "James Clear"],
  ])("rejects %s / %s", (a, b) => expect(authorsMatch(a, b)).toBe(false));
});

describe("dates", () => {
  it.each([
    ["October 18, 2018", "2018-10-18"],
    ["Oct 16, 2018", "2018-10-16"],
    ["September 16th 2014", "2014-09-16"],
    ["1813 January 28", "1813-01-28"],
    ["2014 April", "2014-04"],
    ["2006-09", "2006-09"],
    ["18 May 1999", "1999-05-18"],
    ["2018", "2018"],
    ["/1813", "1813"],
    ["06/30/2025", "2025"],
    ["setembro de 2021", "2021"],
    ["Februarius 2021", "2021"],
    ["February 31, 2020", "2020-02"],
    ["n.d.", null],
  ])("reads %s as %s", (input, expected) => expect(parseDate(input)).toBe(expected));

  it("only accepts real dates from Claude", () => {
    expect(["2018", "2018-10", "2018-10-18"].every(isDate)).toBe(true);
    expect(["2018-13", "2018-02-30", "18 October 2018", "about 2018", ""].some(isDate)).toBe(false);
  });

  it.each<[string, string[], string[], number | null, string | null]>([
    ["Atomic Habits: one stray early record", ["2018-10-18", "2022-07-15"], ["2016", "2018-10-18", "2018-10-16", "2018-10-16", "2018", "2019"], 2016, "2018-10-18"],
    ["Zero to One: UK and US days differ, stray 2001", ["2014-09-18", "2014-09-16"], ["2001-09-23", "2014-09-16", "2014-09-16", "2014", "2015"], 2001, "2014-09-16"],
    ["Rich Dad: an ebook date that is also a reprint", ["2015-09-18", "2017-04-11"], ["1997", "2001-01", "2003-05-02", "2017-04-11", "2017"], 1997, null],
    ["one early edition is as good as one late one", ["2012-06-03"], ["1965", "2012-06-03"], 1965, null],
    ["same month only", ["2020-09-10"], ["2020-09-08", "2021"], 2020, "2020-09"],
    ["same year only", ["2020-09-10"], ["2020", "2021"], 2020, "2020"],
    ["Apple alone", ["2015-09-18"], [], null, null],
    ["Open Library alone", [], ["1997"], 1997, null],
  ])("%s", (_name, apple, editions, firstYear, expected) => {
    expect(agreedDate({ apple, editions, firstYear })).toBe(expected);
  });

  it("knows whether a date came from the candidates", () => {
    const evidence = { apple: ["2015-09-18"], editions: ["2001-01"], firstYear: 1997 };
    expect(["2015-09-18", "2015-09", "1997", "2001"].every((date) => isFromCandidates(date, evidence))).toBe(true);
    expect(["1997-04-08", "2016"].some((date) => isFromCandidates(date, evidence))).toBe(false);
  });
});

it("takes the page count most editions share, or none", () => {
  expect(commonPages([320, 333, 320, 168])).toBe(320);
  expect(commonPages([320, 333])).toBeNull();
  expect(commonPages([320, 320, 333, 333])).toBeNull();
  expect(commonPages([])).toBeNull();
});

it("turns a catalogue description into plain, bounded text", () => {
  expect(plainDescription("<b>One</b><br /><br />Two &amp; &quot;three&quot;")).toBe('One\nTwo & "three"');
  expect(plainDescription("&amp;lt;b&amp;gt;")).toBe("&lt;b&gt;");
  expect(plainDescription("word ".repeat(1_000))!.length).toBeLessThanOrEqual(1_501);
  expect(plainDescription("<br />")).toBeNull();
});
