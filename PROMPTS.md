# Every prompt I used to build Mabel

These are the prompts I used to plan, design and build Mabel with Claude, in the order I sent them. Mabel is an iPhone app that knows the book in your hand: point the camera at a cover, it freezes, straightens it, works out which book it is, and gives you a page about the book that you can ask questions.

They are lightly cleaned. Most typos are left in, because this is how I actually talk to Claude. Anything private has been taken out, and where I replaced something you will see it in [square brackets]. Pure noise like "yes", "quick" or "try again" is left out.

Want to build your own app? Copy the two main prompts, change the idea to yours, and run them in plan mode.

## How the build went, in short

1. **Plan.** Plan mode on. I said the idea, pasted a brief, and Claude came back with a plan.
2. **Design.** Before any code, Claude mocked up every screen from design references I picked, and I approved them.
3. **Build.** Claude built the SwiftUI app and a small server on Vercel that calls Claude to identify the book, write the page and answer questions.
4. **Test.** The iPhone simulator has no camera, so Claude tested with photos of books. Then I put it on my real iPhone and fixed what the real camera found.

---

## 1. Planning (the main prompts)

These two are the main prompts. I switched on plan mode, said the idea out loud, then pasted the brief underneath before pressing Enter.

### The idea, as I said it

```text
for me, I want to build a real iPhone app from a blank slate called Mabel. The homepage should be a bookshelf with all my different books that I've read. I can tap a plus button, and the camera opens. I can point it at any singular book cover, and it can go ahead and find the front cover itself and have that identification.

Once it's found the front cover, it can go ahead and find the front cover by itself. Straightens the cover if it's tilted or anything, and then can turn that into a page about the book. It may have the front cover artwork. Below that, it may have the title of the book. Then beneath that, a smaller line has the name of the author. We may have a couple of chips beneath that with different icons to try and make things as variable as possible.

We may have a chip with a calendar icon and have the release date. Also have an open book icon and have the number of pages that are there. We may also have another one for something else that we can think of, like how many pages or how long it could typically take to read the book.

Now, underneath all of this, we can have a summary of the book, maybe a couple of sentences and then some bullet points of an overview. Underneath that, the main thing is we're going to have a text bar so that myself and any user can actually ask questions about the book. Another button somewhere where I can then add it to my bookshelf.

If I've scanned a book that I've already read, I can then add it to my bookshelf to access quickly in the future. We need to go ahead and make an in-depth plan for this, and I'm going to go kick back and relax. Off now.
```

If you would rather start from something tidier, this is the same idea in five lines. Swap in your own app:

```text
I want to build a real iPhone app from an empty folder, called Mabel.
The home page is a bookshelf with all my books.
I tap the plus, the camera opens, and I point it at any book. It finds the front cover by itself, freezes, straightens the cover and turns it into a page about the book.
That page tells me what the book is about and who wrote it, with a text bar so I can ask the book questions, and I can add it to my shelf.
Help me make a plan.
```

### The brief, pasted underneath

I wrote this before filming. The more you give it up front, the less it has to guess. Notice the two things I asked Claude to propose rather than deciding them myself.

```text
WHO IT IS FOR
Anyone holding a book who wants to know what it is about, or wants to ask it questions.

SCREENS
1. Home: a library shelf with all my books. Plus button top right. Profile icon top left.
2. Camera: opens from the plus button.
3. Book page: my straightened cover, the title, the author, a short summary, a text bar to ask the book questions, and "add to library".
4. Profile: opens from the profile icon.

THE MAIN FLOW
1. I open Mabel and see my shelf.
2. I tap the plus. The camera grows out from the plus button until the whole screen is the camera.
3. While the camera is open, the plus rotates into an X to close it, and the profile icon turns into a photo library icon.
4. I point at a book. There is no shutter button: when it finds the front cover, it freezes by itself.
5. Or I tap the photo library icon and pick a photo I already have.
6. Either way: a shine runs around the outside of the cover, the cover is straightened from whatever angle it was at, and it turns into the book page.
7. On the book page I read the summary, ask questions in the text bar, and tap "add to library".
8. The book appears on my shelf.

ANIMATIONS (these matter, make them smooth)
- Plus button to camera: the camera opens out from where I tapped.
- Plus rotates into an X. Profile icon changes into the photo library icon.
- Cover found: freeze, shine around the edge, straighten, become the book page.

THE LOOK
Before any code, we mock up every page. I will give you the look from my own design library. Do not pick a style yourself. Keep it simple.

TWO THINGS I WANT YOU TO PROPOSE
- How the summary and the answers should work, and what you need from me for that.
- What goes on the profile page, given there are no accounts.

TESTING
The iPhone simulator is attached to this chat, but it has no camera. Use the photo library route to test there: I have four sample photos of books taken at an angle. Test everything after the photo in the simulator: finding the cover, straightening it, the animations, the book page, the questions, the shelf. I will test the live camera on my real iPhone.

LIMITS
- My books are saved on the phone. No accounts and no sign-in.
- If you do not recognise a book, say so. Do not make a summary up.
- No keys or secrets in anything shown on screen.

DONE MEANS
It is installed on my real iPhone. I scan real books with the camera, finishing with Atomic Habits, and each one gives me a summary and answers a question.
```

---

## 2. Design

When Claude came back with its first plan, I turned it down and told it exactly how I wanted the design done, so every screen was mocked up before any code. The references come from Taste, my own design library, which is connected to Claude. If you don't have Taste, use any set of screens you like (screenshots work) and ask Claude to blend them in the same way.

