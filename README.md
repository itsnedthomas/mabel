# Mabel

An iPhone app that knows the book in your hand.

Point the camera at a book cover. Mabel finds the cover by itself, freezes, straightens it and turns it into a page about the book: the title, the author, when it came out, how long it takes to read, a short summary, and a text bar where you can ask the book anything. Add it to your shelf and it is there next time.

I built it from an empty folder with Claude Opus 5.6 for a YouTube video. This repo is the full code, and [PROMPTS.md](PROMPTS.md) is every prompt I used to plan, design and build it.

- Watch the video on my channel: [youtube.com/@nedthmas](https://www.youtube.com/@nedthmas)
- More of what I build: [nedthomas.co.uk](https://nedthomas.co.uk)

<p>
  <img src="docs/mockups/bookshelf.png" width="200" alt="The bookshelf">
  <img src="docs/mockups/camera.png" width="200" alt="Scanning a cover">
  <img src="docs/mockups/book-page.png" width="200" alt="A book's page">
  <img src="docs/mockups/question-answered.png" width="200" alt="Asking the book a question">
</p>

## What is in here

| Folder | What it is |
| --- | --- |
| `ios/` | The iPhone app. Swift 6 and SwiftUI for iOS 26, no third-party libraries. The cover finding and straightening runs on the phone. |
| `server/` | A small server for Vercel that holds your Anthropic API key, so the app never has it. It identifies the book, writes the page and streams the answers, using Claude. |
| `docs/contract.md` | Exactly what the app and the server send each other. |
| `docs/mockups/` | The screens, mocked up before any code was written. |
| `PROMPTS.md` | Every prompt from the build, in order. |

## Try it in two minutes (no API key)

You need a Mac with Xcode 26 and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```sh
cd ios
xcodegen
open Mabel.xcodeproj
```

In Xcode, open Product > Scheme > Edit Scheme > Run > Arguments and add `-sampleService` under "Arguments Passed On Launch". Pick an iPhone simulator and press Run. Mabel will use built-in sample answers instead of the server, so you can click around straight away.

The simulator has no camera, so tap the photo library button on the camera screen and pick a photo of a book.

## Run it for real

### 1. Deploy the server

You need Node 24, a [Vercel](https://vercel.com) account and an [Anthropic API key](https://console.anthropic.com).

```sh
cd server
npm install
npx vercel link            # create a new Vercel project for it
npx vercel env add ANTHROPIC_API_KEY production
npx vercel env add MABEL_APP_TOKEN production
npx vercel deploy --prod
```

- `ANTHROPIC_API_KEY` is your Anthropic key.
- `MABEL_APP_TOKEN` is any long random string you make up (`openssl rand -hex 32` makes a good one). The app sends it with every request, and the server turns away anything without it. If it is not set, the server refuses every request.

Note the address Vercel gives you, for example `mabel-yourname.vercel.app`.

It is worth setting a monthly spend limit on your Anthropic key. The server has a rate limit, but it is best effort.

### 2. Point the app at your server

```sh
cd ios/Config
cp Secrets.example.xcconfig Secrets.xcconfig
```

Fill in `Secrets.xcconfig`. It is ignored by git, so your values never get committed.

| Setting | What to put |
| --- | --- |
| `MABEL_SERVER_HOST` | Your Vercel address, host only, with no `https://` |
| `MABEL_APP_TOKEN` | The same value as `MABEL_APP_TOKEN` on the server |
| `DEVELOPMENT_TEAM` | Your Apple Developer Team ID, only needed for a real iPhone |
| `MABEL_BUNDLE_ID` | A bundle ID that is yours, for example `com.yourname.mabel` |

Then run `xcodegen` in `ios/` again, open `Mabel.xcodeproj`, take `-sampleService` off if you added it, and run.

### 3. Put it on your iPhone

Plug your iPhone in, pick it as the run destination in Xcode and press Run. You need your `DEVELOPMENT_TEAM` set, and Developer Mode turned on on the phone (Settings > Privacy & Security > Developer Mode). A free Apple account works for testing on your own phone.

## Tests

```sh
cd server && npm test            # the server, with Claude faked out
cd server && npm run typecheck
```

For the app, press Cmd+U in Xcode. The scanner tests run on the four real cover photos in `ios/MabelTests/Fixtures`.

## A note on the font

In the video, Mabel's headings use Exposure, a typeface I had on a trial licence. It is not included here, because it cannot be shared. Without it, the app uses the system serif, which looks good too. If you buy a licence, put the `.ttf` in `ios/Mabel/Fonts/`, add it under `UIAppFonts` in `ios/project.yml`, and run `xcodegen` again.

## What gets sent where

Your shelf, your conversations, your name and your photo are kept on your phone. Each cover you scan and each question you ask goes to your server and on to Claude, and so do the titles and authors on your shelf when Mabel writes the short description of you as a reader. Your name and photo never leave the phone.

## Build your own

Have a look at [PROMPTS.md](PROMPTS.md). The way I would do it again: be clear on what you want before you ask, sort the design out before any code, give Claude a way to test its own work, and then test it yourself on the real thing.
