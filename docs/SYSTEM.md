# InFocus Drive — system context

Architecture and behavior reference for a production deployment. Prefer this + `AGENTS.md` over chat history. Hostnames below use `example.com` placeholders.

---

## 1. Purpose

Replace / augment UGOS file browsing for the **InFocus Drive** share with a custom UI branded for InFocus (PAUSD video / production program). Teachers and students sign in with PAUSD Google accounts and get the same POSIX permissions as their matching NAS username.

---

## 2. Infrastructure map

```
Browser
  │ HTTPS
  ▼
Cloudflare (CDN + Tunnel public hostname)
  │
  ├─ drive.example.com  ──tunnel──► NAS host network
  │                                       │
  │                                       ├─ nginx :8790  (container infocus-drive-gateway)
  │                                       │     proxy_pass → 127.0.0.1:8787
  │                                       │
  │                                       └─ uvicorn FastAPI :8787  (container infocus-drive)
  │                                             │
  │                                             └─ bind mount: /volume2/InFocus Drive
  │
  ├─ ugos.example.com ──► UGOS :9999 (or via /admin on drive historically)
  └─ ssh.example.com  ──Access SSH──► NAS :22
```

### Docker (`docker-compose.yml`)

| Service | Image | Network | Role |
|---------|-------|---------|------|
| `infocus-drive` | build `Dockerfile` | **host** | FastAPI on 8787 |
| `infocus-drive-gateway` | nginx:1.27-alpine | **host** | nginx on 8790 → app |
| `infocus-scribe` | build `scribe/Dockerfile` (Playwright) | `scribe` bridge | Meeting notes; published on host `127.0.0.1:8792` only, non-root, Chromium sandbox ([MEETINGS-SCRIBE.md](./MEETINGS-SCRIBE.md)) |

**Why host network:** Tunnel and UGOS expect fixed host ports; simplifies reaching local services.

**Capabilities:** `SETUID`/`SETGID`, `user: "0:0"` so the app can `seteuid` to the NAS user for ACL-respecting IO.

**Volumes:**

- `"/volume2/InFocus Drive:/data/InFocus Drive"`
- `/etc/passwd`, `/etc/group` (ro) for uid/gid resolution
- `./config:/config` (`user_map.json` — untracked; copy from `config/user_map.example.json`)

**Env (on NAS only, never in git):** `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET`, `SESSION_SECRET`, `PUBLIC_BASE_URL`, `ALLOWED_EMAIL_DOMAINS`, etc. See `.env.example`. Compose fails fast unless `PUBLIC_BASE_URL`, `ALLOWED_EMAIL_DOMAINS`, `GOOGLE_HOSTED_DOMAIN`, `USER_SYNC_PROTECTED_USERNAMES`, `USER_SYNC_PROTECTED_EMAILS`, `UGOS_ADMIN_PATH`, `PACKAGES_ROSTER_URL` and `UGOS_ADMIN_USER` are set.

### Cloudflare Tunnel notes

- Public hostname `drive.example.com` routes to the app (and historically path `/admin*` → UGOS).
- UGOS is fragile under path prefixes → full portal also at **`https://ugos.example.com/`**.
- Edge caches static assets aggressively (`max-age` ~4h unless headers/query strings fight it). App sets short `Cache-Control` / `CDN-Cache-Control`; **still bump `?v=` on every UI ship**.

### NAS access from laptops

- **LAN IP** (e.g. `192.168.1.50`) — ping/SSH often fail off campus/VPN.
- **SSH:** `cloudflared access ssh` via an Access hostname (e.g. `ssh.example.com`).
- **Finder / network drive (SMB):** `smb://192.168.1.50` (your NAS LAN IP) with **NAS username + password** (not Google). Connect to the bare server to pick among all shares your ACL allows. LAN: [FINDER-NETWORK-DRIVE.md](./FINDER-NETWORK-DRIVE.md). **Remote:** Cloudflare WARP team `your-team`, tunnel private network = NAS LAN IP `/32`, enrollment allowlist (exact emails) — [REMOTE-SMB-WARP.md](./REMOTE-SMB-WARP.md). UI: sidebar **Connect in Finder**.
- **Web multi-share (NAS admins only):** Users in Linux group `admin` see a breadcrumb dropdown to switch among volume2 shares (InFocus Drive, Photos, Admin, AI Documentary, …) plus InFocus Editing. Non-admins stay on InFocus Drive. Packages service always uses InFocus Drive.
- **Do not** put the web hostname (e.g. `drive.example.com`) in Connect to Server — that hostname is HTTPS web only.
- Keep the NAS password and Google OAuth client secrets in your secret manager; they belong only in the NAS `.env`.

