import { ApiError, unavailable } from "./errors.js";
import { log } from "./log.js";
import { PlainText } from "./plain-text.js";

export type Source = { title: string; url: string };

/** Under the function's 120 seconds, so the app gets a proper error rather than a cut connection. */
const DEADLINE_MS = 105_000;

/**
 * Runs `write` and streams what it emits. Whatever happens inside, the stream ends with exactly
 * one `done` or `error`; if the app has gone away, the work behind it is stopped.
 */
export function streamResponse(
  request: Request,
  name: string,
  write: (emit: (text: string) => void, signal: AbortSignal) => Promise<Source[]>,
): Response {
  const encoder = new TextEncoder();
  const gone = new AbortController();
  const signal = AbortSignal.any([gone.signal, request.signal, AbortSignal.timeout(DEADLINE_MS)]);
  const startedAt = Date.now();

  const body = new ReadableStream<Uint8Array>({
    async start(controller) {
      const send = (event: object) => {
        if (gone.signal.aborted) return;
        controller.enqueue(encoder.encode(`data: ${JSON.stringify(event)}\n\n`));
      };
      const sendText = (text: string) => {
        if (text) send({ type: "delta", text });
      };

      const plain = new PlainText();
      let wroteText = false;
      let code = "done";
      try {
        const sources = await write((text) => {
          const ready = plain.push(text);
          wroteText ||= ready.trim() !== "";
          sendText(ready);
        }, signal);
        const rest = plain.end();
        if (!wroteText && !rest) throw unavailable("empty_answer");
        sendText(rest);
        send({ type: "done", sources });
      } catch (error) {
        const known = error instanceof ApiError ? error : unavailable("unexpected");
        code = gone.signal.aborted ? "client_gone" : known.reason;
        send({ type: "error", code: known.code, message: known.message });
      }
      log(`${name}_stream`, { code, ms: Date.now() - startedAt });
      if (!gone.signal.aborted) controller.close();
    },
    cancel() {
      gone.abort();
    },
  });

  return new Response(body, {
    headers: {
      "content-type": "text/event-stream; charset=utf-8",
      "cache-control": "no-store, no-transform",
      "x-accel-buffering": "no",
    },
  });
}
