# Najova Site: BitQate Marketplace listing (draft for the owner; the owner submits it)

| Field | Value |
|---|---|
| Name | Najova Site |
| Listing ID | `najova-site` (can never change) |
| Summary (160 max) | Serve a website made with Najova: readable pages, from a Git repository or the File Manager, with a panel to restart it and read its logs. |
| Category | Developer tools |
| Icon URL | https://najova.com/assets/icon-256.png |
| Website | https://najova.com |
| Manifest | `manifest.json` in this folder |
| Size | 256 MB, 0.5 vCPU, 1 GB disk: about US$1.06 a month (BitQate's prices on 22 Dec 2026) |

## Description (5,000 max)

The first start takes about a minute while it installs Najova. Then open this server's link: you see a starter page until your site is in place.

To put your site on it, open /panel on the same link and sign in with the user name panel and the panel password you chose. Give it the address of a public Git repository with your site at its top, or upload a .zip of your site with the File Manager into the site folder and extract it there. Press Restart and your site replaces the starter page. Pull fetches the newest version from Git whenever you push to it.

The panel shows whether the site is running, its log, and buttons to start, stop and restart it. Update Najova installs the newest Najova and restarts the site. The same commands work from the Console: status, start, stop, restart, pull, update and help.

A Najova site is a folder of .wnaj pages, each one a page of your site written in a few readable lines. Learn it at https://docs.najova.com.

This server runs Najova 1.0 Release Candidate builds until Najova 1.0 is out. Everything you add is kept in /home/container: your site, its data and the logs.

This app is open source under the Apache License 2.0. On its first start it downloads Najova from najova.com, which is under the Najova EULA: https://najova.com/eula/
