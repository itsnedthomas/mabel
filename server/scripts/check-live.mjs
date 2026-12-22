// Tries a deployed server end to end. This makes real, paid Claude calls.
//   MABEL_APP_TOKEN=… node scripts/check-live.mjs https://the-server cover1.jpg cover2.jpg …
import { readFile } from "node:fs/promises";
import { basename } from "node:path";

const [base, ...covers] = process.argv.slice(2);
const token = process.env.MABEL_APP_TOKEN;
if (!base || !covers.length || !token) {
  console.error("Usage: MABEL_APP_TOKEN=… node scripts/check-live.mjs <base-url> <cover.jpg> …");
  process.exit(1);
}

const seconds = (since) => `${((performance.now() - since) / 1000).toFixed(1)}s`;
const send = (path, body) =>
  fetch(new URL(path, base), {
    method: "POST",
    headers: { "content-type": "application/json", "x-mabel-token": token },
    body: JSON.stringify(body),
  });

async function stream(path, body) {
  const startedAt = performance.now();
  const response = await send(path, body);
  if (!response.ok) throw new Error(`${path} answered ${response.status}: ${await response.text()}`);

  const decoder = new TextDecoder();
  const endings = [];
  let pending = "";
  let text = "";
  let firstText = null;
  for await (const chunk of response.body) {
    pending += decoder.decode(chunk, { stream: true });
    const frames = pending.split("\n\n");
    pending = frames.pop();
    for (const frame of frames) {
      const event = JSON.parse(frame.replace(/^data: /, ""));
      if (event.type === "delta") {
        firstText ??= seconds(startedAt);
        text += event.text;
      } else endings.push(event);
    }
  }
  console.log(`\n${path}: first text ${firstText ?? "never"}, finished ${seconds(startedAt)}`);
  console.log(text);
  console.log("ending:", JSON.stringify(endings));
  if (endings.length !== 1 || endings[0].type !== "done") throw new Error(`${path} didn't end in one done`);
}

let failed = false;
let firstBook = null;
for (const path of covers) {
  const startedAt = performance.now();
  try {
    const response = await send("/api/identify", { image: (await readFile(path)).toString("base64") });
    const result = await response.json();
    console.log(`\n${basename(path)}: ${response.status} in ${seconds(startedAt)}`);
    const { description, ...book } = result.book ?? {};
    console.log(result.book ? { status: result.status, ...book, descriptionLength: description?.length ?? 0 } : result);
    if (result.status === "recognised") firstBook ??= result.book;
    else failed = true;
  } catch (error) {
    failed = true;
    console.error(`${basename(path)}: ${error.message}`);
  }
}

if (firstBook) {
  try {
    await stream("/api/summary", { book: firstBook });
    await stream("/api/ask", { book: firstBook, history: [], question: "How many copies has it sold?" });
  } catch (error) {
    failed = true;
    console.error(error.message);
  }
}
process.exit(failed ? 1 : 0);
