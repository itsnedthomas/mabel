import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { POST as ask } from "../api/ask.js";
import { POST as details } from "../api/details.js";
import { POST as identify } from "../api/identify.js";
import { POST as reader } from "../api/reader.js";
import { POST as summary } from "../api/summary.js";
import { resetRateLimits } from "../lib/rate-limit.js";
import { MAX_IMAGE_BYTES, trimHistory } from "../lib/validate.js";
import { BOOK, JPEG, cover, fakeNetwork, post, setUp, tearDown } from "./fake.js";

let network: ReturnType<typeof fakeNetwork>;
beforeEach(() => {
  resetRateLimits();
  setUp();
  network = fakeNetwork({ claude: [] });
});
afterEach(tearDown);

const endpoints = [["identify", identify, { image: JPEG }], ["details", details, { book: BOOK }], ["summary", summary, { book: BOOK }], ["ask", ask, { book: BOOK, question: "Why?" }], ["reader", reader, { books: [{ title: "Dune", author: "" }] }]] as const;
const expectError = async (response: Response, status: number, code: string) => {
  const body = await response.json();
  expect(response.status).toBe(status);
  expect(body).toEqual({ error: { code, message: expect.any(String) } });
  expect(network.claudeRequests).toHaveLength(0);
};

describe.each(endpoints)("%s checks", (_name, endpoint, body) => {
  it("needs the token", async () => {
    const missing = post(body);
    missing.headers.delete("x-mabel-token");
    await expectError(await endpoint(missing), 401, "unauthorized");
    await expectError(await endpoint(post(body, { "x-mabel-token": "wrong" })), 401, "unauthorized");
    await expectError(await endpoint(post(body, { "x-mabel-token": "" })), 401, "unauthorized");
  });

  it.each([undefined, ""])("refuses everything when the token isn't set (%j)", async (value) => {
    vi.stubEnv("MABEL_APP_TOKEN", value);
    await expectError(await endpoint(post(body)), 503, "unavailable");
    await expectError(await endpoint(post(body, { "x-mabel-token": "" })), 503, "unavailable");
  });

  it("is unavailable without an Anthropic key", async () => {
    vi.stubEnv("ANTHROPIC_API_KEY", undefined);
    await expectError(await endpoint(post(body)), 503, "unavailable");
  });

  it("refuses malformed bodies", async () => {
    for (const bad of ["{", "null", "[]", "{}", '"text"']) await expectError(await endpoint(post(bad)), 400, "bad_request");
  });

  it("refuses oversize bodies, whatever content-length claims", async () => {
    const huge = "x".repeat(5 * 1024 * 1024);
    await expectError(await endpoint(post(huge)), 413, "too_large");
    await expectError(await endpoint(post(huge, { "content-length": "10" })), 413, "too_large");
  });
});

describe("images", () => {
  const send = (image: unknown) => identify(post({ image }));

  it("must be base64 JPEG", async () => {
    const png = Buffer.from([0x89, 0x50, 0x4e, 0x47, 1, 2]).toString("base64");
    for (const bad of [png, "", "not base64!", `data:image/jpeg;base64,${JPEG}`, 5, null]) {
      resetRateLimits();
      await expectError(await send(bad), 400, "bad_request");
    }
  });

  it("must be 3 MB or less once decoded", async () => {
    const jpeg = (size: number) => {
      const bytes = Buffer.alloc(size);
      bytes.set([0xff, 0xd8, 0xff]);
      return bytes.toString("base64");
    };
    await expectError(await send(jpeg(MAX_IMAGE_BYTES + 1)), 413, "too_large");
    network = fakeNetwork({ claude: [cover({ isBookCover: false })] });
    expect((await send(jpeg(MAX_IMAGE_BYTES))).status).toBe(200);
  });
});

describe("questions", () => {
  it.each([
    ["too long", { question: "x".repeat(1_001) }],
    ["empty", { question: "  " }],
    ["bad role", { history: [{ role: "system", text: "hi" }] }],
    ["bad book", { book: { title: "" } }],
    ["bad date", { book: { ...BOOK, releaseDate: "October" } }],
  ])("refuses: %s", async (_name, fields) => {
    await expectError(await ask(post({ book: BOOK, question: "Why?", ...fields })), 400, "bad_request");
  });

  it("keeps the last 20 turns that fit, starting with the user", () => {
    const turns = Array.from({ length: 41 }, (_, index) => ({ role: index % 2 ? "assistant" as const : "user" as const, text: `${index}` }));
    const kept = trimHistory(turns);
    expect(kept).toHaveLength(19);
    expect(kept[0]).toEqual({ role: "user", text: "22" });
    expect(kept.at(-1)?.text).toBe("40");
    expect(trimHistory([{ role: "user", text: "x".repeat(12_000) }, { role: "user", text: "new" }])).toEqual([{ role: "user", text: "new" }]);
  });
});

it("limits how often one phone can ask", async () => {
  const from = (ip: string) => identify(post({}, { "x-real-ip": ip }));
  for (let count = 0; count < 10; count += 1) expect((await from("1.1.1.1")).status).toBe(400);
  await expectError(await from("1.1.1.1"), 429, "rate_limited");
  expect((await from("2.2.2.2")).status).toBe(400);
});
