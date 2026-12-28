# InFocus Drive

A self-hosted web file browser for a Ugreen NAS. It replaces the stock UGOS file manager with a fast, Google-sign-in file browser for a student media program. Students and staff sign in with their school Google account and land directly in the shared drive as their own NAS user, with the same file permissions they'd have over SMB.

It was built for InFocus, a student news program. It runs in production on the program's NAS, serving footage, packages and shows to students on and off campus.

**Stack:** FastAPI (Python 3.12) · vanilla ES modules (no framework, no bundler) · nginx · Docker Compose · Cloudflare Tunnel

## Features

- **Google sign-in → NAS user.** Allowed Workspace domains map `local-part@domain` to the NAS username (with optional explicit overrides). Every file operation runs as that Linux user (`setuid`), so NAS ACLs stay the source of truth.
- **File manager:** list/grid views, a nested resizable sidebar tree, drag-and-drop move, rename, mkdir, delete to `#recycle`, zip-streamed folder downloads, and search.
- **Big uploads:** resumable chunked uploads through Cloudflare Tunnel. Uploading a folder that already exists offers Replace or Merge, and Merge skips unchanged files by content fingerprint.
- **Previews:** images, video/audio (range requests), PDF, text, and Markdown (sanitized preview / raw). Video thumbnails come from ffmpeg.
- **Expiring share links:** signed public links for a file or a whole folder (browse, preview, download one file or the folder as ZIP).
- **Personal folders:** UGOS encrypted home folders, unlocked in the browser.
- **LAN fast path:** on campus, the UI hands the session off to the NAS's LAN address to skip the tunnel hop.
- **UGOS single sign-on:** Google sign-in carried into the UGOS admin portal through a narrowly scoped PAM bridge (one-use, 30-second, browser-bound credentials; see [docs/UGOS-GOOGLE-LOGIN.md](docs/UGOS-GOOGLE-LOGIN.md)).
- **Roster sync (optional):** provisions and removes NAS accounts from an external roster through a localhost-only helper, with protected-account lists.
- Alternative sign-in: email codes (Resend) and NAS username + password with UGOS 2FA.
- **InFocus for Mac (optional):** a Swift menu-bar app that mounts the Drive in Finder over a local WebDAV helper, with an optional hourly Mac backup to the Drive for chosen accounts ([docs/MAC-APP.md](docs/MAC-APP.md)).
- **InFocus Portal for iPhone and iPad (optional):** a native SwiftUI app for the program's Portal, with native screens for the signed-in pages, a signed-in web view for the rest, the same browser sign-in hand-off, and iOS notifications. It is [on the App Store](https://apps.apple.com/us/app/infocus-portal/id6818610871) ([ios/README.md](ios/README.md)).
- **`infocus` CLI (optional):** a Go command-line tool for macOS and Windows that uses the Drive with the permissions of your Drive account, for people and for AI coding agents ([docs/CLI.md](docs/CLI.md)).
- **Portal service API (optional):** a token-authenticated API the Portal uses to store package media on the NAS, read the Shows folder for the automatic show editor, and relay its posts to the news site.
- **Meetings Scribe (optional):** a separate container that joins the Portal's producer meetings as a silent listener, transcribes with faster-whisper, summarizes with Cloudflare Workers AI or a local Ollama model, and writes the notes to the Drive ([docs/MEETINGS-SCRIBE.md](docs/MEETINGS-SCRIBE.md)).

## Architecture

```
browser ──► Cloudflare Tunnel ──► nginx gateway :8790 ──► FastAPI app :8787 ──► /volume*/ (as the signed-in NAS user)
                                        │                         │
                                        └── /admin/ → UGOS        ├── infocus-userd (127.0.0.1:8791, useradd on the host)
                                                                  └── infocus-scribe (127.0.0.1:8792, meeting notes)
```

The full design is in [docs/SYSTEM.md](docs/SYSTEM.md).

## Self-hosting

You need a Ugreen NAS (UGOS Pro) with Docker, a Google OAuth client, and ideally a Cloudflare Tunnel.

1. **Google OAuth.** Create an OAuth 2.0 Web client in Google Cloud Console with redirect URI `https://<your-host>/auth/callback`.
2. **Config.** On the NAS, in the compose directory:
   ```bash
   cp .env.example .env                           # then fill it in
   cp nginx.conf.example nginx.conf               # set your NAS LAN IP
   cp config/user_map.example.json config/user_map.json   # optional overrides
   openssl rand -hex 32                           # use as SESSION_SECRET
   ```
   `docker-compose.yml` refuses to start if required values (public URL, allowed domains, protected accounts, …) are missing, so nothing silently falls back to a default.
3. **Run.** `sudo docker compose up -d --build`
4. **Optional:** UGOS SSO bridge (`scripts/install_ugos_sso.py`, run as root on the NAS), SMB remote access over Cloudflare WARP ([docs/REMOTE-SMB-WARP.md](docs/REMOTE-SMB-WARP.md)), Finder/Explorer setup ([docs/FINDER-NETWORK-DRIVE.md](docs/FINDER-NETWORK-DRIVE.md)).

Deployment details are in [docs/DEPLOY.md](docs/DEPLOY.md). The UI is branded for InFocus (`app/static/index.html`, `app/static/app.css`), so re-brand it for your own deployment.

## Development

```bash
python3 -m venv .venv && .venv/bin/pip install -r app/requirements.txt pytest
.venv/bin/python -m pytest -q          # backend tests
node --test tests/*.cjs                # frontend module tests
(cd cli && go test ./...)              # CLI tests
```

The Markdown preview test (`tests/test_markdown_preview.cjs`) also needs `jsdom` resolvable from the repo, for example with `npm install --no-save jsdom`.

Contributor and coding-agent conventions are in [AGENTS.md](AGENTS.md) and [CLAUDE.md](CLAUDE.md).

## Security

The app runs as root inside its container so it can `setuid` to each NAS user, and the `infocus-userd` helper is privileged. Treat the deployment as security-sensitive:

- Use a long random `SESSION_SECRET`; the app refuses weak ones.
- Keep ports 8787, 8791 and 8792 off the internet; expose only the gateway through the tunnel.
- The LAN fast path uses plain HTTP on the local network. Disable it (`LAN_ORIGIN=`) if you don't trust that network.
- Public share links last until they expire (up to 30 days) and can't be revoked early yet.

Please report vulnerabilities privately through GitHub Security Advisories on this repo rather than in public issues.

## Privacy & analytics

The Drive UI and public share pages load a small script from `analytics.n3el.dev`, a first-party analytics service run by the developer. It counts anonymous page views:

- **Recorded:** the site hostname, the first path segment only, trimmed in the browser before sending (a share link is sent as `/s/…`, so share tokens never leave the page; folder paths live in the `#` fragment or, for a copied `/open?…` link, the query string, and are never sent), the referring site's hostname, country, coarse device/browser/OS, and a visitor hash whose salt is deleted daily, so visits can't be linked across days.
- **Not recorded:** no cookies or local storage, no IP addresses, no names, emails or usernames, no file or folder names, no file contents.
- **Opting out:** there is no per-user switch; the counts are cookieless and anonymous. Blocking `analytics.n3el.dev` has no effect on the app.

Self-hosting? Remove the `analytics.n3el.dev` script tag from `app/static/index.html` and `app/static/share.html`.

## License

[MIT](LICENSE)
