# Running it yourself

Setup, the server, the demo, going back a version, backups and sync. Back to the [overview](../README.md).

## The setup scripts

`scripts/setup.ps1` (Windows) and `scripts/setup.sh` (macOS and Linux) look for
the tools, install the project's packages, and start the demo or the whole app.
They install nothing on the system: when a tool is missing they say where to get
it and stop. They never create or change a `.env` file.

You need [Flutter](https://docs.flutter.dev/get-started/install), and for the
server also [uv](https://docs.astral.sh/uv/getting-started/installation/), which
fetches the right Python itself. CI tests with the Flutter version pinned in
[`ci.yml`](../.github/workflows/ci.yml), and the scripts say so if yours differs.

| What it does | Windows | macOS / Linux |
|---|---|---|
| Open the demo, no server | `.\scripts\setup.ps1` | `./scripts/setup.sh` |
| Start the server and the real app | `.\scripts\setup.ps1 -Mode full` | `./scripts/setup.sh full` |
| Install packages only | `.\scripts\setup.ps1 -Mode install` | `./scripts/setup.sh install` |
| Only look for the tools | `.\scripts\setup.ps1 -Mode check` | `./scripts/setup.sh check` |

Both open Chrome. Add `-Device edge` (or `--device edge`) for another device from
`flutter devices`, and `-Port 8001` (or `--port 8001`) when 8000 is taken.

- **Windows says running scripts is disabled.** Start it with
  `powershell -ExecutionPolicy Bypass -File scripts\setup.ps1`.
- **Your Windows user name has a space in it.** The project can sit in a folder
  with a space. Flutter itself cannot be relied on to: put it somewhere like
  `C:\sdk\flutter`. The script warns when it is not.

## The server in Docker

[`docker-compose.yml`](../docker-compose.yml) builds the server and keeps synced
data in a named volume, `sync_data`, so it survives an update. The container does
not run as root. It needs Docker Compose 2.24 or newer.

```sh
# Optional: copy this and fill in the keys you have. Without it, scans return
# made-up answers and nothing leaves the machine.
cp server/.env.example server/.env

docker compose up --build
curl http://localhost:8000/v1/health
```

It answers on this computer only. To let other devices on your network reach it,
start it with `BIND_ADDRESS=0.0.0.0 docker compose up --build`, and read
[Turning on sync](#turning-on-sync) first: the server has no accounts.

Every setting is listed with its default in
[`server/.env.example`](../server/.env.example). Two are fixed by the compose file,
`PORT` and `SYNC_DB_PATH`, because they have to match the port and the volume.

CI builds the image and checks that it answers `/v1/health`.

## The public demo

<https://1morepush.github.io/Washing-Advice/demo/> is
[`app/lib/main_demo.dart`](../app/lib/main_demo.dart): the same app with a sample
wardrobe, prepared answers in place of the server, and every store in memory.

It is served from the same origin as the real app, so a browser would let it open
the real app's storage. Three things stop that:

1. **The demo's code** replaces the database, pictures, preferences, sync, backup
   and version switcher, and anything that still asks for the database gets an
   error.
2. **The published page** starts with
   [`demo_guard.html`](../app/tool/demo_guard.html), which takes the origin's
   databases, files, caches, service workers and preferences away from the page
   before anything else runs, and refuses requests to other sites. (Flutter's font
   host is the exception.) The layout tool refuses to publish a demo without it.
3. **A browser test**,
   [`demo_isolation_browser_test.mjs`](../app/tool/demo_isolation_browser_test.mjs),
   runs the real app, opens every screen of the demo beside it with and without
   the guard, and checks that everything stored is unchanged and that the demo
   never called a storage API.

Each deploy builds the demo again. A rollback publishes the last one built,
because it is kept in the same store as the earlier versions.

---

## Running it

Three parts, each of which runs independently, and **none of which needs an API
key or an account.**

### The domain core

Pure Dart, zero dependencies. The Dart SDK alone runs the whole suite — no
Flutter, no Android SDK, no emulator.

```sh
cd packages/wardrobe_core
dart pub get
dart test
dart run example/sort_demo.dart   # prints a worked laundry plan
```

### The backend

Python and [uv](https://docs.astral.sh/uv/).

```sh
cd server
uv sync --group dev
uv run pytest
uv run uvicorn app.main:app --reload   # http://localhost:8000/docs
```

The default vision provider is a **deterministic fake** derived from an image
hash, so the service starts and every test passes on a completely empty
environment. Background removal calls nothing external either: it runs a small
model (`u2netp`, 4.6 MB, Apache-2.0) that is bundled in the server package, with
a classical border-colour remover behind it as the fallback.

For real identification, set a [Gemini API key](https://aistudio.google.com/apikey):

```sh
GEMINI_API_KEY=... VISION_PROVIDER=gemini uv run uvicorn app.main:app
```

#### Deploying it

A phone cannot reach a development machine's `localhost`, so a real device
needs the server reachable over the internet. `render.yaml` at the repo root
is a [Render](https://render.com) Blueprint: **New + → Blueprint**, connect
this repo, **Apply**. It provisions a free web service that rebuilds on every
push to `main`, starts with the fake provider so the service is live
immediately, and only needs `GEMINI_API_KEY` set in the Render dashboard to
switch on real identification (`VISION_PROVIDER=gemini` alongside it). Live
prices for the Sell tab want one more, `TAVILY_API_KEY`, set in the same place;
without it the tab still works, minus the look-up. See
[Turning on live prices](FEATURES.md#turning-on-live-prices).

Free-tier services spin down after 15 minutes idle and take up to a minute to
wake back up — a "could not reach the server" on the first scan after a while
away is usually just that; trying again a minute later works.

`CORS_ALLOWED_ORIGINS` controls which browser origins may call the API
(`app/main.py` adds `CORSMiddleware`); it defaults to the project's GitHub
Pages origin, and `http://localhost:*` is always allowed for local
development.

A web build saved to a phone's home screen as a PWA does not reliably notice
a new deployment on its own — Safari's background service-worker checks are
particularly unreliable. **Settings → Advanced → App updates → Check for updates**
forces a fresh copy from inside the app: it unregisters the service worker,
clears what the browser cached, and reloads — the same result as deleting the
icon and re-adding it, without doing either.

#### Going back to an earlier version

If a release does not work, there are three ways back, from least to most
drastic. None of them touches your wardrobe: every version of the web app is
served from the same address, so they all read the same database, pictures and
settings.

**1. In the app: Settings → Advanced → Use an earlier version.** Every release
stays published under its own address (`/Washing-Advice/v/0.37.0/`) for the
newest five before the current one. The list shows each with its date; choose
one and confirm. The app reopens as that version and *stays* on it, including
when you open it from the home screen, until you tap **Back to latest** in the
bar across the top of the screen. A version is greyed out, with the reason, if
your wardrobe has been saved in a newer layout than it can read.

*If the app will not open at all:* open
`https://<owner>.github.io/Washing-Advice/?latest=1` in the browser. That
clears the choice and opens the newest version, with no screen needed. It acts
on the browser it is opened in: an app saved to an iPhone's home screen keeps its
own storage, separate from Safari's, so there the bar's **Back to latest** (or
deleting and re-adding the icon, as before) is the way. A version that has since
been dropped from the list lands on a page that clears the choice by itself.

**2. From GitHub, for everybody: Actions → "Roll back the web app" → Run
workflow.** This puts an earlier build at the *root* address that the home
screen icon opens, for every device, without rebuilding anything. Leave the
version empty for "the one before this", or type one (`0.37.0`); a version that
is not stored is refused with the list of what is. The rollback holds until a
release **newer than the one rolled back from** is merged. Pushes that do not
raise the version (docs, server, tests) redeploy the site but leave the rollback
alone; to end it sooner, run "Deploy web app to GitHub Pages" by hand with
`lift_hold` ticked. The run's summary says which applies.

**3. The server: Render dashboard → the service → Events → Rollback** on the
deploy you want. Separately, if the cutout model is the problem, set
`CUTOUT_REMOVER=classical` (see [the cutout notes](DATA_AND_PRIVACY.md#what-it-does-not-do-yet)).
The server is deliberately kept compatible with the older apps (below), so it
does not need rolling back to run an earlier app.

How it works: GitHub Pages replaces the whole site on every deploy, so the
deploy workflow keeps every build on an orphan branch, `web-builds` (one folder
per version, the newest six, one commit that is replaced each time), and lays
the site out again from it: the newest at `/`, the rest under `/v/<version>/`,
and a `versions.json` the app's list reads. `app/tool/web_site.dart` does the
layout and runs the same on a laptop; `app/tool/web_site_browser_test.mjs`
checks the redirect and the way-back bar in a real browser.

The honest limits:

* **A rollback does not undo data.** Anything added or changed in the newer
  version stays, and the older version may not show what it does not know.
* **A version older than your data is not offered.** Each build declares the
  layout of the databases it writes (`AppDatabase.currentSchemaVersion`,
  `ImageDatabase.currentSchemaVersion`); the newest build records the largest it
  has written in this browser, and the list greys out any version that reads
  less.
* **The first earlier version appears only after the next release.** The store
  starts empty; the list says "Earlier versions appear here after the next
  update" until then. Nothing published before this feature can be gone back to.
* **Two versions open at once** (two tabs, or the home screen app and Safari)
  share one database and are not supported: use one.
* **The server stays compatible, within a window.** `contracts/compat/` records
  what each recent release sends and needs, and the server's tests replay all of
  it. Server changes are additive across that window; see
  [`contracts/compat/README.md`](../contracts/compat/README.md).

One-time setup for the owner: nothing to switch on in repository settings, but
Settings → Actions → General → *Workflow permissions* must allow the workflows'
`contents: write` (it is requested per job; if the "Update the build store" step
is denied, choose "Read and write permissions"), and the `web-builds` branch must
not be protected against force pushes.

### The app

Flutter. It runs against seeded demo data with no backend at all:

```sh
cd app
flutter pub get
flutter test
flutter run -t lib/main_demo.dart -d chrome   # or any connected device
```

`flutter run` without `-t` starts the real app, which expects the server at
`http://localhost:8000` — editable in Settings, because a phone cannot reach a
development machine's localhost.

### Backup and restore

**Settings > Backup > Save a backup** writes one zip named like
`washing-advice-backup-2026-11-11.zip` and hands it to you: a download in the browser, the share sheet
on a phone (which includes "save to Files"), a save dialog on a desktop. It says
what is in it ("84 garments, 212 photos, 3 listings") and how big it is. Nothing
is uploaded anywhere.

It holds every garment (deleted ones too, so a deletion survives), the history,
saved outfits, listings, every photograph and cutout they use, and the settings
worth keeping: machines, the two sorting choices and the look. It does **not**
hold the sync token, the server address, the sync cursors or the evening reminder
time (that needs this phone's permission), so passing the file around never
shares the key to a synced wardrobe.

Inside: `manifest.json` (format version, app version, created-at, counts),
`data/*.json` (the same JSON the database and sync use) and `images/` (the
pictures, stored uncompressed, openable in any viewer). Reading is strict about
damage and relaxed about novelty: a truncated or altered file, or one whose
counts do not add up, is refused before anything changes; a backup from a newer
format is refused with "update the app"; keys it does not know are ignored.

**Restore from a backup** checks the file, shows when it was made and what it
holds, and asks how to apply it:

- **Merge** (the default) adds what is missing, keeps the newer of two copies of
  the same garment, outfit or listing (by `updatedAt`), unions the history by
  event id, and never deletes. A garment you deleted after the backup stays
  deleted, because the deletion is the newer copy.
- **Replace everything** makes the wardrobe exactly the backup, after a second
  confirmation that says how much will be lost.

Pictures are written first and the records in one database transaction, so a
failed restore leaves the existing wardrobe as it was. The sync cursors are
forgotten afterwards so the next sync re-sends what was restored. Settings shows
when the last backup was made, with a quiet note if there has never been one, or
it is over a month old and the wardrobe has grown.

**A backup cannot make itself in a web app**, because a browser saves a file
only when you tap. The nearest thing: at most once a week, when the wardrobe has
changed since the last backup (or there has never been one, and you have at
least three garments), a **Back up your wardrobe** card at the top of the
Wardrobe makes one in a single tap. **Later** puts it away for a week. On an
iPhone the file lands where Safari's downloads go, which is iCloud Drive →
Downloads unless that was changed, so it is off the phone too. The rule is
`offerBackupCard` in the core.

The app also asks the browser to **keep its data** (`navigator.storage.persist()`)
every time it opens, and Settings → Backup says whether it agreed. Without that
promise a browser may clear a site's storage when the phone runs short of space;
adding the app to the Home Screen helps, and a backup is the sure way.

The archive is built in memory, so it is as large as your pictures; a few
hundred garments is tens of megabytes.

### Turning on sync

Sync is off until you turn it on, and the app is fully usable without it.
[Syncing your devices](SYNC.md) has the steps, for a free host and for your own PC
through Tailscale, and how to link the second device.

What the server needs: it stores synced records and photos in `data/sync.db` by
default. Set `SYNC_DB_PATH` to move that, `SYNC_DATABASE_URL` to use Postgres
instead, or `SYNC_ENABLED=false` to serve no sync endpoints at all.

**Put it behind TLS if it leaves your own network.** The token is a bearer
credential, so anything that can read the traffic can read the wardrobe. The
app enforces this: it syncs to an `https://` address, or over plain `http://`
only to this device or a private network (`localhost`, `10.x`, `192.168.x`,
`172.16–31.x`, `*.local`), and refuses anything else before the token leaves
the device. A browser is stricter: the published web app is an `https://` page, so
it can only use an `https://` server, or one on the same computer.

To check the whole thing works, the end-to-end suite starts the real server and
drives two devices against it:

```sh
cd app
flutter test test/sync_e2e_test.dart      # needs `uv` on the PATH
```

---

