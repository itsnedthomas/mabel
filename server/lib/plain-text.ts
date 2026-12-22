const BULLET = String.raw`(?:[-*+•—–]|\d{1,2}[.)])`;

// Text that can't be judged until more arrives: a line marker with nothing after it yet, or a dash
// whose following space is still to come.
const UNDECIDED_END = new RegExp(String.raw`(?:(?:^|(?<=\n))[ \t]*(?:${BULLET}|#{1,6}|>)|[ \t]*[—–])$`);
// A link at the end of the text, whole or still arriving. Its words may have spaces, so it can't be cut there.
const LINK_AT_END = /!?\[[^[\]\n]{0,200}(?:\](?:\([^()\s]{0,500}(?:\)\S*)?)?)?$/;
const NOT_LINE_START = "\u0000";

/**
 * Turns streamed Markdown into the contract's plain text, where "- " lines are the only markup.
 * Text is held back only to the end of the current word (or link), so it still streams.
 */
export class PlainText {
  private pending = "";
  private lineStart = true;
  private started = false;
  private tail = "";

  push(text: string): string {
    this.pending += text;
    return this.release(this.safeLength());
  }

  end(): string {
    return this.release(this.pending.length).trimEnd();
  }

  private safeLength(): number {
    const lastSpace = this.pending.search(/\s+\S*$/);
    if (lastSpace <= 0) return 0;
    let length = lastSpace;

    const link = this.pending.search(LINK_AT_END);
    if (link >= 0 && link < length) length = link;

    const head = (this.lineStart ? "" : NOT_LINE_START) + this.pending.slice(0, length);
    const undecided = head.search(UNDECIDED_END);
    return undecided >= 0 ? Math.max(0, undecided - (this.lineStart ? 0 : 1)) : length;
  }

  private release(length: number): string {
    const raw = this.pending.slice(0, length);
    if (!raw) return "";
    this.pending = this.pending.slice(length);

    let text = clean((this.lineStart ? "" : NOT_LINE_START) + raw).replace(NOT_LINE_START, "");
    this.lineStart = raw.endsWith("\n");

    // Dropping a line can leave a pile of blank ones behind, so never let more than one through.
    text = (this.tail + text).replace(/\n{3,}/g, "\n\n").slice(this.tail.length);
    if (!this.started) text = text.trimStart();
    if (text) {
      this.started = true;
      this.tail = (this.tail + text).match(/\n{0,2}$/)?.[0] ?? "";
    }
    return text;
  }
}

function clean(text: string): string {
  return (
    text
      // Whole lines
      .replace(/^[ \t]*```.*$/gm, "")
      .replace(/^[ \t]*([-*_])[ \t]*(?:\1[ \t]*){2,}$/gm, "")
      .replace(/^[ \t]*#{1,6}[ \t]+/gm, "")
      .replace(/^[ \t]*>[ \t]?/gm, "")
      .replace(new RegExp(String.raw`^[ \t]*${BULLET}[ \t]+`, "gm"), "- ")
      // Inside a line
      .replace(/!?\[([^[\]\n]*)\]\([^()\s]*\)/g, "$1")
      .replace(/`+/g, "")
      .replace(/(?<![\p{L}\p{N}*_])[*_]+(?=\S)|(?<=\S)[*_]+(?![\p{L}\p{N}*_])/gu, "")
      .replace(/[ \t]*—[ \t]*|[ \t]+–[ \t]+/g, ", ")
  );
}