```text
Just so Claude knows exactly what to do. What we want to do is go ahead and create some mockups inside of Taste. I want to include:
- A bookshelf page
- A book page
- A profile page
- The camera page:

Use these 6 pieces from my Taste library as the design references. Look at all of them first with get_pieces on the Taste MCP, then blend what works across them. Never clone one.

- Book Picks (moves)
- Blue Journey Booking
- Training Readiness Metrics
- Compose and Scan Document
- BMI Goals Progress
- Soft Account Screen (moves)
```

Claude rewrote the plan around the mockups and I approved it. It drew the four screens, I approved them, it added the remaining states (empty shelf, a question answered, a book it didn't recognise), and then I said:

```text
Start building
```

---

## 3. Building and testing in the simulator

From here Claude built the app and the server, and tested every step after the photo in the simulator using my four sample photos. These are the prompts I sent while it worked, mostly design feedback after trying it.

A bug report, with a simulator screenshot attached:

```text
+ won't work
```

The first version had bright blue buttons. I wanted something calmer:

```text
Make all the buttons less blue, please. I think it doesn't really stand in the app. Maybe make them a nice, less AI sloppy, maybe beige or something or grey idk
```

```text
Try and follow a nice design system of something.
```

Giving it more of a brand, and simplifying the profile page. (Exposure is a font I had installed on my Mac. It isn't included in this repo, so the app falls back to the system serif.)

```text
Make the Mabel thing at the top its own unique font. I'm thinking the exposure VAR font that we have on the computer locally. My photo is too cropped. I can adjust it. Maybe we make my name the same kind of font, and we just try and have a bit more of a brand across this.

The reading speed, I want to get rid of the reading speed, please. I think we can then just have on the profile page a settings icon in the top-right-hand corner where that other button would be. It's fine to keep the reading speed, but just a settings which then opens up. Actually, you don't need a settings.
```

Checking the answers really come from Claude for each book, not a canned reply:

```text
does the chat work unqiely for all of them? [my Anthropic API key is in my secrets manager]
```

More feedback, with two simulator screenshots attached:

```text
We don't need the In Library button. Also, does it actually stream proper answers of the books? Does it have real knowledge of every single one?

Also, the plus button, I think, could be less shit. I think it looks okay, but it feels very 2D. The one on the left feels a bit nicer, the picture photo. But the photo needs not to be cropped again.
```

This is the answer to "what goes on the profile page": a short description of you as a reader, written from the books on your shelf.

```text
On the profile page, I want to get rid of the word "thing," and instead, just under the blocks of thing, write a description about the person, about their writing, about what books they like to read, and stuff like that. Then put a settings icon in the top-right-hand corner. You click that, and that will take you to the bit where it says where your data's stored, and it'll delete your books and stuff like that.
```

Every scan was opening the same book. The simulator was still using sample answers, because the server's Anthropic account had no credit yet. Once it had credit, each book got its own real page.

```text
Even if I scan in zero to one, it just automatically takes me to "Atomic Habits." Also, how am I going to get this on my phone to demo or not? Or how do we decide it's going to be less laggy?
```

---

## 4. Getting it onto a real iPhone

The simulator was slow on my Mac, and the live camera can only be tested on a real phone.

```text
my phone needs IOS27 to download and it's out of storage so can't download it. infact doens't matter we'll just demo on here but it's so laggyyy.
```

```text
I guess we could put it in an actual App Store Connect and then have it on my phone to preview, but then I don't know how I would actually preview it on my phone. Maybe screen record it.
```

Installing on the phone kept failing at the signing step. I thought it was because my Apple developer account sits under my company:

```text
still not, I think it's through [my company's] developer account
```

Claude was getting the build ready to pass App Store review. I only wanted to try it on my own phone:

```text
I'm not actually submitting it, mate. I just need you to get it so I can preview it on my phone.
```

---

## 5. Fixes on the real phone

Once it was on my phone, the real camera found the things the simulator never could.

```text
Make the app icon just an M. I've got it on my phone. It works.
```

Just to be clear about which M:

```text
No, not at the top of the app. Keep it the same at the top. It just meant the app icon, M with the beige background.
```

```text
iphone crashes when doing camera
```

```text
Also, if it's easy, could you centre the text on the profile page, like the description?
```

```text
it's not scanning a book
```

```text
also it takes ages to load after scanning if you select from library it works, anyway to speed up
```

The reader description sounded like a book report, not a description of a person:

```text
you think this is a good description, it should write about the person like Ned likes... or ... finds interest yk
```

```text
Also, after you click Add to Library, I think it should then just change to Added with a tick before the button disappears.
```

The last big change, with a screenshot of the book page attached. After a scan, your photo of the cover now lands on the page and then dissolves into the real cover artwork:

```text
I think the live scanning's working now. Anyway, I thought when it would put the images here, it would change the image to the digital artwork of the front cover after the scan, but match it up nicely so the transition's smooth.
```

```text
Just get the dissolve the scan into real artwork cover done ASAP and live, and then that's good.
```

---

## What I'd tell you to copy

1. Be really clear on what you want before you ask: who it is for, the screens, the main flow, and what done means.
2. Sort the design out before any code. Pick references you actually like and have every screen mocked up first.
3. Give Claude a way to test its own work. Mine was the simulator plus four photos of real books.
4. Then test it yourself on the real thing. The real phone found problems the simulator couldn't.
