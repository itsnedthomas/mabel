import { requireKey } from "../lib/claude.js";
import { handle } from "../lib/handler.js";
import { findDetails } from "../lib/identify.js";
import { MAX_TEXT_BODY, detailsSchema, parse, readJson } from "../lib/validate.js";

const DEADLINE_MS = 60_000;

export function POST(request: Request): Promise<Response> {
  return handle(request, "details", 10, async () => {
    requireKey();
    const { book } = parse(detailsSchema, await readJson(request, MAX_TEXT_BODY));
    const signal = AbortSignal.any([request.signal, AbortSignal.timeout(DEADLINE_MS)]);
    return Response.json(await findDetails(book, signal), { headers: { "cache-control": "no-store" } });
  });
}
