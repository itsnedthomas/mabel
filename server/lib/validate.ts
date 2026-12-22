import { z } from "zod";
import { ApiError, badRequest } from "./errors.js";

export const MAX_IMAGE_BYTES = 3 * 1024 * 1024;
export const MAX_IMAGE_BODY = Math.ceil(MAX_IMAGE_BYTES / 3) * 4 + 1_024;
export const MAX_TEXT_BODY = 256 * 1024;
export const MAX_QUESTION = 1_000;
export const MAX_TURNS = 20;
export const MAX_HISTORY_CHARS = 12_000;

const tooLarge = () => new ApiError("too_large", "That's too big to send.");

export const bookSchema = z.object({
  title: z.string().trim().min(1).max(300),
  author: z.string().trim().min(1).max(300),
  releaseDate: z.string().regex(/^\d{4}(-\d{2}(-\d{2})?)?$/).nullish().transform((v) => v ?? null),
  pages: z.number().int().positive().max(20_000).nullish().transform((v) => v ?? null),
  description: z.string().max(10_000).nullish().transform((v) => v ?? null),
});
export type Book = z.infer<typeof bookSchema>;

const turnSchema = z.object({
  role: z.enum(["user", "assistant"]),
  text: z.string().max(20_000),
});
export type Turn = z.infer<typeof turnSchema>;

/** Only what's needed to describe someone's taste: no covers, chats, name or photo. */
export const readerSchema = z.object({
  books: z.array(z.object({ title: z.string().trim().min(1).max(300), author: z.string().trim().max(300) })).min(1).max(60),
  /** Whether the app has a name to put where the description says {name}. The name itself is never sent. */
  named: z.boolean().default(false),
});
export type Shelf = z.infer<typeof readerSchema>["books"];

export const detailsSchema = z.object({ book: bookSchema.pick({ title: true, author: true }) });
export const summarySchema = z.object({ book: bookSchema });
export const askSchema = z.object({
  book: bookSchema,
  history: z.array(turnSchema).max(500).default([]),
  question: z.string().trim().min(1).max(MAX_QUESTION),
});

/** Counts bytes as they arrive, so a missing or false content-length can't get past the limit. */
export async function readJson(request: Request, maxBytes: number): Promise<unknown> {
  if (Number(request.headers.get("content-length") ?? 0) > maxBytes) throw tooLarge();
  if (!request.body) throw badRequest("The request was empty.");

  const chunks: Uint8Array[] = [];
  let size = 0;
  for await (const chunk of request.body) {
    size += chunk.byteLength;
    if (size > maxBytes) throw tooLarge();
    chunks.push(chunk);
  }
  try {
    return JSON.parse(Buffer.concat(chunks).toString("utf8"));
  } catch {
    throw badRequest("The request wasn't valid JSON.");
  }
}

export function parse<T extends z.ZodType>(schema: T, value: unknown): z.output<T> {
  const result = schema.safeParse(value);
  if (!result.success) {
    const field = result.error.issues[0]?.path.join(".") || "request";
    throw badRequest(`Something was missing or wrong in: ${field}.`);
  }
  return result.data;
}

/** Returns the base64 once it is known to be a JPEG of a sensible size. */
export function parseImage(value: unknown): { image: string; quick: boolean } {
  const { image, quick } = parse(z.object({ image: z.string().min(1), quick: z.boolean().default(false) }), value);
  if (image.length % 4 !== 0 || !/^[A-Za-z0-9+/]+={0,2}$/.test(image)) {
    throw badRequest("The image wasn't valid base64.");
  }
  const bytes = Buffer.from(image, "base64");
  if (bytes.length > MAX_IMAGE_BYTES) throw tooLarge();
  if (bytes[0] !== 0xff || bytes[1] !== 0xd8 || bytes[2] !== 0xff) {
    throw badRequest("The image must be a JPEG.");
  }
  return { image, quick };
}

/** Keeps the newest turns that fit. The conversation Claude sees has to open with a user turn. */
export function trimHistory(history: Turn[]): Turn[] {
  const kept: Turn[] = [];
  let characters = 0;
  for (const turn of history.slice(-MAX_TURNS).reverse()) {
    if (!turn.text.trim()) continue;
    characters += turn.text.length;
    if (characters > MAX_HISTORY_CHARS) break;
    kept.unshift(turn);
  }
  while (kept[0]?.role === "assistant") kept.shift();
  return kept;
}
