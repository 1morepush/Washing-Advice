# Security

## Reporting a problem

Use **Report a vulnerability** on this repository's Security tab. If that button
is not there, open an issue that only asks for a private way to get in touch,
and leave the details out of it.

Please do not test against the hosted server or the published site beyond what
your own browser does in normal use: one person runs them, on free plans. The
server and the app both run on a laptop with no account and no keys.

## What is being protected

* **A wardrobe.** Records and photographs stay on the device unless sync is
  turned on. Sync stores them on whichever server it is pointed at. They are
  *not* encrypted there: whoever runs the server, or gets its database, can read
  them.
* **A sync token.** It is the only key to a synced wardrobe. Anyone who has it
  has that wardrobe. The server stores its SHA-256 and never the token.
* **The owner's free AI and search allowances.** The scanning endpoints need no
  account, so anyone who finds the server can use them. Limits per caller and
  per day bound what that costs.

## Running your own server

**Telling callers apart.** Limits are counted per address, and where the address
comes from depends on what is in front of the server.

| How it is reached | `RATE_LIMIT_TRUST_FORWARDED_FOR` | Counted by |
|---|---|---|
| Directly, or on your own network | leave unset | the connection's address |
| Tailscale Serve on the same machine | leave unset | each device's own tailnet address |
| Render (`render.yaml` sets it) | `true` | `CF-Connecting-IP`, from Render's edge |
| Another proxy on another machine, or in Docker | leave unset | the proxy's address, so everybody shares one allowance |

Only set it where every request comes through Cloudflare. Anywhere else a caller
can write that header and be somebody new each time.

**Tailscale Serve.** Bind the server to this machine only and let Serve be the
way in:

```
uvicorn app.main:app --host 127.0.0.1 --port 8000
tailscale serve --bg 8000
```

With `--host 0.0.0.0` the server also answers your whole home network over plain
http. Leave uvicorn's `--forwarded-allow-ips` at its default. It believes the
address Serve passes on because Serve connects from this machine, and Serve
replaces anything the caller wrote there.

Use `serve`, not `funnel`, which puts the server on the public internet.

More detail, and what was checked: [docs/SECURITY_REVIEW.md](docs/SECURITY_REVIEW.md).
