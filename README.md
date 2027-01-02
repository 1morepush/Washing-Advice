# Washing Advice

An AI wardrobe and laundry assistant. Photograph your clothes to build a digital wardrobe, scan their care labels once, and get exact wash loads translated to *your* machine's programmes — with the reasoning behind every choice.

> Instead of "wash cold", it says: **Delicates, 30°C, 800 rpm, extra rinse on** — and tells you it chose 30°C because your new red tee bleeds.

**[Try the live interactive demo](https://1morepush.github.io/Washing-Advice/demo/)** — seeded sample wardrobe, runs completely in memory, resets on reload, no account or backend required, and isolated from the real web app on the same origin.

## The rule everything is built around

**No laundry decision is ever made by a language model.** Ruining a wool sweater has no undo, so the AI layer is strictly confined to *perception* (turning pixels into facts with confidence and source). Every judgement about sorting, temperature, spin, drying, stain safety, and pricing is made by deterministic, offline, exhaustively tested pure-Dart code in [`packages/wardrobe_core`](packages/wardrobe_core).

## Screenshots

| Wardrobe | Laundry stages | Loads to run | Stain safety vetting |
|---|---|---|---|
| ![Wardrobe](app/docs/screenshots/wardrobe-light.png) | ![Laundry stages](app/docs/screenshots/laundry-piles.png) | ![Laundry plan](app/docs/screenshots/laundry-plan.png) | ![Stain advice](app/docs/screenshots/stain-advice.png) |

| Care label review | Outfits | Sell & price evidence | Wear calendar |
|---|---|---|---|
| ![Care label review](app/docs/screenshots/care-label-review.png) | ![Outfits](app/docs/screenshots/outfits.png) | ![Sell](app/docs/screenshots/sell.png) | ![Calendar](app/docs/screenshots/calendar.png) |

Captured from real web builds of [`app/lib/main_demo.dart`](app/lib/main_demo.dart) via `app/tool/screenshots.mjs`. See all 32 screenshots and feature details in [docs/FEATURES.md](docs/FEATURES.md).

## 60-second quickstart

Everything runs locally with **no API key and no account** (the backend defaults to a deterministic fake provider).

**1. Open the hosted demo** — [1morepush.github.io/Washing-Advice/demo/](https://1morepush.github.io/Washing-Advice/demo/)

**2. Run locally with one command** (checks prerequisites without silently installing system software):

```powershell
# Windows (PowerShell) — run the demo (add -Mode full for server + app)
.\scripts\setup.ps1
```

```sh
# macOS / Linux (sh) — run the demo (pass "full" for server + app)
./scripts/setup.sh
```

**3. Self-host the backend with Docker Compose** (non-root container with a persistent `sync_data` volume):

```sh
cp server/.env.example server/.env   # optional; fake provider works with no keys
docker compose up --build            # http://localhost:8000/v1/health
```

**4. Run the pure-Dart domain core** (no Flutter or emulator required):

```sh
cd packages/wardrobe_core
dart pub get && dart test
dart run example/sort_demo.dart
```

More options (Render Blueprint, backups, version rollbacks, live Tavily prices, CORS) are in [docs/SELF_HOSTING.md](docs/SELF_HOSTING.md).

## Architecture

```mermaid
flowchart LR
    subgraph Client["Flutter client (app/) — Mobile, Web, Windows"]
        UI["Screens & Riverpod state"]
        Core["packages/wardrobe_core\n(Pure Dart: care rules, sorter,\nstain vetting, sync merge, pricing)"]
        LocalDB["Local storage\nSQLite / Drift (IndexedDB or OPFS on web)\n+ isolated in-memory demo"]
        ONNX["On-device cutout\n(u2netp via ONNX Runtime Web)"]
        UI --> Core
        UI --> LocalDB
        UI --> ONNX
    end

    subgraph Server["FastAPI server (server/)"]
        API["REST + SSE endpoints\n(/v1/scan, /v1/care, /v1/sell, /v1/sync)"]
        Pipe["Cost-ordered pipeline\n(knowledge cache → u2netp → LLM)"]
        SyncDB["SQLite sync relay\n(SYNC_DB_PATH, opaque JSON)"]
        API --> Pipe
        API --> SyncDB
    end

    ExtWeather["Open-Meteo\n(optional city weather)"]
    ExtAI["Gemini API\n(optional, VISION_PROVIDER=gemini)"]
    ExtSearch["Tavily Search\n(optional, TAVILY_API_KEY)"]

    UI -- "HTTPS / localhost" --> API
    UI -. "city query & coords only" .-> ExtWeather
    Pipe -. "if configured" .-> ExtAI
    Pipe -. "if configured" .-> ExtSearch
```

```text
packages/wardrobe_core/   Pure Dart domain core — every laundry decision
server/                   FastAPI perception layer & optional sync relay
app/                      Flutter presentation layer (phone, web, desktop)
contracts/                Wire-format fixtures replayed by server tests
scripts/                  One-command setup scripts (PowerShell and sh)
docs/                     Architecture, ADRs, features, self-hosting, privacy
```

## Engineering highlights

- **Strict domain isolation** — `packages/wardrobe_core` has zero Flutter, HTTP, or SQL dependencies and runs under plain `dart test`.
- **Append-only event log as source of truth** — wears, washes, condition reports, and undo retractions (`LifecycleChanged.retracts`) drive counters, cost per wear, the calendar, co-wear graphs, and occasion learning ([ADR 0005](docs/adr/0005-events-as-source-of-truth.md)).
- **Deterministic safety vetting** — AI-proposed stain treatments and outfit suggestions are vetted against real wardrobe facts and care rules before reaching the user (e.g. blocking chlorine bleach on wool regardless of source).
- **Cost-ordered perception pipeline** — image-hash knowledge cache and bundled `u2netp` cutouts (with browser ONNX Runtime Web execution) sit ahead of Gemini calls ([ADR 0007](docs/adr/0007-cost-ordered-vision-pipeline.md), [ADR 0010](docs/adr/0010-small-learned-cutout-model.md)).
- **Wire compatibility across releases** — `contracts/compat/` records what recent app versions send and expect; `server/tests/test_compat.py` replays them so server changes stay additive across the supported window ([`contracts/compat/README.md`](contracts/compat/README.md)).
- **Versioned web deploys & isolated demo** — `app/tool/web_site.dart` keeps the last five web releases under `/v/<version>/` for instant rollback and publishes an origin-isolated interactive demo at `/demo/` on every deploy and rollback.
- **Cross-language sync integration test** — `app/test/sync_e2e_test.dart` starts the real FastAPI server and drives two independent Dart clients through merge, tombstone deletion, and cursor edge cases.

## Desktop app and sync

- **Desktop app** — The same Flutter app and pure-Dart domain core support Windows desktop alongside mobile and web, sharing local SQLite storage and backup/restore workflows. Details, build setup, and platform notes live in [docs/DESKTOP.md](docs/DESKTOP.md).
- **Phone and desktop sync** — Sync is optional and off until configured. The FastAPI server acts as a stateless-logic relay holding opaque JSON records keyed by id (`SYNC_DB_PATH`), while reconciliation runs on-device using provenance rules, event-log union, and tombstones so deletions win cleanly. Configuration, security notes, and workflow details live in [docs/SYNC.md](docs/SYNC.md).

## Testing

CI (`.github/workflows/ci.yml`) runs formatting, strict static analysis (`--fatal-infos --fatal-warnings`, `ruff`, `mypy --strict`), tests across all three packages, cross-language sync E2E, and a Docker build + `/v1/health` check:

```sh
cd packages/wardrobe_core && dart format . && dart analyze --fatal-infos --fatal-warnings && dart test
cd app                    && dart format . && flutter analyze --fatal-infos --fatal-warnings && flutter test --exclude-tags e2e
cd app                    && flutter test test/sync_e2e_test.dart      # requires uv
cd server                 && uv run ruff format --check app tests && uv run ruff check app tests && uv run mypy app && uv run pytest
```

The web rollback/pin redirect and demo isolation assembly are also covered by `app/test/tool/web_site_test.dart` and `app/tool/web_site_browser_test.mjs`.

## Status and honest limitations

Current release: **`0.49.0 — Worn In`** (changelog in `app/lib/features/settings/patch_notes.dart`). This is a working repository, not a store-published product. A few key limitations up front:

- **No physical-device camera run yet** — capture and refusal paths are tested, but real camera hardware has not been exercised in CI.
- **Free-tier AI terms** — running with `VISION_PROVIDER=fake` sends nothing off-machine; Gemini's free tier allows Google to use submitted content to improve its products.
- **Machine profiles are unverified** — seeded brand archetypes and AI-identified models should be checked against your dial on first use.
- **Manual sync & capability token** — sync runs on demand via a bearer capability token (no account signup/recovery/revocation) and requires TLS outside private networks.
- **Small cutout model limits** — `u2netp` struggles with thin straps, lace, and white-on-white; a hand mask editor backs it up.

See the full, candid list in [docs/DATA_AND_PRIVACY.md](docs/DATA_AND_PRIVACY.md#what-it-does-not-do-yet).

## Documentation

| Doc | Contents |
|---|---|
| [docs/FEATURES.md](docs/FEATURES.md) | Full feature guide and complete screenshot gallery |
| [docs/SELF_HOSTING.md](docs/SELF_HOSTING.md) | Setup scripts, Docker Compose, Render deploy, backups, rollbacks, sync setup |
| [docs/DATA_AND_PRIVACY.md](docs/DATA_AND_PRIVACY.md) | Local storage, what leaves the device, Gemini/Tavily terms, full limitations |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | System design and boundaries |
| [docs/DESKTOP.md](docs/DESKTOP.md) | Desktop app notes and setup |
| [docs/SYNC.md](docs/SYNC.md) | Phone and desktop sync design and setup |
| [docs/adr/](docs/adr/) | Architecture decision records (ADRs) |
| [contracts/compat/README.md](contracts/compat/README.md) | Wire-format compatibility fixtures |

## Licence

Not yet chosen. The bundled Nunito font is [SIL OFL 1.1](https://scripts.sil.org/OFL); see [`app/assets/fonts/README.md`](app/assets/fonts/README.md). The bundled cutout model `u2netp` (U²-Net) is [Apache-2.0](http://www.apache.org/licenses/LICENSE-2.0); its source and checksum are in [`server/app/services/images/models/NOTICE.md`](server/app/services/images/models/NOTICE.md).
