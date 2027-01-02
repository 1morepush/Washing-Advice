# Washing Advice

Photograph your clothes and their care labels, and the app tells you which loads to run and which program to choose on your own washing machine, with the reason for each choice.

> Instead of "wash cold", it says: **Delicates, 30°C, 800 rpm, extra rinse on**, and tells you it chose 30°C because your new red tee bleeds.

**[Open the demo](https://1morepush.github.io/Washing-Advice/demo/)**. It runs in your browser with a sample wardrobe. There is nothing to install or sign up for, nothing you do in it is sent anywhere, and reloading the page starts it over. Scans and AI answers in the demo are prepared; the sorting, care rules and stain checks are the real code.

It also keeps track of what is in the wash, suggests outfits for the weather, plans the week, and prices clothes you want to sell. It runs as a web page and as a Windows app, and can keep the two level through a server of your own. [docs/FEATURES.md](docs/FEATURES.md) covers all of it.

| Wardrobe | Loads to run | Treat a stain | What a label changed |
|---|---|---|---|
| ![Wardrobe](app/docs/screenshots/wardrobe-light.png) | ![Loads to run, each with its program and reasons](app/docs/screenshots/laundry-plan.png) | ![Stain treatment with a bleach soak refused](app/docs/screenshots/stain-advice.png) | ![Care label review](app/docs/screenshots/care-label-review.png) |

These are captures of the app running on the demo's sample wardrobe, which uses openly licensed photographs of real clothes ([credits](docs/DEMO_PHOTO_CREDITS.md)). There are [more in the feature guide](docs/FEATURES.md#screenshots).

## How it is built

A shrunken wool jumper cannot be undone, so **no laundry decision is made by a language model**. The AI turns photographs into facts, each with a confidence and a source. What to do about those facts is decided by ordinary code that gives the same answer every time, works offline, and can say why.

```mermaid
flowchart LR
    subgraph App["app/ (Flutter: web, phone, desktop)"]
        UI["Screens"]
        DB["Local database<br/>SQLite, or browser storage"]
    end
    Core["packages/wardrobe_core (plain Dart)<br/>care rules, sorting, stain checks,<br/>outfits, prices, sync merging"]
    subgraph Server["server/ (FastAPI)"]
        Vision["Reads photos and labels<br/>cache, then model"]
        Relay["Sync relay<br/>stores records, merges nothing"]
    end
    UI --> Core
    UI --> DB
    UI -- "photos" --> Vision
    UI -- "optional sync" --> Relay
    Vision -. "only with a key" .-> AI["Gemini, Tavily"]
    UI -. "only if turned on" .-> Weather["Open-Meteo"]
```

- **`wardrobe_core` knows nothing about Flutter, HTTP or SQL.** It has no dependencies, and everything else depends on it.
- **The server knows nothing about laundry.** It identifies garments, reads labels and cuts out backgrounds. It never says how to wash anything.
- **The app shows what the core decides.** The camera, database and server all sit behind interfaces, which is how the demo can be the real app with those parts swapped out.

Some decisions worth asking about:

- **Model suggestions are checked before you see them.** A model may propose bleach for a stain on wool. The core refuses that step and shows why. The [stain screen in the demo](https://1morepush.github.io/Washing-Advice/demo/#/item/demo-jumper/stain) does exactly this.
- **Care is stored as limits, not text.** "Cold" and "cold wash" cannot be compared; 30 and 40 can. Rules can only tighten a limit, so the order they run in does not matter. A scanned label overrides the general rule for its fiber. ([ADR 2](docs/adr/0002-normalised-care-model.md), [3](docs/adr/0003-typed-rule-table.md), [4](docs/adr/0004-label-overrides-rules.md))
- **History is a log of events.** Wears and washes are added to it, and undoing one adds an event too. Counts are worked out from the log, so two devices that each recorded a wash merge without losing either. ([ADR 5](docs/adr/0005-events-as-source-of-truth.md))
- **The cheapest way to an answer goes first.** A photo seen before is answered from a cache before a paid model is asked. ([ADR 7](docs/adr/0007-cost-ordered-vision-pipeline.md))
- **Prices come from a search that can be cited**, not from a model's memory, and the core does the arithmetic. ([ADR 9](docs/adr/0009-selling-on-depop.md))
- **Old versions keep working.** The last five web releases stay published so a bad one can be backed out of, and the server's tests replay what each of those versions sends. ([contracts/compat](contracts/compat/README.md))
- **The demo cannot reach the real app's data**, although both are on one web address and share browser storage. A browser test runs both and compares everything stored. ([How](docs/SELF_HOSTING.md#the-public-demo))

[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) has the full design, and [docs/adr/](docs/adr/) the reasoning behind each decision.

## Run it

You need [Flutter](https://docs.flutter.dev/get-started/install). The server also needs [uv](https://docs.astral.sh/uv/getting-started/installation/). No API key or account is needed: without a key, scans return made-up answers.

```powershell
# Windows
.\scripts\setup.ps1              # the demo
.\scripts\setup.ps1 -Mode full   # the server and the real app
```

```sh
# macOS or Linux
./scripts/setup.sh               # the demo
./scripts/setup.sh full          # the server and the real app
```

The scripts install the project's packages and nothing else. If Windows refuses to run scripts, use `powershell -ExecutionPolicy Bypass -File scripts\setup.ps1`.

To run only the server, in Docker:

```sh
docker compose up --build        # http://localhost:8000/v1/health
```

Keys for real scanning, hosting, backups and going back a version are in [docs/SELF_HOSTING.md](docs/SELF_HOSTING.md). Syncing a phone and a computer is in [docs/SYNC.md](docs/SYNC.md), and the Windows app in [docs/DESKTOP.md](docs/DESKTOP.md).

## Tests

```sh
# The core: plain Dart, no Flutter needed
cd packages/wardrobe_core
dart pub get
dart analyze --fatal-infos --fatal-warnings
dart test
dart run example/sort_demo.dart      # prints a worked laundry plan
```

```sh
# The app. The sync test starts the real server, so it needs uv.
cd app
flutter pub get
flutter analyze --fatal-infos --fatal-warnings
flutter test
```

```sh
# The server
cd server
uv sync --group dev
uv run ruff check app tests
uv run mypy app
uv run pytest
```

[CI](.github/workflows/ci.yml) runs all of this on every pull request, along with the formatters, a Docker build, sync on Postgres, and browser tests of the demo's isolation, the rollback page and the security policy.

## Limits

- It has never been run on a physical phone as an installed app. On a phone it is used as a web page saved to the home screen.
- Machine programs come from typical models of each brand, or from a model's knowledge of yours. Check them against the dial.
- On Gemini's free tier, Google may use the photos you send to improve its products. Without a key, nothing is sent.
- Sync has no accounts. Whoever holds the sync token can read and change that wardrobe. Saved outfits and Sell listings do not sync.
- Sync and the web app's security policy have not been tried in Safari on a real iPhone.
- The Windows app is unsigned, and there is no download until a version is tagged.
- The background remover is small, and struggles with thin straps, lace and white on white. Cutouts can be fixed by hand.

[The full list](docs/DATA_AND_PRIVACY.md#what-it-does-not-do-yet) is longer.

Security: [SECURITY.md](SECURITY.md) says how to report a problem and run your own server safely, and the [security review](docs/SECURITY_REVIEW.md) what was checked and what remains.

## Documentation

| | |
|---|---|
| [Features](docs/FEATURES.md) | What the app does, screen by screen |
| [Running it yourself](docs/SELF_HOSTING.md) | Setup, hosting, backups, going back a version |
| [Sync](docs/SYNC.md) | Keeping a phone and a computer level |
| [Desktop](docs/DESKTOP.md) | The Windows app |
| [Data and privacy](docs/DATA_AND_PRIVACY.md) | Where data lives, what leaves the device, known limits |
| [Security review](docs/SECURITY_REVIEW.md) | What was checked and what was found |
| [Architecture](docs/ARCHITECTURE.md) and [decision records](docs/adr/) | The design and the reasons for it |

## License

Not chosen yet. The bundled Nunito font is under the [SIL OFL 1.1](https://scripts.sil.org/OFL) ([details](app/assets/fonts/README.md)). The bundled cutout model, `u2netp`, is under [Apache 2.0](http://www.apache.org/licenses/LICENSE-2.0) ([source and checksum](server/app/services/images/models/NOTICE.md)).
