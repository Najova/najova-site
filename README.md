# Najova Site for the BitQate Marketplace

A one-click app that serves a webNaja site with `naja serve`, with a signed-in panel at `/panel`. Plan and owner picks:
AIsocialContent `docs/business/bitqate-najova-app.md`.

## What runs in the container
- `app/start.sh` (under tini): on the first start installs the newest Najova Release Candidate with
  `najova.com/install.sh` into `/home/container/najova` (the image carries no Najova build); then runs, and restarts
  when they stop:
  - **Caddy** on port 8080 (the only port the world reaches): `/panel` needs the panel password (bcrypt hash made from
    `NAJOVA_PANEL_PASSWORD` at every start; the password is never written down), everything else goes to the site.
  - **the panel** (`app/panel`, webNaja on the RC build): status, logs, buttons. Buttons only leave a file in
    `.panel/inbox`; it refuses requests from other sites (Origin/Referer check).
  - **the site**: `naja serve` in `/home/container/site` (from `NAJOVA_PROJECT_GIT`, the panel's Git address, the File
    Manager, or the starter site in `app/starter`).
- Console commands (BitQate's Console command line): status, start, stop, restart, pull, update, help.
- Everything kept lives in `/home/container` (BitQate keeps only the dataPath): `najova/`, `site/` (and
  `site.previous/`), `logs/`, `.panel/`.

Why Caddy does the sign-in: Najova 1.0.0-rc.1 has no sessions, password hashing, secure random or rate limits yet
(Workbench-only). When they reach RC, the panel can sign people in itself and take uploads.

## Try it here
```
docker build -t najova-site:dev .
docker run -d --name ns1 -p 127.0.0.1:18080:8080 -e NAJOVA_PANEL_PASSWORD=<12+ characters> -v ns1data:/home/container najova-site:dev
```
Then http://127.0.0.1:18080/ (starter page) and /panel (user `panel`). Checked on 22 Dec 2026: first start installs
rc.1; sign-in refuses no or a wrong password; buttons refuse other sites (403); stop, start, restart, Git fetch and
pull, `file://` refused, crash restart with back-off, Console commands, Update Najova, any user id (uid 1234 on an
empty tmpfs); idle about 17 MB of memory, 18 MB of disk for Najova.

## Publishing (only with the owner's go)
`bitqate/manifest.json` and `bitqate/listing.md`. The image goes to `ghcr.io/najova/najova-site:<version>` (public:
a public release); one test deploy on our BitQate account, then delete it; the owner submits the listing.

## Licence
This app (the image, supervisor, panel and starter site) is under the Apache License 2.0: see `LICENSE`. Najova itself is not in
the image: it is downloaded from najova.com on the first start and is under the Najova EULA (https://najova.com/eula/).