---

## 3. Backend architecture

### `app/main.py`

- FastAPI app, session middleware (`itsdangerous` / Starlette sessions), cookie `infocus_drive_session`.
- Session cookie `max_age` is 5 days (`session_max_age`; override with `SESSION_MAX_AGE`).
- `https_only=False` on cookie because TLS terminates at Cloudflare; backend is plain HTTP.
- Static files: `app.mount("/assets", StaticFiles(...))`.
- Middleware short-caches `/assets/*` and HTML shell.

### Auth flow

**Sign-in:** the sign-in screen offers **Continue with Google** and **Sign in with email**. For email sign-in, enter the registered email, then the six-digit code sent to that inbox in the same browser/page. Codes expire in 10 minutes, work once, and stop after five wrong guesses. Resend after one minute, up to five sends per email per hour. Manual NAS password/2FA sign-in remains available.

`POST /auth/email/request` and `/auth/email/verify` use the existing roster/protected-account/user-map policy and `ensure_for_login`; no NAS accounts are provisioned before email verification. Codes and browser challenges are HMAC-hashed in SQLite at `EMAIL_SIGN_IN_DB_PATH` (default `/config/email_sign_in.sqlite3`, on the existing persistent config mount). SQLite transactions serialize resends/guesses/redemptions across workers and restarts. Sessions retain the existing Drive user/uid/gid/share format and LAN handoff support.

**Rollout:** set `RESEND_API_KEY` and `RESEND_FROM_EMAIL` to a verified sender in the NAS environment, keeping all existing secrets intact. `SESSION_SECRET` must be configured. Compose passes these through; rebuild the Drive image for the new backend/UI. SQLite creates its own table; no Portal database migration is needed for Drive. Verify email delivery and sign-in at your `PUBLIC_BASE_URL` after deployment. Google sign-in is available alongside email codes; both preserve the destination folder.

Original Google flow:

1. `/auth/login` → Google OAuth (`hd` prefers Workspace domain). OAuth `state` is a **signed** token (`itsdangerous`, salt `oauth-state`) so callback does not depend on the session cookie host. This matters because `redirect_uri` is always `PUBLIC_BASE_URL`, while campus LAN prefer may open the app on `LAN_ORIGIN`.
2. `/auth/callback` → verify signed state → token + userinfo → domain check → map email → NAS user (`users.resolve_nas_user`). If login started on LAN (`state.lan`), mint a LAN handoff and redirect to `/auth/lan-handoff` on the LAN origin.
3. Session stores `email`, `name`, `picture`, `username`, `uid`, `gid`.
4. Unmapped / unauthorized → redirect to login with `error=not_authorized`.
5. Client `maybePreferLan` only switches **after** sign-in (handoff token); unsigned users stay on the public host for OAuth.

### `app/fsops.py`

- `resolve_rel(path)` — blocks `..`, stays under `DRIVE_ROOT`.
- `as_user(uid, gid)` — temporary euid/egid for ops.
- `list_dir`, `mkdir`, `rename`, `move_item`, `delete`, `write_upload_stream`, `open_for_download`, `disk_usage`.
- **Hidden junk:** filters incomplete downloads / temp markers (e.g. `.ug-tmp`, `.tmp`, `.partial`, `.crdownload`). **`#recycle` is NOT hidden** — shown as recycle bin.
- Move: `shutil.move` into destination **directory** (`dest_dir / src.name`).
- **Storage meter** (`/api/usage`): `shutil.disk_usage(drive_root)` = **whole volume** behind the mount (same as `df` on `/volume2`), not a per-share quota. UI label: “NAS volume”; tooltip explains free/used.

### Uploads

