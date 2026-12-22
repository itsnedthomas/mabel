import { vi } from "vitest";

/**
 * Stands in for the whole network. The real Anthropic SDK runs against it, so the tests see the
 * request exactly as it would be sent and exercise the SDK's own stream parsing. Anything that
 * isn't scripted fails, so no test can reach the internet.
 */
type Reply = unknown;
type ClaudeReply = Response | (() => Response);

export type Network = {
  claude: ClaudeReply[];
  openLibrary?: Reply;
  editions?: Reply;
  appleGb?: Reply;
  appleUs?: Reply;
};

export type ClaudeRequest = {
  model: string;
  fallbacks?: unknown;
  output_config: { effort: string; format?: { type: string } };
  system: string;
  tools?: { type: string; max_uses: number }[];
  container?: string;
  messages: { role: string; content: unknown }[];
};

export function fakeNetwork(network: Network) {
  const claudeRequests: ClaudeRequest[] = [];
  const claudeHeaders: Headers[] = [];
  const claudeSignals: (AbortSignal | null | undefined)[] = [];
  const catalogueCalls: string[] = [];
  const queue = [...network.claude];

  // "down" refuses the connection, a number answers with that status, anything else is the JSON.
  const reply = (value: Reply): Response => {
    if (value === "down") throw new TypeError("fetch failed");
    if (typeof value === "number") return new Response("", { status: value });
    return Response.json(value);
  };

  vi.stubGlobal("fetch", async (input: string | URL | Request, init?: RequestInit) => {
    const url = new URL(input instanceof Request ? input.url : input);
    if (url.hostname === "api.anthropic.com") {
      claudeRequests.push(JSON.parse(String(init?.body)) as ClaudeRequest);
      claudeHeaders.push(new Headers(init?.headers));
      claudeSignals.push(init?.signal);
      const next = queue.shift();
      if (!next) throw new Error("Unexpected Claude call");
      return typeof next === "function" ? next() : next;
    }
    catalogueCalls.push(url.href);
    if (url.hostname === "itunes.apple.com") {
      return reply((url.searchParams.get("country") === "gb" ? network.appleGb : network.appleUs) ?? { results: [] });
    }
    if (url.pathname === "/search.json") return reply(network.openLibrary ?? { docs: [] });
    if (url.pathname.endsWith("/editions.json")) return reply(network.editions ?? { entries: [] });
    throw new Error(`Unexpected request to ${url.hostname}`);
  });

  return { claudeRequests, claudeHeaders, claudeSignals, catalogueCalls, unused: queue };
}

// ------------------------------------------------------- Claude's answers

type FakeBlock = Record<string, unknown> & { type: string };

export const text = (value: string, citations: object[] | null = null): FakeBlock => ({ type: "text", text: value, citations });
export const cite = (url: string, title: string | null) => ({
  type: "web_search_result_location", url, title, cited_text: "…", encrypted_index: "x",
});
export const searchUse = (id = "srvtoolu_1"): FakeBlock => ({
  type: "server_tool_use", id, name: "web_search", input: { query: "q" }, caller: { type: "direct" },
});
export const searchResult = (id = "srvtoolu_1", content: unknown = [
  { type: "web_search_result", url: "https://example.com", title: "Example", encrypted_content: "x", page_age: null },
]): FakeBlock => ({ type: "web_search_tool_result", tool_use_id: id, content, caller: { type: "direct" } });

const envelope = (content: FakeBlock[], stop_reason: string | null, extra: object = {}) => ({
  id: "msg_1", type: "message", role: "assistant", model: "claude-opus-5-6", content,
  stop_reason, stop_sequence: null, stop_details: null, container: null,
  usage: { input_tokens: 1, output_tokens: 1 }, ...extra,
});

export const answer = (content: FakeBlock[], stopReason = "end_turn", extra: object = {}) =>
  Response.json(envelope(content, stopReason, extra));
export const json = (value: object) => answer([text(JSON.stringify(value))]);

