# Security

## Read-only by design

**Collectors only read from Microsoft 365; by default nothing is sent.** An optional notification sender, off until you configure it, can send notification mail from one mailbox you name, with its own app registration that holds only the application permission `Mail.Send`; it cannot read mail. The collector's app keeps read permissions only. Collectors call read endpoints (HTTP GET) and `Get-*` Exchange cmdlets; the HTTP layer refuses any other method before a token is requested. The one exception is a single read-only POST (Microsoft Graph `calendar: getSchedule`, which Graph offers only as a POST), pinned to one collector by a test. The one other non-GET call is the optional sender's `POST /users/{mailbox}/sendMail` on the separate `mail` connector, pinned to the sender module by a test (`-SendMail`; any other path, method or connector is refused). `Mail.Send` as an application permission can send as any mailbox unless the tenant restricts the app to the one sender mailbox; `docs\notifications.md` (Delivery) says how to restrict and check it. Nothing is installed on the host system-wide and nothing listens except the console, on loopback, when you start it. What is read, which permissions each collector needs, and the known limits are in `docs\security-assessment.md`; the claims are proved by `tests\Test-SecurityClaims.ps1`.

## How secrets are handled

- The app signs in with a certificate (client credentials). The certificate and its private key stay in the Windows certificate store; no key is in the repository or the config.
- A PFX password is never in a config file: the config names an environment variable.
- Any other secret a connector may need is sealed with the sign-in certificate (`tools\Protect-MggSecret.ps1`, `src\lib\Mgg.Seal.psm1`): AES-256-GCM with a key derived from a signature made by the certificate's private key. A sealed value opens only on the machine that holds that key, and only under the setting name it was sealed for.
- Tokens, client assertions and certificate bytes are not logged. `*.pfx`, `*.p12`, `*.pem`, `*.key`, `*.cer` and `config\mgg.json` are git-ignored.

## Reporting a problem

Please report a suspected vulnerability privately through GitHub's private vulnerability reporting (the **Report a vulnerability** button on the repository's Security tab) and do not open a public issue for it. Include the version (`pwsh -NoProfile -File src\Invoke-Mgg.ps1 -List` prints it on the first line), what you saw and how to repeat it. Do not send tenant data. You will get an answer as soon as it can be given; there is no service-level promise.

## Supported versions

Only the latest release is supported.
