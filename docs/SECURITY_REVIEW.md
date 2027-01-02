# Security review

Review performed against this checkout and the fetched `origin/web-builds`
branch. Values that could be credentials or personal data are intentionally
not reproduced here.

| Severity | Location | Status |
|---|---|---|
| High | `server/app/main.py` request parsing | Fixed: capped all HTTP bodies at 52 MiB before endpoint parsers and added regression coverage. |
| Medium | `server/app/services/images/cutout.py` image decoding | Fixed: reject sources over 40 million pixels before image expansion. |
| Medium | `server/app/main.py` API surface | Fixed: disabled interactive API docs and added response security headers. |
| Medium | `server/app/core/request_limit.py`, `render.yaml` | Fixed: socket peer is the default identity. The Render public deployment explicitly trusts only `CF-Connecting-IP`; caller-controlled `X-Forwarded-For` is ignored. Render private-network traffic must not use that setting because it can bypass Cloudflare. |
| Low, upstream pending | `server/pyproject.toml`, `server/uv.lock` (Pillow 13.0.0) | The audit found CVE-2026-137940. Pillow has no published fixed release yet. The vulnerable ImageMath divide/modulo API is not used by this server; image decoding alone does not meet the advisory's trigger. Recheck on the next Pillow release. |
| Low | `server/app/schemas/shopping.py`, `server/app/services/selling/tavily.py` | Shop URLs reject literal/private and credential-bearing addresses; fetching is delegated to Tavily, so the app server does not make a user-directed request. |
| Low | `server/app/services/shopping/gemini_reader.py` | Page text is explicitly marked untrusted; output is schema constrained and the returned price is checked against page text. |
| Medium | `app/web/index.html` CSP | A meta policy is present and permits same-origin scripts, the pinned Flutter bootstrap hashes, WebAssembly, blob workers, and configurable API origins. Browser verification remains pending because the local Flutter web compiler stalled before producing a build. |
| Medium | `packages/wardrobe_core/lib/src/backup/backup_archive.dart` | Fixed: reject archives above 256 MiB, more than 10,000 entries, or declared expanded contents above 512 MiB in the ZIP callback before entry contents are decoded. Existing validation still checks checksums and record shapes. |
| Informational | `server/app/services/sync/accounts.py`, `server/app/api/v1/sync.py` | Sync uses high-entropy bearer capabilities, stores only SHA-256 account keys, and scopes every store operation by that key. There is no password or token revocation. Hash-key lookup is not a constant-time token equality check; account existence is not separately exposed by the API. |
| Low | `.github/workflows/ci.yml`, workflow files | Python auditing is configured against production lock exports; OSV scans repo manifests. All external `uses:` references are pinned to full commit SHAs except none found in the edited workflows. The local Python audit was run; see the Pillow advisory row above. |

Tailscale Serve sends all requests through one local proxy peer. The default
socket-based limiter therefore puts all tailnet users in one bucket, which is
safe from spoofed IP headers but can cause shared throttling. Keep the backend
bound to localhost when using Serve. Do not enable trusted forwarded-header
mode for a direct self-hosted service. This table records verified observations,
not a claim that the application has been penetration tested. See `SECURITY.md`
for the threat model and reporting route.
