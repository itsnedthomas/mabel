export type ErrorCode = "unauthorized" | "bad_request" | "too_large" | "rate_limited" | "unavailable";

const STATUS: Record<ErrorCode, number> = {
  unauthorized: 401,
  bad_request: 400,
  too_large: 413,
  rate_limited: 429,
  unavailable: 502,
};

/** An error whose message is safe to show to the person using the app. */
export class ApiError extends Error {
  readonly code: ErrorCode;
  readonly status: number;
  /** A short fixed word for the log, never user content. */
  readonly reason: string;

  constructor(code: ErrorCode, message: string, options: { status?: number; reason?: string } = {}) {
    super(message);
    this.code = code;
    this.status = options.status ?? STATUS[code];
    this.reason = options.reason ?? code;
  }
}

export const unavailable = (reason: string, status = 502) =>
  new ApiError("unavailable", "Mabel can't do that right now. Try again in a moment.", { status, reason });

export const badRequest = (message: string) => new ApiError("bad_request", message);

export function errorResponse(error: ApiError): Response {
  return Response.json(
    { error: { code: error.code, message: error.message } },
    { status: error.status, headers: { "cache-control": "no-store" } },
  );
}