export const cover = (fields: object = {}) =>
  json({
    isBookCover: true, title: "Atomic Habits", subtitle: "An Easy and Proven Way to Build Good Habits and Break Bad Ones",
    author: "James Clear", confidence: "high", ...fields,
  });
export const webAnswer = (fields: object, searched = true) =>
  answer([
    ...(searched ? [searchUse(), searchResult()] : []),
    text(JSON.stringify({ found: true, title: null, subtitle: null, author: null, releaseDate: null, pages: null, ...fields })),
  ]);

/** Streams blocks as the API would, cutting text into `size`-character pieces. `breakAfter` drops the connection. */
export function streamed(
  content: FakeBlock[],
  { stopReason = "end_turn", size = 7, breakAfter = Infinity } = {},
): Response {
  const events: Record<string, unknown>[] = [{ type: "message_start", message: envelope([], null) }];
  content.forEach((block, index) => {
    const isText = block.type === "text";
    events.push({ type: "content_block_start", index, content_block: isText ? { ...block, text: "", citations: null } : block });
    if (isText) {
      for (const citation of (block.citations as object[] | null) ?? []) {
        events.push({ type: "content_block_delta", index, delta: { type: "citations_delta", citation } });
      }
      const value = String(block.text);
      for (let at = 0; at < value.length; at += size) {
        events.push({ type: "content_block_delta", index, delta: { type: "text_delta", text: value.slice(at, at + size) } });
      }
    }
    events.push({ type: "content_block_stop", index });
  });
  events.push(
    { type: "message_delta", delta: { stop_reason: stopReason, stop_sequence: null }, usage: { output_tokens: 1 } },
    { type: "message_stop" },
  );

  const encoder = new TextEncoder();
  let sent = 0;
  return new Response(
    new ReadableStream({
      pull(controller) {
        const event = events[sent];
        if (sent >= breakAfter) controller.error(new TypeError("terminated"));
        else if (event) controller.enqueue(encoder.encode(`event: ${String(event.type)}\ndata: ${JSON.stringify(event)}\n\n`));
        else controller.close();
        sent += 1;
      },
    }),
    { headers: { "content-type": "text/event-stream" } },
  );
}

// --------------------------------------------------- requests to the server

export const TOKEN = "test-app-token";
export const JPEG = Buffer.from([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3, 4, 5]).toString("base64");
export const BOOK = {
  title: "Atomic Habits", author: "James Clear", releaseDate: "2018-10-18", pages: 320, description: "A book on habits.",
};

export const post = (body: unknown, headers: Record<string, string> = {}, init: RequestInit = {}) =>
  new Request("https://mabel.test/api", {
    method: "POST",
    headers: { "content-type": "application/json", "x-mabel-token": TOKEN, ...headers },
    body: typeof body === "string" ? body : JSON.stringify(body),
    ...init,
  });

export type StreamEvent =
  | { type: "delta"; text: string }
  | { type: "done"; sources: { title: string; url: string }[] }
  | { type: "error"; code: string; message: string };

export async function readEvents(response: Response) {
  const raw = await response.text();
  const events = raw.split("\n\n").filter(Boolean).map((frame) => {
    if (!frame.startsWith("data: ") || frame.includes("\n")) throw new Error("Badly framed event");
    return JSON.parse(frame.slice(6)) as StreamEvent;
  });
  return {
    endings: events.filter((event) => event.type !== "delta"),
    last: events.at(-1),
    text: events.map((event) => (event.type === "delta" ? event.text : "")).join(""),
  };
}

export function setUp() {
  vi.stubEnv("MABEL_APP_TOKEN", TOKEN);
  vi.stubEnv("ANTHROPIC_API_KEY", "test-key-not-real");
  return vi.spyOn(console, "log").mockImplementation(() => {});
}
export function tearDown() {
  vi.unstubAllGlobals();
  vi.unstubAllEnvs();
  vi.restoreAllMocks();
}
