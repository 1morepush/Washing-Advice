# Syncing your devices

Sync is optional. It copies your garments, their history and their photos
between your own devices. Saved outfits and Sell listings stay on the device
they were made on. Back to the [overview](../README.md).

You need a server. Choose one:

| | A. Hosted | B. Your own PC |
|---|---|---|
| Works when your PC is off | Yes | No |
| Where your photos are kept | Render and Neon | Your PC |
| Extra app on the phone | None | Tailscale |
| Room | 1 GB on Neon's free plan; the server stops at 800 MB | Your disk |

Make a backup first: Settings → Backup.

The server address in Settings is used for scanning as well as sync. Whichever
server you choose needs your Gemini key, or scans return made-up sample results.

Neither setup has been tried from a real iPhone yet. The server has been tested
with SQLite and with Postgres 16, and the app in Chromium.

## A. Hosted, with a free database

1. Create a project at <https://neon.com> and copy its **connection string**. It
   starts with `postgresql://`. It is a password: do not share it or put it in
   a file in this project.
2. At <https://render.com> choose **New → Blueprint**, pick this repository and
   apply it. If you already have the service, skip this step.
3. Open the service's **Environment** page. Set `SYNC_DATABASE_URL` to the
   connection string. For real scans, also set `GEMINI_API_KEY`, and set
   `VISION_PROVIDER` to `gemini`.
4. Check that `SYNC_ENABLED` and `SYNC_REQUIRE_DATABASE` are both `true`, save,
   and wait for the service to restart.
5. Open `https://YOUR-SERVICE.onrender.com/v1/health`. An answer means it is up.
6. Continue at [Link your devices](#link-your-devices).

The free server sleeps when idle. The first sync after that can take a minute.

## B. Your own PC, through Tailscale

Tailscale is a private network between your own devices. Its Serve feature gives
your PC an `https://` address, which the web app needs: a browser will not let a
secure page talk to a plain `http://` address.

1. Install Tailscale on the PC and the iPhone, and sign in to the same account
   on both.
2. In the Tailscale admin page, under **DNS**, turn on **MagicDNS** and **HTTPS
   Certificates**.
3. Install [uv](https://docs.astral.sh/uv/getting-started/installation/) on the
   PC.
4. For real scans, create `server\.env` containing:

   ```
   VISION_PROVIDER=gemini
   GEMINI_API_KEY=your key
   ```

5. In PowerShell, from this project's folder, start the server and leave the
   window open:

   ```powershell
   cd server
   uv run uvicorn app.main:app --host 127.0.0.1 --port 8000
   ```

6. In a second window:

   ```powershell
   tailscale serve --bg 8000
   ```

   It prints an address like `https://my-pc.example.ts.net`. Use **serve**, not
   **funnel**: funnel would put your server on the public internet.
7. On the iPhone, with Tailscale connected, open that address followed by
   `/v1/health` in Safari.
8. Continue at [Link your devices](#link-your-devices).

Your wardrobe is kept in `server\data\sync.db`. To copy it, stop the server
first, then copy the whole `data` folder. The PC must be awake and the server
running for a sync to work. To allow more than 400 MB for one wardrobe or 800 MB
in total, set `SYNC_MAX_ACCOUNT_BYTES` and `SYNC_MAX_TOTAL_BYTES` in
`server\.env`; `0` means no limit.

If you use the app from a different web address than the project's own, add it to
`CORS_ALLOWED_ORIGINS`.

## Link your devices

Start from either device. With a phone and a computer, start on the computer, so
that the phone can scan its screen. An empty wardrobe is fine: both devices end
up with everything.

**To fill a new computer from your phone:** open the app on the computer, press
**Bring my clothes from my phone** and then **Show a code for my phone**. On the
phone go to **Settings → Sync → Link a device**, press **Scan the code**, and
agree. Keep both open: the computer says when your clothes have arrived, and
their photos follow. The phone keeps everything.

For any other two devices:

1. On the first device, open **Settings → Advanced** and enter the server address.
2. Go to **Settings → Sync → Link a device** and press **Turn on sync**.
3. Press **Show the code** for a square to scan, or **Copy the code** to send it
   to yourself.
4. On the other device, do one of these:
   - **Scan** it: on a phone, open the app, go to **Settings → Sync → Link a
     device** and press **Scan the code**.
   - **Paste** the code under **Settings → Sync → Link a device**. A new device
     also offers **Link to my other device** on its first screen.
   - **Type it by hand instead**: the server address and the key.
5. It names the server and asks before joining. Tick **The code is from my own
   device** if it asks, then press **Link this device**. Keep the app open until
   it finishes: the first sync sends every photo.

If both devices already have garments, both sets are kept.

**On an iPhone, scan from inside the app**, not with the Camera app. The Camera
app opens a Safari tab, and the app on your Home Screen can keep a separate
wardrobe. The pictures are read on the phone; none is saved or sent.

**The code is the key to your wardrobe.** Anyone who has it can read and change
everything, and it cannot be recovered. Show it only to your own devices, delete
the message you sent it in, and keep a copy in your password manager.

## After that

Linked devices sync when the app opens, when you come back to it, and shortly
after a change. Nothing runs while the app is closed. Turn this off with **Sync
by itself** and use **Sync now** instead. A photo another device has not sent yet
is looked for again a few times while the app is open.

Under **Settings → Sync → Sync token**:

- **Unlink this device** stops this one syncing. Nothing is deleted anywhere.
- **Delete the copy on the server** removes every garment and photo from the
  server, and that key stops working for good. Your devices keep what they have.
  To sync again, turn on sync afresh and link each device with the new code. This
  is also what to do if somebody else has seen the code.

**Changing servers:** enter the new address on each device. Each sends everything
again at its next sync.

**If the server's database was emptied or replaced:** the devices do not notice,
and send only what changes. Unlink each one, turn on sync again on the first, and
link the others with the new code.

## When something is wrong

| What it says | What to do |
|---|---|
| Could not reach the server | A: wait a minute and retry. B: check that the PC is awake, the server window is open and Tailscale is connected on both. |
| The server does not offer sync | `SYNC_DATABASE_URL` is not set (A), or the address is wrong. |
| The sync token was rejected | Link the device again with a fresh copy of the code. |
| The server has no room left | Garments still sync. Raise the limits (B) or use a larger database plan (A). |
| Photos are not on the server yet | Open the app on the device that took them. |
| The server is too old to hold photos | Update the server. |
