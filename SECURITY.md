# Security

## Scope and threat model

Washing Advice keeps wardrobe records and photos on the user's device by
default. Optional sync sends them to the configured server, where a bearer
token identifies one encrypted-at-rest account boundary. The public API also
offers AI assisted reading; uploaded images and page text are untrusted input.
The main risks are unauthorized access to synced wardrobe data, resource abuse
against a public service, and malicious content influencing an AI response.

The project protects API credentials from normal responses and logs, bounds
individual images and total request bodies, validates user supplied shop links,
and treats model output as untrusted. Sync tokens are capabilities: anyone who
gets one can access that account. A lost token cannot currently be revoked.
The public demo and unauthenticated AI routes remain susceptible to quota
exhaustion and denial of service; in-process limits are best effort and reset
on restart.

## Proxy and self-hosted deployments

Rate limits use the socket peer by default. The Render Blueprint opts into
Cloudflare's `CF-Connecting-IP` because the public Render edge validates and
sets that header on public traffic. Do not enable that setting for direct
self-hosting or Render private-network traffic, which can bypass Cloudflare.
Never use the first `X-Forwarded-For` value for identity; a caller can supply
the first entry in that chain.

For Tailscale Serve, bind the backend to `127.0.0.1` and let Serve proxy to
that local listener. The backend sees Serve as the peer, so all clients share
one rate-limit bucket. This is intentionally conservative; using identity
headers would require a separate authenticated identity integration.

## Reporting

Please report suspected vulnerabilities privately to the repository owner
through GitHub's **Report a vulnerability** option. Include the affected
component, impact, and steps to reproduce without accessing another person's
data. Please do not publish an exploit before a fix is available.
