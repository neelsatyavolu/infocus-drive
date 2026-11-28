# AGENTS.md — InFocus Drive

**Read this first** when starting work on this repo. For deep system detail see [`docs/SYSTEM.md`](docs/SYSTEM.md). For deploy steps see [`docs/DEPLOY.md`](docs/DEPLOY.md).

> **⚠️ This is a public, open-source repo (MIT).** Everything you commit or push is world-readable and permanent. It serves a school, and its users are minors. Never commit secrets, `.env`, secret-manager ids, internal IPs or hostnames, or real student/staff names, usernames or emails (use fictional values like `student1` or `admin@example.org`, including in tests and commit messages). Review `git diff --cached` and run `gitleaks git .` before every commit. Keep private operator notes in gitignored `ops-private/` and never push them. Don't weaken the security hardening. Full rules: [`CLAUDE.md`](CLAUDE.md) → "Public repository".

## What this is

Custom web file browser for the **InFocus** share on a Ugreen NAS:

| | |
|--|--|
| **Public URL** | e.g. `https://drive.example.com` (original deployment: drive.infocuspaly.com) |
| **UGOS admin** | e.g. `https://ugos.example.com/` (`UGOS_ADMIN_PATH`; linked from sidebar) |
| **Local repo** | your clone of this repo |
| **NAS deploy path** | `/volume1/docker/infocus-drive` |
| **Data share** | `/volume2/InFocus Drive` → container `/data/InFocus Drive` |
| **NAS IP** | your NAS LAN IP, e.g. `192.168.1.50` (often unreachable off-site) |

Stack: **FastAPI + Docker (host network) + nginx gateway + Cloudflare Tunnel**. Frontend is vanilla ES modules (no bundler).

## Non-negotiables

1. **Never overwrite NAS `.env`** — OAuth secrets live only on the NAS. Deploy tar excludes `.env`.
2. **UI is baked into the image** (`COPY app/ /app/`). Static changes require `docker compose up -d --build`.
3. **Cache-bust static assets** on every UI deploy: bump `?v=…` on `index.html` script/link tags **and** matching `import` query strings in `app.js` (Cloudflare caches `/assets/*` for hours).
4. **SSH via Cloudflare Access**, not Tailscale, for host ports:
   - Host: `$NAS_SSH_USER@$NAS_SSH_HOST` (e.g. `admin@ssh.example.com`)
   - `PubkeyAuthentication=no` (agent keys fail first otherwise)
   - `ProxyCommand=cloudflared access ssh --hostname %h`
   - Read the NAS password from your secret manager into `SSHPASS`
5. **No macOS rsync** — use `tar` with `COPYFILE_DISABLE=1`.
6. **File ops run as the NAS user** (`seteuid` / ACLs). Container runs as root with `SETUID`/`SETGID`.

## Secrets

- Read the NAS password from your secret manager into `SSHPASS` only for the deploy session. `scripts/deploy-rebuild.sh` reads `NAS_SSH_HOST`, `NAS_SSH_USER`, `NAS_DEPLOY_PATH` and `SSHPASS` from the environment.
- Never print `SSHPASS` or store secret values in files, logs, chat, or memory.
- Private operator notes (if present locally): `ops-private/` — gitignored, never commit.

## Auth model

- Google OAuth; domains **`pausd.org`** and **`pausd.us`**
- NAS username = email local-part (`student1@pausd.org` → `student1`)
- Overrides: `config/user_map.json` (untracked; copy `config/user_map.example.json`) → mounted at `/config/user_map.json`
- Denied users get a friendly “ask an adviser” login state

## Finder / network drive (SMB)

- Native **UGOS Samba**, not the web app. Auth = **NAS username + password**.
- On LAN: `smb://<NAS LAN IP>` (share picker). WARP not required.
- **Remote:** Cloudflare WARP team `your-team`, tunnel private network = NAS LAN IP `/32`, enrollment allowlist (exact emails only). Guide: [`docs/REMOTE-SMB-WARP.md`](docs/REMOTE-SMB-WARP.md).
- UI: sidebar **Connect in Finder**. LAN: [`docs/FINDER-NETWORK-DRIVE.md`](docs/FINDER-NETWORK-DRIVE.md).
- Env on NAS: `WARP_TEAM_NAME`, `WARP_ENROLL_URL`, `SMB_HOST` (see `.env.example`).
- **The web hostname (e.g. `drive.example.com`) is not a valid Connect to Server host** (HTTPS browser only).
- WARP client install (macOS): https://developers.cloudflare.com/warp-client/get-started/macos/

