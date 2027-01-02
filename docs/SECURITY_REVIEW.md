# Security review

January 2027, for version 0.50.0. A read through the code with fixes as it went,
plus the tests and scans named below. It was not a penetration test, and nobody
outside the project has reviewed it. Nothing was tried against the hosted server.

## Found and fixed

| Severity | What was wrong | What changed |
|---|---|---|
| High | Anybody could send the server a request of any size. Photographs were checked one by one, but only after the whole request had been taken in. | A request is cut off while it is arriving: 52 MB for an upload form, which is six photographs at 8 MB and some room, and 16 MB for anything else. `server/app/core/http_guard.py` |
| Medium | On Render, a caller could choose the address it was counted under by sending its own `X-Forwarded-For`, and so never reach a limit. | On Render, only `CF-Connecting-IP` counts. Everywhere else, the address the web server reports. |
| Medium | A Gemini key pasted with a line break inside it was quoted back in an error, which was logged and could be shown in the app. Google also names the key in some refusals. | Errors carry the kind of failure and not its text, keys are cut out of Google's messages, the key is trimmed, and it is left out of the settings' printed form. |
| Medium | A small image file can unpack to an enormous picture. Worn-photo scans checked for that; cutouts did not. | Cutouts refuse a picture over 40 megapixels before unpacking it. |
| Medium | A few kilobytes of backup file could unpack to gigabytes and take the app down. | A backup that unpacks to more than 256 MB beyond its own size is refused. See "Backups" below. |
| Medium | The web page had no rule about what it may run. | A Content-Security-Policy. See "The web page" below. |
| Low | A saved listing's link could be any kind of address, and can arrive in a backup or over sync. | Only `http` and `https` links open. |
| Low | Workflows named actions by tag, which the action's owner can move. Two workflows left a token that can write to the repository where build tools could read it. | Every action is named by commit, and the token is no longer left behind. CI jobs can only read the repository. |
| Low | Pillow, certifi and the test HTTP client had known advisories. | Updated. One Pillow advisory has no fix yet; see below. |
| Low | Answers had no headers telling a browser not to guess their type or frame them. | Added to every answer. |

## Looked at, and nothing to fix

* **Fetching addresses people type.** The server never opens one. A shop link is
  passed to the search service, which opens it from its own network. Links to
  private addresses, or with a password in them, are refused anyway.
* **Separate wardrobes.** Every sync query is for one account, and the account
  is the SHA-256 of the token. The token is never compared with a stored one. It
  is hashed and looked up, so there is no comparison whose timing would help
  someone guess. Tokens shorter than 32 characters are refused.
* **Which sites may call the server.** The published site, and `http://localhost`
  for development. No cookies are used, so a page elsewhere has nothing to
  borrow.
* **Text from web pages shown to the AI.** It is marked as untrusted, the answer
  has to fit a fixed shape, and a price is kept only if it is on the page.

## Secrets and personal data in the repository

Every version of every file reachable from every public branch and pull request
was scanned, in two ways: gitleaks, and a separate script that also read the
metadata of every image. All the historical screenshots were looked at.

* **No real keys, tokens or passwords.** gitleaks reports two, both made-up keys
  in tests, listed in `.gitleaksignore`.
* **No wardrobe data and no photographs.** The 240 images are icons, drawn
  screenshots of the demo wardrobe and generated test pictures. None has a
  location in its metadata. (Since that scan the demo has gained openly licensed
  photographs of clothes, [credited here](DEMO_PHOTO_CREDITS.md),
  with their metadata removed.)
* **A personal email address** is the author of 8 commits on `main`. Changing
  that would mean rewriting public history, which was not done. Newer commits
  use GitHub's private address.
* **`web-builds`** holds built copies of the app. It is replaced on each release,
  so only the snapshot there now could be scanned, and earlier ones could not.

CI repeats the gitleaks scan, and checks dependencies against the OSV database,
on every push.

## The web page

`app/web/index.html` lets the page run files from its own site, two inline
scripts named by their hash, and WebAssembly. `app/tool/csp_browser_test.mjs`
loads the real release build in Chromium at `/Washing-Advice/` and checks that,
under the policy, the app:

* draws, and keeps a garment after being reopened
* takes a chosen photograph, and runs the cutout model on the device
* reaches a server at an address the build has never heard of
* saves a backup and opens it again
* fetches nothing from anywhere else

It also checks that script injected into the page does not run. This was done in
Chromium on Windows. **It has not been tried in Safari on an iPhone.**

## Backups

There is no limit on a backup's size, because any limit would one day refuse
somebody's real wardrobe. What is limited is how much *bigger* than the file its
contents may be. Photographs are stored as they are and grow by nothing. A test
writes and reopens a wardrobe of 3,000 garments and 12,000 pictures, over
300 MB. The owner's own backup file was not available to try.

## First sync, with two devices

Tried against the server with its default limits:

* A picture just under 8 MB is accepted, and one just over is refused.
* A push of 2,000 records at 6 KB each is accepted, at 11.6 MB. A garment with no
  history to speak of is about 1 KB.
* After 237 small pictures in a row the server asked for a pause of 42 seconds.
  The app waits for pauses up to 90 seconds and carries on by itself.
* The daily limit is 5,000 requests for one wardrobe, both devices together. One
  device sending 2,000 pictures and the other fetching them is about 4,000. A
  bigger wardrobe finishes the next day, or sooner with
  `SYNC_RATE_LIMIT_PER_DAY` raised on your own server.

## What remains

* **A sync token can be revoked only by deleting what it opens.** Settings → Sync
  → Sync token → Delete the copy on the server does that, and the token is refused
  from then on. The devices keep their wardrobes and link again with a new one.
* **Synced data is readable by whoever runs the server.**
* **The AI endpoints are open.** Somebody with many addresses can use up the
  day's allowance for everyone. Nothing leaks, but scanning stops until the next
  day. Limits are kept in memory, so a restart forgets them.
* **The policy does not stop data leaving** a page that has been taken over,
  since the server can be any address a person types. It is there to stop the
  page being taken over.
* **Everything at `1morepush.github.io` shares one browser storage.** Any other
  project published there could read the wardrobe, and so can earlier versions of
  this app, which have no policy. Publish nothing there that is not trusted.
* **GitHub Pages cannot send headers,** so the page cannot refuse to be framed by
  another site.
* **Pillow, CVE-2026-137940.** A crash in `ImageMath` division, in every release
  up to 13.0.0, with no fix published on 1 January 2027. The server never uses
  `ImageMath`. CI ignores it until 1 April 2027 and then asks again.
* **Render's edge.** That a forged `CF-Connecting-IP` is refused comes from
  [Render's own article](https://render.com/articles/host-pocketbase-on-render),
  and was not tried on the live service. Traffic inside Render's private network
  does not pass the edge.
