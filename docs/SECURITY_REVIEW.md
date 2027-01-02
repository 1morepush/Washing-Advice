# Security review

Review performed against this checkout and the fetched `origin/web-builds`
branch. Values that could be credentials or personal data are intentionally
not reproduced here.

| Severity | Location | Status |
|---|---|---|
| High | `server/app/main.py` request parsing | Fixed: capped all HTTP bodies at 52 MiB before endpoint parsers and added regression coverage. |
| Medium | `server/app/services/images/cutout.py` image decoding | Fixed: reject sources over 40 million pixels before image expansion. |
| Medium | `server/app/main.py` API surface | Fixed: disabled interactive API docs and added response security headers. |
| Medium | `server/app/core/request_limit.py` | Existing limiter has bounded client memory and request history. Forwarded-for trust is enabled by default; deployment proxy behavior still needs confirmation against the live Render configuration. |
| Low | `server/app/schemas/shopping.py`, `server/app/services/selling/tavily.py` | Shop URLs reject literal/private and credential-bearing addresses; fetching is delegated to Tavily, so the app server does not make a user-directed request. |
| Low | `server/app/services/shopping/gemini_reader.py` | Page text is explicitly marked untrusted; output is schema constrained and the returned price is checked against page text. |
| Pending | `app/web/index.html` CSP | Not added: a policy broad enough for the user-configured backend and existing Flutter runtime has not yet been verified in a built browser session. |
| Pending | Repository history and supply chain | Secret scan, dependency audit, and action pinning are not complete in this change. |

This table records verified observations, not a claim that the application has
been penetration tested. See `SECURITY.md` for the threat model and reporting
route.
