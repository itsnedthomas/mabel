import { requireKey } from "../lib/claude.js";
import { handle } from "../lib/handler.js";
import { identifyBook } from "../lib/identify.js";
import { MAX_IMAGE_BODY, parseImage, readJson } from "../lib/validate.js";

/** Under the function's 120 seconds, so the app gets a proper error rather than a cut connection. */
const DEADLINE_MS = 105_000;

export function POST(request: Request): Promise<Response> {
  return handle(request, "identify", 10, async () => {
    requireKey();
    const { image, quick } = parseImage(await readJson(request, MAX_IMAGE_BODY));
    const signal = AbortSignal.any([request.signal, AbortSignal.timeout(DEADLINE_MS)]);
    return Response.json(await identifyBook(image, signal, quick), { headers: { "cache-control": "no-store" } });
  });
}
