# What the app and the server send each other

Every request is `POST`, JSON, with the header `x-mabel-token`. Every error is
`{"error":{"code":"…","message":"…"}}` with a matching HTTP status. Codes:
`unauthorized` 401, `bad_request` 400, `too_large` 413, `rate_limited` 429, `unavailable` 502/503.

## POST /api/identify
Send the straightened cover only, longest side 1200 px or less, JPEG.

    {"image": "<base64 jpeg>", "quick": true}

With `quick`, the answer comes as soon as the book is known to be real. `releaseDate` and `pages` are then null (ask
`/api/details` for them) and `artwork` lists cover pictures from Apple Books, whichever the edition.

Recognised:

    {"status":"recognised","book":{
      "title":"Atomic Habits","author":"James Clear",
      "releaseDate":"2018-10-18",   // YYYY-MM-DD, YYYY-MM or YYYY, or null when sources can't be settled
      "pages":320,                   // or null
      "description":"…"              // catalogue blurb, or null. Only passed back to /summary and /ask
    }}

Not recognised (no summary is ever written for these):

    {"status":"unrecognised","reason":"not_a_book" | "unsure" | "no_match"}

## POST /api/details
The slow facts, asked for while the page is already open. `artwork` holds more covers, from the American shop.

    {"book":{"title":"Atomic Habits","author":"James Clear"}}
    {"releaseDate":"2018-10-18","pages":320,"artwork":["https://…mzstatic.com/…"]}

## POST /api/summary
    {"book": <the book above>}

## POST /api/ask
    {"book": <the book above>,
     "history":[{"role":"user","text":"…"},{"role":"assistant","text":"…"}],
     "question":"…"}

## POST /api/reader
What someone likes to read, from their shelf. At most 60 books, newest first. Nothing else about the person is sent.

    {"books":[{"title":"Atomic Habits","author":"James Clear"}], "named": true}

`named` says the app has a name to use. The name itself is never sent: the text says `{name}` and the app fills it in.

## Streams
`/summary`, `/ask` and `/reader` answer `text/event-stream`, one JSON object per `data:` line:

    data: {"type":"delta","text":"Tiny habits, "}
    data: {"type":"done","sources":[{"title":"Atomic Habits","url":"https://jamesclear.com/atomic-habits"}]}
    data: {"type":"error","code":"unavailable","message":"…"}

A stream always ends with exactly one `done` or `error`. `sources` is empty unless the answer used the web.

Text is plain, with one convention: a line starting `- ` is a bullet. No other Markdown.
A reader description is one paragraph of two or three sentences.
A summary is one paragraph of two or three sentences, a blank line, then four or five bullets.
