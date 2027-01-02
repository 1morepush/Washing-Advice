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

## Reporting

Please report suspected vulnerabilities privately to the repository owner
through GitHub's **Report a vulnerability** option. Include the affected
component, impact, and steps to reproduce without accessing another person's
data. Please do not publish an exploit before a fix is available.
