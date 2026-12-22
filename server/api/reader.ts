import { describeReader, requireKey } from "../lib/claude.js";
import { handle } from "../lib/handler.js";
import { streamResponse } from "../lib/stream.js";
import { MAX_TEXT_BODY, parse, readerSchema, readJson } from "../lib/validate.js";

export function POST(request: Request): Promise<Response> {
  return handle(request, "reader", 10, async () => {
    requireKey();
    const { books, named } = parse(readerSchema, await readJson(request, MAX_TEXT_BODY));
    return streamResponse(request, "reader", (emit, signal) => describeReader(books, named, emit, signal));
  });
}
