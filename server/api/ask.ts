import { answerQuestion, requireKey } from "../lib/claude.js";
import { handle } from "../lib/handler.js";
import { streamResponse } from "../lib/stream.js";
import { MAX_TEXT_BODY, askSchema, parse, readJson, trimHistory } from "../lib/validate.js";

export function POST(request: Request): Promise<Response> {
  return handle(request, "ask", 20, async () => {
    requireKey();
    const { book, history, question } = parse(askSchema, await readJson(request, MAX_TEXT_BODY));
    return streamResponse(request, "ask", (emit, signal) =>
      answerQuestion(book, trimHistory(history), question, emit, signal),
    );
  });
}
