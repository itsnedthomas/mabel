import { requireToken } from "./auth.js";
import { ApiError, errorResponse, unavailable } from "./errors.js";
import { log } from "./log.js";
import { rateLimit } from "./rate-limit.js";

/** Checks every endpoint shares, in order: token, rate limit, then the work itself. */
export async function handle(
  request: Request,
  name: string,
  perMinute: number,
  work: () => Promise<Response>,
): Promise<Response> {
  const startedAt = Date.now();
  try {
    requireToken(request);
    rateLimit(request, name, perMinute);
    const response = await work();
    log(name, { status: response.status, ms: Date.now() - startedAt });
    return response;
  } catch (error) {
    const known = error instanceof ApiError ? error : unavailable("unexpected");
    log(name, { status: known.status, code: known.reason, ms: Date.now() - startedAt });
    return errorResponse(known);
  }
}
