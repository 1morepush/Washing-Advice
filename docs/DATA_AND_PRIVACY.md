# Data, Privacy, and Limitations

Where wardrobe data lives, what leaves your device, and what the project does not do yet. Back to the [overview](../README.md).

## Where your data lives

On your phone, and nowhere else unless you send it somewhere.

- **The wardrobe** is a SQLite database in the app's own documents directory —
  IndexedDB or OPFS on the web. Photographs and cutouts sit beside it in the
  same private storage. There is no account to sign into, and nothing is
  uploaded in the background unless you turn on sync. The Windows app keeps
  both under `%APPDATA%\1morepush\Washing Advice`.
- **Sync is off** until you turn it on. Then the server you chose keeps a copy of
  your garments, their history and their photos, which whoever runs that server
  can read. It runs by itself while the app is open, unless you turn that off.
  **Settings → Sync → Sync token → Delete the copy on the server** removes it.
  See [Syncing your devices](SYNC.md).
- **Weather** is off until you pick a city. Then the city search text and the
  chosen coordinates go to Open-Meteo, and nothing about the wardrobe does. See
  [Dress for the weather](FEATURES.md#dress-for-the-weather).
- **Listings** are kept in a table of their own beside the wardrobe, on the same
  phone, and are not synced.
- **A backup** is a file you make yourself, in Settings > Backup. See
  [Backup and restore](SELF_HOSTING.md#backup-and-restore). On an iPhone's home-screen web app,
  clearing site data erases the wardrobe, so make one now and then.
- **Nothing in this repository is anybody's real wardrobe.** The screenshots are
  a seeded demo build (`app/lib/main_demo.dart`) with an invented
  wardrobe. The clothes in the pictures are openly licensed photographs by other
  people, [credited here](DEMO_PHOTO_CREDITS.md). They
  are in the demo only, not in the app itself.

**What does leave the phone: the photographs you scan.** Identifying a garment,
reading a care label, sorting a pile, removing a background, looking at a stain
and writing a listing from photographs all upload that image to the backend
named in Settings, which forwards it to the model provider if a key is
configured. The default is `localhost`, so
out of the box the only machine involved is your own; point it at a hosted
server and your photographs go there instead.

**And three features send facts about your clothes rather than pictures of
them.** The Stylist sends the wardrobe as text — type, colour, pattern, fabric,
and the occasions you regularly wear each piece for — because
it already holds those and re-deriving them from forty photographs would cost a
multiple of the time. **Ask** sends the same kind of summary plus how each
garment is washed, along with the question you typed and the conversation so
far, so the answer can be about your actual clothes. **Looking up a price** sends
the title, brand, colours and kind of the garment you are selling, and the two
search phrases written for it; the server passes those to a web search
([Tavily](https://tavily.com)) and then to the model to read what came back.
**Checking a shop's link** sends that link to the server, which has Tavily fetch the
page and the model read it; your wardrobe is compared on the phone.
They all go to the same backend as everything else, and the Stylist and Ask are
capped so a large wardrobe does not put its whole contents into every request.
[Selling](FEATURES.md#sell-what-you-no-longer-wear) has the rest.

Unless you turn on sync, the server keeps no wardrobe. It never keeps
conversations. It holds a cache keyed by the
SHA-256 of an image so an identical re-scan is not paid for twice, and that cache
stores the *reading* rather than the picture, in memory, bounded, and gone when
the process restarts. It remembers the answer to a price search the same way,
for six hours. Questions are not cached at all: each one arrives with whatever
context it needs, is answered, and is forgotten. The request itself still passes
through, which is the thing to weigh when choosing a backend.

### The free tier is free, not private

Worth stating plainly, because it is the one part of this that is not the
server's to decide. The model behind every AI feature here is Gemini, and
Google's pricing page draws the line itself: on the **free tier your content is
used to improve Google's products**, and on the paid tier it explicitly is not.

That applies to everything described above once a key is configured — the
photographs, the wardrobe facts the Stylist sends, the questions Ask sends with
them, and the text a price look-up has Gemini read. (The search itself is
Tavily's, on terms of its own; what it is sent is two search phrases.) Running with `VISION_PROVIDER=fake`, which is the default, sends
nothing anywhere; there is no middle setting that keeps the features and opts
out of the terms.

So free and private pull in opposite directions here, and which one you want is
a choice this repository cannot make for you. It is named rather than buried
because the rest of this section is careful, and a careful section with one
quiet omission is worse than no section at all.

The free tier also has rate limits, sized for a person rather than a burst.
Google no longer publishes fixed per-model numbers — your project's actual
limits are in the AI Studio dashboard. In practice a bulk scan of a whole
wardrobe is the one thing likely to hit them, which is survivable: a garment
that fails comes back with its photograph so you can redo those few, and the
rest of the batch is unaffected. Going over a limit is refused, not billed;
nothing here can charge you unless you enable billing on the Google project the
key belongs to.

- [Gemini API pricing](https://ai.google.dev/gemini-api/docs/pricing)
- [Gemini API rate limits](https://ai.google.dev/gemini-api/docs/rate-limits)

---


## What it does not do yet

Stated plainly, because the code says so too.

- **Machine profiles, seeded or AI-identified, are still not verified against
  a manual.** A seeded brand archetype is flagged `isVerifiedModel: false`
  from the start; an AI-identified exact model is only as good as its own
  knowledge of that appliance. Both are meant to be corrected the first time
  a programme does not match the dial.
- **The Gemini provider is tested against a stub, not the live API.** It has
  been run for real — scans, labels and Ask answers from a live key are what
  found the cut-off answers fixed in 0.25.1 and the runaway names fixed in
  0.25.2 — but CI has no key, so nothing checks the live contract on each
  change. A smoke test does, when run by hand with a key:

  ```sh
  cd server
  GEMINI_API_KEY=... uv run python -m tools.smoke_gemini
  ```

  It exercises all three stages and reports which the API accepted. The key is
  read from the environment and never printed, and no error path echoes a
  response body — those can contain the image that was sent.
- **Live prices have never been fetched from the real services.** The search
  and the model's reading of what it finds are tested against stubs and recorded
  response shapes, and everything the model says about a comparable is checked
  by code before it is shown — but CI has no keys, so the first real search is
  the one made on a phone once the key is set.
- **No photograph has been taken on a physical device.** The app opens the
  phone's own camera (`ImageSource.camera`), iOS and Android are both declared
  for it, and the refusal paths are tested — but a container has no camera, so
  the happy path is unverified until someone runs it on a handset. That is the
  one thing here that needs hardware rather than code.
- **Scanning another device's code has not been tried on a handset.** It was run
  in Chromium with a recorded picture for a camera. The pictures it looks at are
  read in the app and dropped: none is stored or sent.
- **The bottom bar, the Rinse look and the picture viewer have only been seen in
  a web build.** Every screen was driven in a browser in Light, Dark and AMOLED
  and is covered by widget tests, but none of it has run on a handset. That
  includes the keyboard, the Back gesture, and the iPhone home-screen safe area:
  Flutter's web engine does not report it, so the app infers 34 points for an
  installed iPhone app held upright and believes the browser's own figure when
  it gives one. Swiping between several photos in the viewer is covered by tests
  only, because the demo has no garment with several.
- **The Sell tab has not run on a handset either.** Its screens are covered by
  widget tests, at a 320 px width and with large text among them, and the
  photographs it asks for come through the same camera that is unverified above.
- **A few instructions have no exact washing symbol.** A machine wash below
  30 °C or with no temperature, and dry cleaning with no solvent named, are left
  out rather than drawn wrongly, so a row of symbols can be shorter than the
  label. The words beside
  it are always complete.
- **Background removal is a small model, and small models have limits.** Cutouts
  are made by `u2netp`, a 4.6 MB salient-object network, because it is the
  largest one that fits the server's 512 MB (about 395 MB peak, measured; see
  [ADR 0010](adr/0010-small-learned-cutout-model.md)). It copes with a
  garment on a white board on carpet, which the earlier border-colour rule did
  not. It is still small: **thin straps, lace and open-weave knits, and
  white-on-white** (a white shirt on a white board) are the hard cases, and
  photographs still work best when the garment **fills the frame**. A garment
  hanging over three sides of a small board can still keep some of it. If the model
  cannot run, the server falls back to the older border-colour remover (set
  `CUTOUT_REMOVER=classical` to use it on purpose, which also cuts the peak to
  about 160 MB), and when neither is convincing it refuses rather than showing
  you the whole photograph as a "cutout". The last resort is the same as ever:
  paint it out by hand, then hand the rough result back for a second pass.
- **Cutouts are rate-limited separately from scans.** Cutting out costs CPU and
  memory rather than the Gemini allowance, so it has its own per-address limit
  (12 a minute, 600 a day) and at most three in flight at once. *Redo cutouts*
  waits out a refusal rather than failing.
- **The demo cutouts were made ahead of time.** They are genuine output from the
  shipping remover, run on real photographs, but the demo does not cut anything
  out while you use it. The photographs were also chosen because they cut out
  well; a cluttered one can come out worse.
- **Item matching cannot distinguish visually identical garments.** Three
  identical black t-shirts all match each other, which is why the matcher
  returns ranked candidates and the app asks rather than guessing. This one is
  not fixable by looking harder — the garments really are identical — which is
  why the answer was to stop needing the answer; see grouping below.
- **The wardrobe groups them instead.** Six identical socks are one row, which
  is the answer to the line above: the matcher's problem stops mattering once
  the app is not trying to tell copies apart. Copies are recognised from facts
  that were actually established — type, brand, size, composition, colour — and
  derived on the way to the screen rather than stored, so being wrong costs one
  tap and no data. Two garments with nothing recorded about them are *not*
  thereby the same garment, and it can be turned off.
- **The knowledge cache recognises an identical image, not the same label
  re-photographed** from a different angle. That needs embeddings.
- **A pile scan cannot sort garments the app has not met.** By design — it says
  which ones need identifying — but it does mean the feature is worth little
  until a wardrobe has been built up.
- **Occasions are learned only from wears that say what they were for.**
  Whether a hoodie belongs at work depends on the workplace, so the defaults can
  be overridden with a tag, or by wearing it to work on two days and saying so.
  Most wears are logged without an occasion, and it learns only what *does* go
  somewhere: never having worn the blazer to work does not take it off the list.
- **Co-wear links need history to exist.** A new wardrobe has none, so early
  suggestions rest on colour and usage alone. That is the designed behaviour
  rather than a failure state, but it does mean the feature is at its weakest
  exactly when someone first tries it.
- **The built outfit suggestions know kinds of pattern, not their scale.** A
  pinstripe and a deckchair stripe are both "striped", texture is read from the
  garment type and main fibre, and there is no opinion on proportion or fit,
  which is why every card shows its reasoning rather than presenting a verdict. The Stylist's section of Outfits is where that
  judgement is asked for instead, and it is somebody else's taste rather than
  something the app can defend.
- **Packing weights are typical dry weights for the garment type**, not for your
  particular coat. Useful for comparing two packing lists; not for an airline's
  scales.
- **Nothing rescans a care label automatically** — deliberately, because labels
  do not change. What changes is the garment, and that is both reportable and
  now detectable: photograph the places things wear and the app says what it can
  see, though it only ever asks rather than recording.
- **Wear detection is a second opinion, not an inspection.** It sees what a
  photograph shows, which is not the same as what a garment is doing. Findings
  below a confidence floor are dropped rather than shown, so it is quieter than
  a careful look and deliberately so — a feature that cried pilling at shadows
  is one people learn to ignore, and then they miss the real one.
- **Embeddings and the on-device OCR stage are modelled but not implemented.**
  The types and seams exist; those two stages do not.
- **"You already own this" is only as good as your colour names.** The check
  that stops the Stylist suggesting jeans you have compares colour *words*, so a
  garment whose colour was never named blocks nothing — silence is not sameness,
  the same rule the duplicate grouping follows. It errs towards showing a
  suggestion, which costs a glance, rather than hiding a good one.
- **Bulk adding needs you to say where each garment ends** — or to switch on
  one photo per garment, which makes every shot its own garment. Nothing infers
  the boundary from the photographs, and nothing is going to until getting it
  wrong costs less than a tap does.
- **The Stylist's "what I am missing" box is not remembered** between launches.
  It is session state rather than a saved setting.
- **On a phone, the web build is the one in use.** It is saved to the home
  screen and keeps its data in the browser's own storage, in small databases
  Drift puts in IndexedDB or OPFS. The installable iOS and Android builds are
  declared and tested in parts, but have not been used day to day.
- **The phone builds' notification setup has not been compiled here.** The
  evening reminder's Android manifest, Gradle desugaring, status-bar icon and
  iOS delegate follow the plugin's own example, but CI builds neither platform,
  so the first local `flutter build apk` or iOS build is what proves them.
- **Sync runs only while the app is open.** When it opens, when you come back to
  it, and shortly after a change. Nothing runs in the background, so a device that
  has not been opened is behind until it is.
- **Saved outfits and Sell listings do not sync.** They stay on the device they
  were made on. A backup carries both.
- **Sync has not been tried on a real iPhone**, nor with Neon or Tailscale. It is
  tested with two devices against the real server, in Chromium, and on SQLite and
  Postgres 16.
- **Backups are manual.** Nothing saves one for you, and the app only nudges on
  the Settings screen. A backup includes the Sell tab's listings, which sync does
  not carry. Sync is still the only way to keep two devices level.
- **The project offers no sync server.** You run one, on a free host or your own
  PC. [Syncing your devices](SYNC.md) has both.
- **The sync credential is a capability token, not an account.** No password and
  no recovery, and whoever holds it can read and change that wardrobe. The only
  way to revoke it is to delete the copy on the server and link again. This is
  written on the settings screen rather than buried here, because assuming an
  account is the natural mistake and the cost of it is someone's data.
- **The server cannot reject nonsense.** It stores opaque JSON keyed by id and
  has no opinion about garments, which is what keeps the domain in one language.
  That is right while every client is this codebase and wrong the moment a third
  party can write to it.

---