- **Streamed** simple path: async reader → bounded queue → `write_upload_stream` under `as_user`.
- Writes `.<name>.partial` then `os.replace`. Cap **2 GiB**.
- **Chunked multi-stream** (files ≥ 8 MiB): `POST /api/upload/init` → parallel `PUT /api/upload/chunk` (≤32 MiB) → `POST /api/upload/complete`. Staging under `/tmp/ifd-chunk-uploads/`. Client keeps `upload_id` in `localStorage` for **resume** after drop.
- Client runs **4 files in parallel**; each large file uses up to **8 chunk streams**.
- nginx: `proxy_request_buffering off`, `proxy_buffering off`, long timeouts — critical for large files through tunnel.
- **Upload workers:** one uvicorn process tops out near one CPU core (~850 Mbps on the NAS). `scripts/entrypoint.sh` also starts `IFD_UPLOAD_WORKERS` (default 3) loopback-only processes on `IFD_UPLOAD_PORT_BASE`+ (default 8793–8795) with `IFD_UPLOAD_WORKER=1`, which skips background jobs. nginx sends only the body routes (`/api/upload/chunk`, `/api/service/upload/chunk`, `/api/speedtest/upload`) to `upstream ifd_upload` (least-conn, main app as `backup`). These routes are stateless across processes (signed cookie, SQLite CLI tokens, on-disk upload sessions). Everything with in-memory state (sign-in lockouts, SSO flows, background jobs) stays on the main process. The watchdog restarts a dead worker.
- **Browser protocol:** measured Chrome uploads through Cloudflare are ~2× faster over HTTP/2 than HTTP/3 (QUIC), e.g. 520–640 vs 270–370 Mbps.

### Downloads / preview

- `GET /api/download?path=&inline=0|1`
- `GET /api/download/zip?path=&path=` — streaming **STORE** zip for multi-select and **folders** (folders expanded recursively; max 10k files / 8 GiB after expansion). Skips symlinks, `#recycle`, and temp/junk files.
- MIME via `mimetypes`; `content_disposition_type` attachment vs inline.
- Previewable kinds (browser): images (png/jpg/webp/…), video (mp4/webm/mov/…), audio, pdf, text-ish.

### Speed test

| | |
|--|--|
| Download | `GET /api/speedtest/download?size=` streams zeros (2 MiB chunks), max **512 MiB** |
| Upload piece | `POST /api/speedtest/upload` max **32 MiB** per request |
| Client | **8 parallel streams**; upload split like a real file (`uploadChunkSize`, ≤32 MiB pieces) + retry |
| Sizes UI | 32 / 64 / 128 / 256 / 512 MB |

Measures **browser → CF Tunnel → NAS**, not raw LAN iPerf.

### Team projects

`app/team_projects.py` (routes), `team_members.py` (people, invites, join, leave), `team_access.py` (who may use a project), `team_people.py` (who can be invited), `team_store.py` (SQLite rows), `team_files.py` (files as the member), `team_cleanup.py` (daily move to `#recycle`). API table: `AGENTS.md`.

