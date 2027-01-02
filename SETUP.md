# Your own Tindle OS website

The website is optional. It lets you send books, manga and articles to your Kindle, add to-dos from a computer or phone, and send new versions of Tindle OS over Wi-Fi. You run your own copy, with your own password and your own data.

## The short way

1. Press **Deploy to Cloudflare** in the [README](README.md). You need a free Cloudflare account and a free GitHub account.
2. When it asks for `PASSWORD`, think of a new one with 12 characters or more.
3. When it's done, it shows the address of your site. Go on with [Connect the Kindle](#connect-the-kindle).

For a new version later: in your copy on GitHub, open **Actions**, **Get the newest version**, **Run workflow**. Cloudflare publishes it by itself, and the Kindle gets it with its next Sync.

The rest of this page is for doing it from your own computer.

## What you need

- A free Cloudflare account.
- Node 22 or newer.
- This project on your computer.
- Tindle OS on your Kindle (see [README.md](README.md)).

## Put it online

```sh
cd website
npm install
npx wrangler login
npm run deploy
npx wrangler secret put PASSWORD
```

- `npm run deploy` packs the Kindle app into the site, checks it and publishes it.
- Then choose a password of 12 characters or more. Until there is one, nobody can sign in.
- When the deploy finishes, Wrangler prints the address of your site.

The site is meant to stay within Cloudflare's free plan, where going over a limit makes things fail instead of costing money.

## Use your own domain

1. Copy `website/wrangler.jsonc` to `website/wrangler.mine.jsonc`. Git ignores this file, and `npm run deploy` uses it when it exists.
2. Add your domain to it:

   ```jsonc
   "routes": [{ "pattern": "tindle.example.com", "custom_domain": true }],
   ```

3. Keep the same `name`. A new name is a new Worker, and its data starts empty.
4. Run `npm run deploy`.

## Connect the Kindle

1. On your website, open **Kindle**, then **Sync and connections**, and choose **Connect a Kindle**. It shows a code.
2. On the Kindle, open **More**, **Connection**, then **Connect your website**.
3. Type your site's address (replace the one already filled in) and the code.

After that, tap **Sync** under **More** to swap changes, fetch books and get anything new. The Kindle also does this by itself, once a day unless you choose weekly, monthly, every few hours or never, when you open or wake it. It turns Wi-Fi on for that and off again afterwards. Below 15% battery it waits, unless it is charging.

## Updates

The Kindle app travels inside your website. To send a new version, get the newer code (or change it yourself) and run `npm run deploy` in `website`. The Kindle offers it at the next Sync. It checks every file before changing over, and if the new version can't start, the one before it comes back. The reason shows up on the website, on Home.

Each version has a name, in `app/version`, and a number that only counts updates. The Kindle only takes one with a higher number than its own.

Updates never change `main.lua`, the small starter file. A change there has to be copied over USB.

## Give it more of the Kindle (optional)

- Tindle OS switches off the KOReader extras it doesn't need. The switch is under **More**, then **System**, and counts from KOReader's next start.
- In KUAL, open **KOReader** and choose **Start KOReader (no framework)**. Amazon's own screens are stopped while Tindle OS runs, which frees memory, and come back when you leave. Check once that Wi-Fi, sleep and the power button still work for you. If they don't, use **Start KOReader** as before.

## Your calendar

A calendar link opens the whole calendar for anyone who has it, so treat it like a password. For iCloud, make a separate calendar for what you want on the Kindle, then on an iPhone: **Calendar**, **Calendars**, the **i** next to it, turn on **Public Calendar**, **Share Link**, **Copy**. Paste it on your website under **Kindle**, **Sync and connections**, **Your calendar**. The server keeps it, reads the calendar for you, and never shows the link again. To take access away, turn **Public Calendar** off.

## Music and Claude usage (optional)

- **Music** needs Spotify Premium and an app of your own at developer.spotify.com. Its redirect address is `https://<your site>/api/music/back`. The website shows the steps on the Kindle page, under **Pages**.
- **Claude usage** comes from `extras/claude-usage.mjs` on a Mac. The website gives you a code and the command. It sends numbers and model names, never text, file or project names. `node extras/claude-usage.mjs remove` takes it off again.

## Privacy

- Everything behind `/api/` needs your password or your Kindle's key.
- Plain http is redirected to https.
- The Kindle checks the website's certificate itself.
- Only a connected Kindle can fetch the Kindle app from your site.
- Cloudflare stores your data and could technically read it.

## Run it on your computer

Put a line `PASSWORD=` followed by 12 characters or more in `website/.dev.vars`, then:

```sh
cd website
npm run dev
```

The site is at http://localhost:8788.

To change the password of your online site, run `npx wrangler secret put PASSWORD` again.

## Notes for working on the code

- `tindle.koplugin/main.lua` is the starter. Keep it small, because updates never touch it. Everything else is in `app/`.
- Nothing here may take KOReader down. Timers go through `app/safe.lua`, pages are guarded in `app/page.lua`, and `app/guard.lua` catches errors in KOReader itself, brings Tindle OS back when nothing is left on screen, and restarts after a storm of errors.
- Test the Kindle app with `npm run tested` in `website`, or in real KOReader with `dev/ko.sh test` (see the README). `pack.mjs` gives a changed app the next number and refuses code that has not passed, unless you say `anyway`.
- `dev/monkey.sh SECONDS HOME [HOW MANY]` lets robots tap, swipe, sleep, wake and open books at random in copies of a test home. Run it before a big release.
- `dev/kindle.sh make FOLDER` turns a copy of a Kindle's files into a virtual one with real KOReader (Docker, and KOReader's Linux file in `dev/kindle/download`). It takes the website key out first. `up`, `tap`, `shot` and `lua` do the rest.
- Never write temporary files into KOReader's `cache` folder. It keeps a list of what is there and fails when a file disappears.
- `website/src` is one Cloudflare Worker and one Durable Object. No R2, no D1, no outside libraries. It is a mailbox: a file is deleted once the Kindle has it, a wallpaper leaves a small preview, and nothing waits longer than 30 days.
- `website/public/rules.js` and `names.js` follow the same rules as `app/store.lua` and `app/library.lua`. Change both sides together.
- The hills come from the Kindle's own Lua everywhere. `kindle.mjs` translates it, `public/kindle/` runs it (`koreader.js` stands in for KOReader), and `public/valley.js` puts the colour in. `website/test/hills.json` holds both sides to the same lines.
- Doodles come from Matita's icons: `node dev/doodles.mjs FOLDER`, with a copy of that project, draws them again. `dev/doodles.json` says which.
- The homepage answers at `/?home`. With `"FRONT": "home"` under `vars` it's also what visitors see at `/`.
- `website/public/setup.txt` is what an AI reads to help somebody set this up. Change it when a step changes.
- A look is a folder in `looks/` with a `look.lua` and its drawings, and a line in `looks/looks.json`. `week` shows how a look can lay out the page its own way; the top of `app/looks.lua` lists everything a look can do.
- `website/version.json` holds the update number and which code last passed the checks.
- Drawings are in `app/art`, words and sounds in `app/data`. `pack.mjs` copies both to the website. `dev/noise.mjs` makes the grain.
- Records have a letter: t things, m marks, e events, h highlights, w words, r reading days, b books, s settings. The newest change wins.
- The guide is `website/public/guide.html`. Change it when a feature changes.

## Keep the jailbreak safe

Never update the Kindle's firmware, and never tap **Restore** under Rename OTA Binaries in KUAL. Updating KOReader is fine.
