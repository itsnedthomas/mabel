import { requireKey, writeSummary } from "../lib/claude.js";
import { handle } from "../lib/handler.js";
import { streamResponse } from "../lib/stream.js";
import { MAX_TEXT_BODY, parse, readJson, summarySchema } from "../lib/validate.js";

export function POST(request: Request): Promise<Response> {
  return handle(request, "summary", 20, async () => {
    requireKey();
    const { book } = parse(summarySchema, await readJson(request, MAX_TEXT_BODY));
    return streamResponse(request, "summary", (emit, signal) => writeSummary(book, emit, signal));
  });
}