## UX rules (user-requested)

| Interaction | Behavior |
|-------------|----------|
| Click **folder** | Open / navigate (not select) |
| Click **checkbox** | Select |
| Click **previewable file** | Open lightbox (image/video/audio/pdf/text) |
| Click other files | Select |
| Drag items onto folders / crumbs / sidebar | Move via `/api/move` |
| OS file drop | Upload into current folder |
| Theme toggle | Main chrome **and** sidebar (CSS `--sb-*` tokens) |
| Open folder | Don’t flash skeleton if load &lt; ~200ms (keep stale list) |

## Key paths

```
app/main.py          FastAPI routes, OAuth, speedtest, streaming upload
app/fsops.py         Path-safe FS under drive root; as_user(uid,gid)
app/users.py         Email → NAS user
app/config.py        Settings from env
app/file_links.py    Signed public file-share tokens
app/meetings_service.py  Portal → Scribe service routes + meeting transcripts (docs/MEETINGS-SCRIBE.md)
scribe/              infocus-scribe container: headless Chromium meeting listener → faster-whisper → Ollama notes
app/cli_tokens.py    Terminal (`infocus` CLI) sign-ins: PKCE codes + hashed bearer tokens
app/team_projects.py InFocus Cut team projects API (`/api/team/*`); team_store.py = locks/revisions (SQLite), team_files.py = `.fcteam` files as the user; team_media.py = footage routes + `media_changed`; team_dashboard.py = editing dashboard (`/editing`, `EDITING_HOST`)
app/team_cleanup.py  Daily 03:00 cleanup: notice at 23 days unopened, move to `#recycle` at 30 (`TEAM_CLEANUP_ENABLED`)
app/recycle_purge.py Daily 04:00: permanently delete `#recycle` entries older than the admin-set period (default 30 days, or never; `/config/recycle_settings.json`, `RECYCLE_PURGE_ENABLED`)
app/static/cli-authorize.*  CLI consent page (`/cli/authorize`)
app/static/cli/install.sh   CLI installer served at `/cli/install.sh`
cli/                 Go source for the `infocus` CLI (docs/CLI.md)
cli/internal/davfs/  WebDAV file system over the Drive API (`infocus webdav`)
mac/                 InFocus for Mac (Swift): menu-bar app, Finder volume via NetFS + bundled CLI, Mac backup (docs/MAC-APP.md)
ios/                 InFocus Portal for iPhone/iPad (SwiftUI + WKWebView): native sign-in hand-off + push; XcodeGen project (ios/README.md)
app/static/app.js    UI state, tree, DnD, preview, speed test
app/static/api.js    Fetch/XHR client
app/static/format.js Sizes, kinds, previewKind()
app/static/share.js  Public `/s/{token}` page (no Drive chrome)
app/static/app.css   Design tokens + components
app/static/index.html Shell + SVG sprite
app/static/share.html Public share page shell
nginx.conf.example   Gateway template (:8790, stream large bodies); copy to untracked nginx.conf, set NAS IP
docker-compose.yml   infocus-drive :8787 + gateway host network (requires .env keys, see docs/DEPLOY.md)
```

## API surface (authenticated unless noted)

| Method | Path | Notes |
|--------|------|--------|
| GET | `/api/health` | Unauthenticated |
| GET | `/api/me` | Session user |
| GET | `/api/usage` | Disk meter |
| GET | `/api/files?path=` | List dir |
| GET | `/api/search?q=&path=&limit=` | Recursive smart search (name/path/kind) |
| POST | `/api/mkdir` `/rename` `/move` `/delete` | Form fields |
| POST | `/api/upload` | Multipart; **streamed** to disk (small files). Optional `expect_mtime_ns` (`-1` = must not exist) → 409 on conflict |
| POST | `/api/upload/init` | Start chunked multi-stream upload session |
| PUT | `/api/upload/chunk?upload_id=&index=` | Raw body ≤32 MiB piece |
| GET | `/api/upload/status` | Resume: which chunks received |
| POST | `/api/upload/complete` `/api/upload/abort` | Assemble or discard session |
| POST | `/api/file-link` | Mint public file or folder URL (`path`, `days` 1–30, default 7). Not `POST /api/share` (NAS switcher). |
| GET | `/s/{token}` | Public share page (no login); Open Graph tags for link previews |
| GET | `/api/s/{token}/thumb` | Public JPEG preview (og:image) for a file link |
| GET | `/open?share=&path=\|file=` | Copy-link target: Drive app with Open Graph tags built from the URL only |
| GET | `/api/s/{token}?path=` | Public file metadata, or folder listing (`path` = item inside a folder link; never leaves the folder) |
| GET | `/api/s/{token}/file?path=&inline=` | Public download / preview stream |
| GET | `/api/s/{token}/zip?path=` | Folder link: STORE zip of the folder or a subfolder |
| GET | `/api/download?path=&inline=` | `inline=1` for preview |
| GET | `/api/download/zip?path=&path=` | STORE zip stream (files + folders; folders expanded) |
| GET | `/api/speedtest/download?size=` | Synthetic zeros, max 512MiB |
| POST | `/api/speedtest/upload` | Piece max 32MiB; client multi-streams |
| GET/POST | `/auth/login` `/auth/callback` `/auth/logout` | OAuth |
| GET | `/cli/authorize` | CLI consent page (web session; not frameable) |
| POST | `/api/cli/authorize` | Form POST, web session + same-origin → 303 to the CLI's `127.0.0.1` listener with a one-time code |
| POST | `/api/cli/token` | Unauthenticated: code + PKCE verifier → `ifd_…` bearer token (rate-limited) |
| GET/DELETE | `/api/cli/sessions` `/api/cli/sessions/{id}` | List / revoke own terminal sign-ins |
| POST | `/api/cli/logout` | Revoke the presenting bearer token |
| GET | `/cli/install.sh` | Unauthenticated CLI installer (macOS) |
| GET | `/cli/install.ps1` | Unauthenticated CLI installer (Windows PowerShell: `irm … \| iex`) |
| GET | `/mac/install.sh` | Unauthenticated installer for InFocus for Mac (docs/MAC-APP.md) |
| GET/POST | `/api/team/projects` `/api/team/projects/{id}` | InFocus Cut team projects under `Team Projects/`; sequence locks (`…/sequences/{seq}/lock`, per user + Mac via `X-Drive-Device`, heartbeat, force = admin), `PUT …/sequences/{seq}`, `DELETE …/sequences/{seq}` (`{token, base_rev}`; moves the file into `sequences/.deleted/`, releases the lock, SSE `sequence_deleted {seq, rev, by}`; 409 `item_in_use` if another sequence nests it), `POST …/shared` (`{base_rev, upserts, deletes, bins?, fields?}`; `fields` sets whole project-level keys, last writer wins, only `settings`, `custom_colors`, `custom_color_names`, `luts`, `transcripts`, `search_bins`, `source_graphics`, `narrations`, `notes`, else 400; project.json over 64 MiB is 413; SSE `shared_updated {rev, fields?: [keys]}`), SSE `…/events`, `…/keep`, `…/open`. `GET …/sequences/{seq}` → `{seq, rev, json}` (404 if missing or deleted) and `GET …/shared` → `{rev, shared}` are for change-feed refetches: same access and file-hash checks as the full GET (403/409 `files_changed`) but **no open recorded** (only full `GET …/{id}` and `POST …/open` reset the cleanup clock); both send `ETag: "<rev>-<file sha256[:16]>"` and answer `If-None-Match` with an empty 304 after the checks. List and GET carry `cleanup: {notice_sent_at, move_after, keep}` or null. Every 409 is `{error: <code>, message, …}` (`lock_held`, `lock_lost`, `stale`, `item_in_use`, `files_changed`, `name_taken`, …). Create, PUT and `POST …/shared` need `app_version` + `schema_version` (426 if older than the project, 400 `schema_unsupported` above `MAX_SCHEMA_VERSION`); id slots are per user + Mac (`X-Drive-Device` on create, GET and lock; no header = device "", which keeps slots made before this), 409 `no_slots` when all 1023 are taken; locks need a saved sequence or a new id in the caller's slot (else 404); limits: 64 KiB bodies except create/PUT/shared (64 MiB), 10,000 upserts/deletes per shared post, 4 SSE streams per user and 60 in all (429 `too_many_streams`). Details: [`docs/SYSTEM.md`](docs/SYSTEM.md) → Team projects |
| GET/POST | `/api/team/projects/{id}/media?path=` `…/media/upload/init` `…/media/upload/complete` | Originals in `Team Projects/<name> Media/` under the drive root, never the active share: download with Range/If-Range/ETag; without `path`, a list `{files: [{path, size, mtime}], count, bytes, truncated}` (website uploads included); chunked upload (chunks, status and abort via `/api/upload/*`). Any member may upload; every footage change (team upload, or a website upload/delete/move/rename inside the media folder on the drive-root share) bumps the `media` revision and sends SSE `media_changed {rev, path, by}`; list items and the media list carry `media_rev`/`rev`. The list (no `path`) is also open to Drive admins read-only; downloads stream in 1 MiB reads |
| GET | `/editing` (and `/` on `EDITING_HOST`) `/api/team/projects/{id}/overview` `/api/team/projects?all=1` | Editing dashboard page (static `editing*.js`, strict CSP) and its data: overview = name, role, creator, members `{username, name, last_seen, online, editing}`, invites, sequences `{id, name, rev, holder, expires_at}`, media usage/rev, cleanup, keep, `can_edit`, `can_keep`, `is_admin`. Members, plus Drive admins read-only (role `admin`); everyone else 404. `?all=1` from an admin lists every project (role `admin` for the ones they're not in); ignored for others |
| GET/POST/DELETE | `/api/team/people` `…/projects/{id}/invites` `…/invites/{username}` `…/join` `…/decline` `…/leave` | Team project members and invites (`meta.json` `members`/`invites`; no `members` = open older project). Non-members get 404 on every project route. Details: [`docs/SYSTEM.md`](docs/SYSTEM.md) → Team projects |
| POST | `/api/team/exports/{id}/begin` `/end` | Mark an InFocus Cut export in progress (daily cleanup skips it; lapses after 6 h) |
| GET | `/team/keep?project=` | Keep page from the cleanup notice email (calls `POST …/open`) |

All authenticated `/api/*` routes accept `Authorization: Bearer ifd_…` from the CLI (see [`docs/CLI.md`](docs/CLI.md)) except browser-only ones (`/api/cli/authorize`, `/api/lan-handoff`, `/api/share`). `/api/personal/unlock` and `/api/personal/auth` accept a bearer for the caller's own folder only (Mac app / `infocus unlock`).

## Frontend modules

Cache-busted imports (example — always bump together):

```js
import * as api from "./api.js?v=YYYYMMDD-tag";
import { … } from "./format.js?v=YYYYMMDD-tag";
```

`index.html`:

```html
<link rel="stylesheet" href="/assets/app.css?v=YYYYMMDD-tag" />
<script src="/assets/app.js?v=YYYYMMDD-tag" type="module"></script>
```

## When debugging

| Symptom | Likely cause |
|---------|----------------|
| Blank / old UI after deploy | CF cache; bump `?v=` or purge |
| SSH “Permission denied” with agent | Forgot `PubkeyAuthentication=no` |
| rsync invalid path | Use tar, not openrsync |
| Large upload dies near end | Fixed with streaming + multi-stream speedtest + nginx `proxy_request_buffering off` |
| Skeleton flicker | `SKELETON_DELAY_MS` / `showSkeleton` logic in `loadFolder` |
| Video looks letterboxed in double frame | Use `viewer--video` cinema CSS (already implemented) |

## What not to do

- Don’t commit real `.env` or OAuth secrets
- Don’t use WebFetch/`curl` for authenticated private Google/secret-manager resources from agent sandbox if blocked by local rules
- Don’t force-push or rewrite published deploy history on the NAS
- Don’t “fix” `config/user_map.json` without checking live NAS copy

## Related hostnames

| Host | Role |
|------|------|
| `drive.example.com` | This app (tunnel → nginx 8790 → 8787; check live tunnel) |
| `ugos.example.com` | UGOS control panel |
| `ssh.example.com` | SSH Access to NAS |
| `packages.example.com` | infocus-packages (Vercel); may upload to Drive via service API |

Tunnel config lives in Cloudflare; local nginx is the compose gateway in front of uvicorn.

## Packages NAS storage (related repo)

| | |
|--|--|
| Packages repo | infocus-packages (separate repo) |
| Docs | `docs/NAS-STORAGE.md` in that repo |
| Drive service | `/api/service/*` + `PACKAGES_SERVICE_*` env |
| Layout | `Package Cycles/{cycle}/{folder}/{file}.mp4` (+ optional `.poster.jpg`) |
| Compose | Must inject `PACKAGES_SERVICE_TOKEN/USER/ROOT` into container |
| CORS | Required for browser uploads from packages origin |

New package uploads with `MEDIA_STORAGE_PROVIDER=NAS` do **not** use Bunny processing.
