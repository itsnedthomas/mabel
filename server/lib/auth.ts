import { createHash, timingSafeEqual } from "node:crypto";
import { ApiError, unavailable } from "./errors.js";

const digest = (value: string) => createHash("sha256").update(value).digest();

export function requireToken(request: Request): void {
  const expected = process.env.MABEL_APP_TOKEN;
  if (!expected) throw unavailable("token_not_set", 503);

  // Hashing first gives equal lengths, so the comparison leaks neither content nor length.
  const given = request.headers.get("x-mabel-token") ?? "";
  if (!timingSafeEqual(digest(given), digest(expected))) {
    throw new ApiError("unauthorized", "This app isn't allowed to use the server.");
  }
}
