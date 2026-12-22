import { ApiError } from "./errors.js";

const WINDOW_MS = 60_000;
const MAX_TRACKED = 5_000;
const windows = new Map<string, { startedAt: number; count: number }>();

/**
 * Best effort only: each server instance counts for itself and forgets on restart.
 * The spend limit set on the Anthropic key is what really stops runaway use.
 */
export function rateLimit(request: Request, name: string, perMinute: number, now = Date.now()): void {
  const client = request.headers.get("x-real-ip") ?? "unknown";
  const key = `${name}:${client}`;

  if (windows.size > MAX_TRACKED) windows.clear();
  const current = windows.get(key);
  if (!current || now - current.startedAt >= WINDOW_MS) {
    windows.set(key, { startedAt: now, count: 1 });
    return;
  }
  current.count += 1;
  if (current.count > perMinute) {
    throw new ApiError("rate_limited", "That's a lot at once. Try again in a minute.");
  }
}

export const resetRateLimits = () => windows.clear();