- **Members and invites.** `meta.json` holds `members: [username]` (the creator, from create) and `invites: [{user, by, at}]`. Only members may use a project's routes; everyone else, invitees included, gets 404 (the NAS file check still answers 403 first). A `meta.json` with no `members` key is an older project, open to every Drive member (`role: "open"`; it takes no invites, 409 `open_project`). `GET /api/team/people?q=` searches the Drive members that can be invited (NAS users with uid ≥ 1000 and an email in passwd GECOS, display name from GECOS, never the email), minus the caller. The roster includes minors, so it is never handed out whole: `q` needs 2+ characters (shorter gives `[]`), at most 20 matches come back, and each member gets 60 searches a minute (429 `slow_down`). A member invites 1–10 people per call (`POST …/invites {users}`; 12 members + invites at most, 409 `team_full`; 409 `already_member`), any member cancels (`DELETE …/invites/{username}`), the invitee joins (`POST …/join` → `{id, slot}`) or declines (`POST …/decline`), and a member leaves (`POST …/leave`, their locks are released; the last member can't, 409 `last_member`). Each change rewrites `meta.json` under the project lock. A new invite sends a best-effort Resend email when Resend is configured; failures are logged without the address. The subject carries no member-chosen text, the body names the project shortened to 40 plain characters (no links), and `team_limits.py` sends at most one email per invitee and project a day (cancel and invite again doesn't resend) and 20 per inviter an hour. Leaving a project ends the leaver's open change feeds at once. `GET /api/team/projects` lists only projects where the caller is a member or invited, with `role`, `members`, `invites` (an invitee sees only their own), `invited_by`, `media_count` and `media_bytes` (cached per project on the footage revision, re-walked at most every 5 minutes, so list and dashboard polls don't walk the NAS). The footage list (`GET …/media`) gives each file's `by` (display name) when a team member's account owns it.
- **Website file routes.** `Team Projects/` is one shared folder on disk, so the Drive website's file routes (list, search, folder sizes, download, zip, thumbnails, share links, upload, mkdir, rename, move, delete) check membership through `app/team_web_access.py`: a `<name>.fcteam` folder and its `<name> Media` folder belong to the project in that `.fcteam`; members (everyone, for an open project) use them, Drive admins may read but not change them (403), everyone else gets 404, and listings and search leave other teams' projects out. Nobody writes into `Team Projects/` itself, and the folder can't be shared by link.
- **Media from the website.** `GET …/media` without `path` lists every original in `<name> Media/` (`{files: [{path, size, mtime}], count, bytes, truncated}`, at most 5,000; hidden files, `@…`/`#…` folders and symlinks left out), so footage uploaded through the Drive website shows up next to footage uploaded from InFocus Cut.

- **Footage from any member, and other Macs hearing about it.** Any member uploads into `<name> Media/` (InFocus Cut, the editing dashboard, or the Drive website; `app/team_media.py`). Every footage change bumps the project's `media` revision and sends SSE `media_changed {rev, path, by}`: team uploads on complete, and website uploads (simple and chunked), deletes, moves and renames when the path is inside a project's media folder on the drive-root share (another share with the same folder names is not a team project). A client that missed the event compares `media_rev` in the project list (or `rev` in the media list) with what it last saw.
- **Transfer speed.** Downloads (`GET …/media?path=`) are Starlette `FileResponse`s over the already-opened fd: `Range`/`If-Range`/`ETag`, so a client resumes from any byte and can fetch several ranges in parallel; reads are 1 MiB (`MEDIA_READ_CHUNK`, not Starlette's 64 KiB), with no whole-file reads. Uploads reuse the chunked sessions: chunks 1–32 MiB written in place into the hidden partial file in any order, `GET /api/upload/status` lists received chunks for resume, sessions live 24 h. Concurrency: chunk PUTs go to the upload worker pool (3 processes × `--limit-concurrency 64` by default) and everything else to the main process (`--limit-concurrency 200`), so a team of 3 each sending 4 chunks at once (the dashboard's and the app's default) uses 12 of 192 chunk slots. The dashboard sends 8 MiB chunks (bigger only for files over 2 GiB, at most ~256 chunks), so a dropped upload loses at most 32 MiB.
- **Editing dashboard.** `app/team_dashboard.py` + `static/editing.html`, `editing.js` (sign-in, project list), `editing-detail.js` (one project), `editing-upload.js` (footage upload with resume), `editing-ui.js`, `editing-api.js`, `editing.css`. Served at `/editing` on any host, and at `/` on `EDITING_HOST` (e.g. `editing.example.org`), from the same process and with the same session cookie, CSRF origin check and hardening as the rest of the Drive; the page itself gets a strict CSP (own scripts, same-origin fetches, no forms, no framing). Google sign-in started on `EDITING_HOST` returns to `https://<EDITING_HOST>/auth/callback`, so the session cookie lands on that host (cookies are host-only, so people sign in once on each host). Members see their projects and invitations (Join/Decline), and per project: sequences and who holds each lock, the team with online (an open change feed) and last opened, invites (invite from `/api/team/people`, cancel), footage with sizes in decimal units like InFocus Cut and Finder, and upload (file picker or drag and drop, progress, resume by adding the same file again within 24 h), storage and cleanup with Keep (creator or admin). It follows the project's change feed and polls every 30 s. InFocus Cut has no URL scheme yet, so "open in InFocus Cut" is a short instruction plus a Copy name button. A Drive admin (`is_nas_admin`) gets an "All projects" filter (`GET /api/team/projects?all=1`) and a read-only view of any project (`GET …/overview`, the footage list), plus the admin actions (Keep, force-release a lock, and Recycle now: `POST …/recycle`, the 30-day cleanup's move with its checks, refused with 409 while someone edits or exports); no downloads, uploads or invites unless they are a member. Non-admins never see projects they're not in (404). Deploy: `docs/DEPLOY.md` → Editing dashboard.
- **The folder's `meta.json` id is the anchor.** A row is only acted on while its folder's `meta.json` still carries the row's id. Cleanup forgets a row whose folder is gone or now holds another project (no notice, no move); creating or registering a project retires any other row that pointed at its folder; a project list follows a renamed folder only when the row's old folder no longer holds the id, so a copied `.fcteam` is left out instead of taking over.
- **Limits.** Request bodies: 64 MiB for create, `PUT …/sequences/{seq}` and `POST …/shared`; 64 KiB for every other team route (413). `POST …/shared`: at most 10,000 upserts and 10,000 deletes (413). Change feeds: 4 per user and 60 in all (429 `too_many_streams`), well under uvicorn's `--limit-concurrency 200`.
- **Versions.** `MAX_SCHEMA_VERSION` in `team_projects.py` is the newest FilmCraft schema the server accepts (400 `schema_unsupported` above it); bump it with the InFocus Cut release that adds a schema. A save with a newer schema raises the project's `schema_version`; clients never raise `min_app_version`, which only an operator sets by hand in `meta.json`. Create, `PUT` and `POST …/shared` all need `app_version` and `schema_version`.
- **Id slots.** Each member gets an id slot (1..=1023) per Mac, keyed on `X-Drive-Device` (same rules as for locks; no header is the device `""`, which also keeps every slot handed out before slots were per Mac). Create, the full GET and new-sequence locks use the caller's Mac's slot; 409 `no_slots` when every slot is taken.
- **Locks.** A lock needs a sequence that is saved (or was, before a delete) or a new id in the id slot of the caller's Mac; other ids are 404. Expired lock rows are pruned when locks are taken.
- **Recovering from `files_changed`.** Writes are fsynced, but a crash between a data file and `meta.json` can leave a hash that doesn't match, and every read then answers 409 `files_changed`. There is deliberately no automatic repair, because a mismatch can also mean someone edited the files outside InFocus Cut. An admin checks the files (compare `project.json` and `sequences/*.json` with a member's local copy), and if they are sound, sets the matching `sha256` hex values in `meta.json` → `file_hashes` (or restores the folder from `#recycle` or a backup).

---

## 4. Frontend architecture

No React/build step. ES modules:

| File | Responsibility |
|------|----------------|
| `index.html` | Layout shells, icon sprite (`#i-*`), modal scrim, upload tray |
| `app.js` | State, routing (hash), list/grid, sidebar tree, DnD, modals, preview, speed test |
| `api.js` | HTTP client, speedtest multi-stream, XHR uploads |
| `format.js` | `formatSize`, `describeKind`, `previewKind`, `displayName` |
| `app.css` | Tokens (`--brand-green`, light `.light`, sidebar `--sb-*`) |

### Routing

- Hash path: `#/` or `#/Shows/Subfolder`
- `pathFromHash` / `navigate` / `hashchange` → `loadFolder`

### Loading UX

- `loadFolder` sets `loading=true` but **delays skeleton** (`SKELETON_DELAY_MS ≈ 200`).
- If previous `items` exist, keep them dimmed (`.content.is-refreshing`) until data returns.
- Skeleton only if slow **or** no items yet.
- `loadRequestId` ignores stale responses.

### Sidebar

- Resizable width (`--sidebar-width`, localStorage `ifd-sidebar-w`, 180–480px).
- Nested folder **tree**: lazy `listFiles`, expand on navigate, chevron toggle.
- `#recycle` display name: **🗑️ Recycle** (`displayName` in `format.js`).
- `#recycle` auto-empties: `app/recycle_purge.py` runs daily at 04:00 on the InFocus Drive share and permanently removes anything deleted more than N days ago (deletion time = newest ctime of the entry and its folders inside the bin; UGOS's root `desktop.ini` is kept). NAS admins set N in the Recycle view (**Auto-delete**: never, 7, 14, 30 (default), 60, 90, 180, 365) via `GET/POST /api/recycle/settings`; stored in `/config/recycle_settings.json`. Worker off with `RECYCLE_PURGE_ENABLED=false`.
- Light theme: full `--sb-*` light tokens (not permanent dark rail).

### Selection & open

- Folders: **click opens**; checkbox selects.
- Previewable files: **click opens lightbox**.
- Other files: click selects; download via bar/menu/double-click path.
- Multi-select: checkboxes, shift/meta on non-folder rows where applicable.

### Drag-and-drop moves

- MIME `application/x-infocus-paths` + `state.dndPaths`.
- Drop targets: folder rows/tiles, tree rows, breadcrumbs, Up button, “Drive root” label.
- Rejects drop into self/descendant; skips no-ops (already in dest).
- OS `Files` drag still triggers **upload** overlay (ignored for internal DnD).

### Media viewer

- Modal on `#scrim` with `scrim--viewer`.
- **Video mode** (`.viewer--video`): near-full viewport, black stage, `object-fit: contain`, floating prev/next, space play/pause, `f` fullscreen.
- Images/PDF/text use standard framed stage.

### Theme / prefs (localStorage)

| Key | Meaning |
|-----|---------|
| `ifd-theme` | `light` / dark default |
| `ifd-view` | `list` / `grid` |
| `ifd-density` | `comfortable` / `compact` |
| `ifd-sidebar-w` | sidebar px |

---

## 5. nginx gateway highlights

File: `nginx.conf` (untracked; copy from `nginx.conf.example` and set your NAS LAN IP; mounted into gateway container).

- Listen **8790**
- `client_max_body_size 10g`
- App location: stream bodies (`proxy_request_buffering off`, `proxy_buffering off`), `proxy_read/send_timeout 3600s`
- `/admin/` reverse-proxy to UGOS with redirect rewrites (legacy path access)

---

## 6. Feature history (session summary)

Built / fixed across the conversation chain:

1. Cloudflare Tunnel + drive browser scaffold  
2. PAUSD OAuth + NAS user mapping  
3. Claude/design-system UI (Geist / Barlow / brand green `#00c72c`)  
4. Deploy pipeline via tar + docker compose  
5. Hide `*.ug-tmp` style junk; show `#recycle` as 🗑️ Recycle  
6. Folder click-to-open; checkbox-only select for selection  
7. Resizable sidebar + nested folder tree  
8. Drag-and-drop moves  
9. Light-mode sidebar tokens  
10. Skeleton flicker fix (delayed skeleton)  
11. Media/document preview lightbox  
12. Drive speed test (multi-stream)  
13. Large upload reliability (stream write + nginx unbuffer + chunked speedtest)  
14. Cinema video viewer layout  

---

## 7. Security notes

- Auth required for all file APIs.
- Path traversal blocked in `resolve_rel`.
- Effective permissions = mapped NAS user (not superuser file bypass for content).
- Sessions are cookie-based; treat `SESSION_SECRET` as critical.
- Speed test discards data (not written to share).
- Do not log tokens or `.env` contents into git or agent docs.

---

## 8. Local vs production paths

| Context | Path |
|---------|------|
| Dev machine | your clone of this repo |
| NAS compose project | `/volume1/docker/infocus-drive` |
| Share data | `/volume2/InFocus Drive` |
| Container data | `/data/InFocus Drive` |

---

## 9. Testing checklist (manual)

After deploy:

1. Hard-refresh or confirm `index.html` references new `?v=`  
2. Login with `@pausd.org` / `@pausd.us`  
3. Navigate folders (single click), expand sidebar tree  
4. Preview an mp4 / image / pdf  
5. Upload a small file; optionally large file  
6. Drag a file onto another folder  
7. Speed test 32 MB then optionally 256 MB  
8. Toggle light/dark — sidebar should follow  
9. `/admin` or UGOS link still works  

---

## 10. Packages ↔ NAS storage (Package Cycles)

infocus-packages can store cycle media on the NAS via a **service API** (not end-user OAuth).

### Drive env / compose

| Env (drive `.env`) | Purpose | Prod note |
|--------------------|---------|-----------|
| `PACKAGES_SERVICE_TOKEN` | Shared secret (= packages `DRIVE_SERVICE_TOKEN`) | Set on NAS |
| `PACKAGES_SERVICE_USER` | NAS user for writes | e.g. `admin` |
| `PACKAGES_ROOT` | Extra allowed path prefix (Cycles + Storage are always allowed) | `Package Cycles` |
| `SHOWS_ROOT` | Read-only folder for the automatic show editor (switcher recordings). Empty turns it off | `Shows` |
| `WORDPRESS_URL` | News site the Portal posts packages to. Drive relays the Portal's `/wp-json` calls to it at `/api/service/wordpress/wp-json/...` (the site's Cloudflare challenges Workers). Empty turns the relay off | `https://infocusnews.tv` |

`docker-compose.yml` must pass these into the container (`env_file: .env` **and** explicit `environment:` entries). A host-only `.env` without compose wiring left the API unconfigured until fixed.

### Service API

| Endpoint | Role |
|----------|------|
| `POST /api/service/ensure-dir` | mkdir -p under Package Cycles or Package Storage |
| `POST /api/service/mint-token` | Short-lived path-scoped token |
| `POST /api/service/upload` | Multipart (service bearer **or** form token) |
| `GET /api/service/file` | Download/stream (Range); query token or bearer |
| `GET /api/service/list?path=` | List a folder (bearer only): `{ path, items: [{ name, path, isDir, size, mtime }] }`, no dotfiles or `#recycle` |
| `DELETE /api/service/file` | Delete |
| `GET /api/service/youtube/transcript/{id}` | A public YouTube video's English captions read with yt-dlp (manual over automatic): `{ videoId, language, automatic, segments: [{ start, text }] }`. For the Portal's Coverage Map political-lean check; nothing is stored (`app/youtube_transcripts.py`) |

**Read roots vs write roots.** Writes (`ensure-dir`, `upload`, `upload/*`, `DELETE`, and `rw`/`w` tokens) work only under Package Cycles and Package Storage. Reads (`list`, `file`, and `r` tokens) also cover `SHOWS_ROOT` (default `Shows/`), where the switcher's recordings land. The Portal's automatic show editor lists it and hands the editing Mac short-lived `r` tokens, so the Mac needs no Drive sign-in. Every write to `SHOWS_ROOT` is refused with 403. `PACKAGES_SERVICE_USER` must be able to read that folder on the NAS: give it read (not write) on `Shows/` in the share's permissions.

**CORS** (required for browser upload from packages): allow the packages app origin(s) (e.g. `https://packages.example.com`), `*.vercel.app`, localhost:3000. Without CORS, curl works but the browser fails silently / “upload failed”.

### Layout (flat — video only)

```
Package Cycles/{Project name}/{Folder name}/{filename}.mp4
Package Cycles/{Project name}/{Folder name}/{filename}.poster.jpg
```

Example: `Package Cycles/Package Cycle 1/Final Cut/20260114_A741379.MP4`

**Do not** nest `/{media title}/v1/` — that was an earlier path builder; NAS was flattened and DB `nasPath` updated.

### Packages side

| | |
|--|--|
| Flag | `MEDIA_STORAGE_PROVIDER=NAS` |
| Client | Direct XHR to Drive (not Vercel body) |
| READY | Immediate after upload — **Bunny does not process NAS files** |
| Thumbnails | Browser frame capture → `*.poster.jpg` beside video |
| Legacy Bunny | Rows with `storageProvider=BUNNY` still play from Bunny |

Full ops + troubleshooting: `docs/NAS-STORAGE.md` in the infocus-packages repo.

## 11. Meetings Scribe

The Portal's meetings send notes requests to `/api/service/meetings/scribe/{start,rekey,stop}`. These routes (`app/meetings_service.py`, service bearer) forward to the `infocus-scribe` container (isolated bridge network, published on `127.0.0.1:8792`). The Scribe reports notes status to `POST /api/internal/scribe/notes/{id}` (`SCRIBE_INTERNAL_TOKEN`, local callers only, blocked at nginx), and the Drive relays it to the Portal. Headless Chromium records each speaker in the meeting, faster-whisper transcribes in a child process, and an on-demand `ollama serve` inside the Scribe writes Redrule-format notes; nothing heavy runs while idle. The notes land in `Meetings/` on the Drive. `GET /api/service/meetings/{id}/transcript` serves `transcript.md`. Audio never leaves the NAS. Full detail: [MEETINGS-SCRIBE.md](./MEETINGS-SCRIBE.md).

## 12. Open improvements (not done)

- Custom video controls (still native browser controls)
- Chunked resumable real-file upload — **shipped** (init/chunk/complete + localStorage resume)
- Parallel multi-file upload + zip multi-download — **shipped**
- Office doc preview (docx/pptx need conversion)
- CF cache purge automation on deploy
- Automated tests / CI
- Automated Bunny → NAS media migration script
- Backfill posters for NAS videos uploaded before poster support
- Remote SMB via WARP: **shipped** (tunnel CIDR, allowlist enrollment, Include split tunnel, Gateway Allow NAS SMB). Ops: [REMOTE-SMB-WARP.md](./REMOTE-SMB-WARP.md). Optional later: Google Workspace IdP instead of OTP
