# InFocus Portal for iPhone: architecture

A native SwiftUI app for the InFocus Portal. Tabs: **Home · Packages** (students) or **Groups** (producers) **· Calendar · Messages · More**. Every Portal page without a native screen still opens inside the app, signed in, in a web view. So nothing is ever unreachable, and native screens can replace web pages one at a time.

iOS 17+, Swift 5 mode, no third-party packages. Generate the project with `xcodegen` (from `ios/`). Build and test with the release Xcode:
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project InFocusPortal.xcodeproj -scheme InFocusPortal -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test`.

## Folders (`InFocusPortal/`)

| Folder | What's in it | Owner |
|---|---|---|
| `App/` | `InFocusPortalApp`, `AppDelegate` (push), `AppModel` (phases, sign-in/out, session end, deep links), `RootView`, `SystemAppearance`, `AppConfig` | shell |
| `Design/` | `Brand` (colors), `Typography` (Lexend, Geist Mono, type scale, `Eyebrow`), `Buttons`, `Bars` (opaque bars, back button, `BarItem`), `BrandList`, `Components` (`card()`, `Nameplate` with its `status` tags, `SectionHeader`, `StatusTag`, `LiveTag`), `Layout` (`Panel`, `StepList`, `.stickyActionBar`, the web kit's Panel, StepList and StickyActionBar), `StateViews` (`Skeleton`, `SkeletonList`, `ErrorStateView`, `EmptyStateView`, `LoadableView`), `MessageView` | shell (add, don't change) |
| `Networking/` | `PortalClient`, `PortalError`, `PortalClosure` (the Portal's "closed to students" notice, shown by `App/PortalClosedView`; words and times come from the Portal), `PortalJSON`, `Loadable`, `PortalUpload` | shell |
| `Session/` | `PortalUser` (roles and flags), `SessionStore`, `Preferences` (appearance) | shell |
| `Navigation/` | `AppTab`, `Route`, `DeepLink`, `Router`, `BadgeCenter`, `RouteDestination`, `MainTabView` | shell |
| `Features/Work/` | `HomeTab`, `WorkTab`, `WorkRoute`, `WorkDestination`; `Packages/` (student stages: cycle guide, brainstorming, A-roll/B-roll, Initial Cut, Final Cut, uploads), `Groups/` (producer review of every stage, Final Cut grading, Package of the Cycle), `Shared/` (stage feedback thread, media views) | **Work agent** (Home, my packages and stages, Groups review) |
| `Features/Calendar/` | `CalendarTab`, `CalendarRoute`, `CalendarDestination`, `DayNotesEditor` and `CalendarNotesDocument` (notes, package pills, scenic image; formatted notes kept byte for byte), `ShowUploadView` (whole-show upload to Drive and YouTube), `TeleprompterScreen` and `TeleprompterRunView` (scripts and the full-screen prompter), `Editing/` (Show > Editing for producers: one show's automatic edit from `api/show-roles/edits`: start from the Drive recordings, follow it, watch it, approve or send back) | **Calendar agent** (Master Calendar, The Show, show upload, teleprompter) |
| `Features/Grades/` | `GradesScreen`, `ExtensionsScreen`, `GrantExtensionSheet`, `Members/`, `GradesRoute`, `GradesDestination` | **Grades agent** (grades, extension requests and exec grants, Members notes) |
| `Features/Messages/` | `MessagesTab`, `MessagesRoute`, `MessagesDestination`, `Equipment/` (checkout requests, my gear, Manage: requests, out, inventory, managers), `Livestreams/` (sign-ups, event editor, credit, managers), `Shared/` (person picker, avatars) | **Messages agent** (chats, equipment, livestreams) |
| `Features/Announcements/` | `AnnouncementsRoute`, `AnnouncementsDestination`, feed/detail/compose views, `SubmitAnnouncementView`, `SlackPostCard` (attachments open in Quick Look; `SlackFiles` downloads them with `PortalClient.download`) | **Announcements agent** (class feed, submit form, submitted announcements, PA script) |
| `Features/PackageCycles/` | `PackageCyclesRoute`, `PackageCyclesDestination` | **Package Cycles agent** (roster: topic, members, producer; cycle dates) |
| `Features/Publishing/` | `PublishingRoute`, `PublishingDestination` | **Publishing agent** (Publishing Queue, YouTube publication status) |
| `Features/GradeEditor/` | `GradeEditorRoute`, `GradeEditorDestination` | **Grade Editor agent** (execs: gradebook editing and Participation) |
| `Features/Meetings/` | `MeetingsScreen` (More → Producer tools → Meetings), `MeetingCallScreen` (full-screen call), `MeetingsService` (+ sample meetings), `MeetingsRoute` | **Meetings** (producer meetings: list, join, call) |
| `Features/Review/` | `WorkspacesScreen`, `ProjectScreen` (folders, media, uploads), `ReviewScreen` (phone-first: the AVKit player or image stays on top with `ReviewNoteMarkers` under it, notes scroll beneath, `ReviewNoteBar` stays at the bottom and pauses the video while typing; versions, status, every timecoded and pinned comment from `GET api/media/<id>/review`; tapping a cut on a stage or a review notice opens it), `PackageDecisions` (an Initial Cut's Needs revisions / Approve / Approve anyway / Unapprove in the bottom bar, `POST api/media/<id>/package-approval` like the web review), `RevisionUpload` (a student uploads the revised Initial Cut from the review once it's sent back), `ReviewPackageCard` (the approval path), `ShareLinksScreen`, `ReviewAPI` (+ `ReviewStub` for the sample app), `ReviewRoute` | **Review agent** (workspaces, projects, media review, guest links) |
| `Features/More/` | `MoreTab`, `SettingsScreen` (+ profile, email notifications, PINs, signature), `PortalPagesScreen`, `PortalPagesCatalog`, `MoreRoute` | shell |
| `Features/Admin/` | `AdminRoute`, Admin dashboard (access requests, people, producer team, backups, View as from `api/auth/view-as/status`; `ViewAsBanner` is the "viewing as" banner and exit, also in Settings), Managers (`api/managers`), `Vault/` (Passwords; the level comes from `api/vault/access`) | **Admin and tools** |
| `Features/Community/` | `CommunityRoute`, `CommunityDestination`, `IdeasScreen` (story ideas by run date, `GET api/ideas`), `ClassBoardScreen` and `ClassBoardSections` (lanes, gates, due next, livestreams, calendar; `GET api/class-board`, refreshed every 30 s), `ClassBoardSettingsSheet` (board cycle; the PIN is in Settings → PINs), `CommunityStubs` (sample data) | **Community** (class pages) |
| `Features/Seasonal/` | Halloween, Thanksgiving and Christmas. `SeasonGate` turns a season on only if `GET api/public/seasons` lists it (last good answer cached in UserDefaults; never fetched means no season; windows are local-time `MM-DD`; the Portal's `priority` wins overlaps, minus seasons turned off on this device), refreshed at launch, on becoming active and at local midnight. DEBUG `-InFocusSeason christmas\|thanksgiving\|halloween\|off` (`-InFocusHarvest on\|off` still works), `-InFocusSeasonBusy YES` (visitors every few seconds), `-InFocusHarvestGiant YES`. `SeasonPalette` (read by `Brand`) and the seasonal wordmark/mark (`HarvestArt.wordmark`/`brandMark`); `HarvestSeasonStore` (Thanksgiving) and `SeasonStore` (Christmas, Halloween: theme, snow, welcome, counts, `carryOver`); the yearly welcomes; Home's visitors (`HarvestLayer`, `ChristmasLayer`, `HalloweenLayer` on the shared `SeasonVisitors`); one `SeasonTally` batching catches to `POST api/thanksgiving`, `api/christmas`, `api/halloween`; the leaderboards (`LeaderboardScreen<Kind>`, `GET api/thanksgiving` / `api/christmas`, with the contest's phases and countdown); Halloween's synced totals (`GET api/halloween`); the Appearance toggles; mounted by `.seasons()` in `RootView` | **Seasonal** |
| `Web/` | `PortalWebController` (one WKWebView), `PortalWebView`, `PortalPageScreen` (fallback page), `PortalNavigation` (link policy), `PortalBridge` (JS bridge), downloads, offline view | shell |
| `Push/` | `PushRegistrar` (APNs token → `POST /api/push/native-device` with `platform: "ios"`), `NotificationRouter` (taps → deep links), `NotificationOfferView` | shell |
| `SignIn/` | PKCE hand-off (`PortalSignIn`, `/app-sign-in` → `infocus://signed-in`), `PortalAPI`/`PortalCookies`, `WelcomeView`, `EmailSignInScreen` | shell |

**Rule for feature agents:** only edit your own `Features/<Area>/` folder. Every placeholder root and destination there may be replaced, and you can add files. If you need something shared (a new design component, a client helper), add a new file in your folder first and say so in your report. Don't edit shell files. Two exceptions: adding a case to your own route enum is fine, and so is adding a file under `Design/` that nobody else touches, as long as you mention it.

## Adding a native screen

1. Add a case to your route enum (for example `WorkRoute.group(rowId:stage:)`). These enums are already wired into `Route`, `RouteDestination` and `DeepLink`.
2. Return your view for it in your `…Destination`.
3. Push it from anywhere: `router.push(.work(.group(rowId: id, stage: nil)))`, or with a `NavigationLink(value: Route.work(…))`.
4. If a Portal URL should open it (from a notification or a link), parse that path in your enum's `static func deepLink(_ path: [String], _ query: [URLQueryItem]) -> DeepLinkMatch?`. `path` is the URL path split on `/` (`["groups", "row1", "initial-cut"]`); a subdomain becomes the first component (`equipment.` → `["equipment", …]`). Return the tab to switch to and the route to push (nil means the tab's root). Return nil to fall through: the page then opens in the web view.
5. Add an XCTest for the decoding and for any deep link you parse (see `InFocusPortalTests/`, which has a `StubProtocol` for network tests).

The route enums and the Portal links each one opens:

| Enum | Cases | Deep links parsed today |
|---|---|---|
| `WorkRoute` | `group(rowId:stage:)`, `studentStage(StudentStage)` | `/groups` (Work root), `/groups/<rowId>[/<stage>]`, `/information`, `/brainstorming`, `/a-roll`, `/initial-cut`, `/final-cut` |
| `CalendarRoute` | `day(date:)`, `theShow`, `showUpload(date:)`, `teleprompter(showDate:docId:)`, `editing(date:)` | `/master-calendar[?date=]`, `/show-roles`, `/teleprompter[?showDate=&doc=]` (and `teleprompter.` host), `/editing[?date=]` (`?view=machines\|settings\|howto` and `?link=` stay web pages) |
| `GradesRoute` | `grades`, `extensions`, `extensionRequest(id:)`, `members` | `/grades` (and `grades.` host), `/extensions[/<id>]`, `/extension-requests[/<id>]`, `/members` (all on More) |
| `MessagesRoute` | `conversation(id:)`, `equipment`, `equipmentAt(EquipmentSection)`, `livestreams`, `livestream(id:)` | `/equipment` (and `equipment.` host), `/equipment/request`, `/equipment/manage`, `/livestreams[/<id>]` (on More) |
| `AnnouncementsRoute` | `feed`, `announcement(id:)`, `submitted`, `pa`, `submit` | `/announcements` (Calendar tab), `/announcements/submitted`, `/announcements/pa`, `/submit-announcement` (More) |
| `PackageCyclesRoute` | `home` | `/package-progress`, `/package-cycles` (More) |
| `PublishingRoute` | `home` | `/publishing-queue` (More) |
| `GradeEditorRoute` | `home`, `participation`, `cycleStudent(cycle:userId:)`, `gradebook(userId:)` | `/grade-editor[?view=participation]`, `/participation` (the Portal redirects it to the Grade Editor; both also on the `grades.` host) (More) |
| `MeetingsRoute` | `home`, `call(id:)`, `notes(id:)` | `/meetings` (More), `/meet/<id>` (the call: `Router.joinMeeting` presents it full screen over the tabs instead of pushing; meeting pushes carry this path), `/meetings/<id>` (notes, More) |
| `ReviewRoute` | `workspaces`, `project(id:folderId:)`, `media(projectId:mediaId:versionId:)`, `shareLinks(projectId:)` | `/workspaces`, `/projects/<id>[?folderId=]`, `/projects/<id>/review/<mediaId>[?version=]` (Home). `/g/<token>` guest pages stay web pages |
| `AdminRoute` | `home`, `accessRequests`, `people`, `producerTeam`, `backups`, `viewAs`, `managers`, `socialMedia`, `passwords`, `vaultEntry(id:)` | `/admin`, `/managers`, `/managers/social-media`, `/passwords` (all More) |
| `CommunityRoute` | `ideas(date:)`, `classBoard` | `/ideas[?date=]`, `/class-board` (More); `/activity` opens Settings |
| `SeasonalRoute` | `leaderboard` (Thanksgiving), `christmasLeaderboard` | `/thanksgiving`, `/christmas` (More) |
| `MoreRoute` | `settings`, `portalPages` | `/settings` |

`/` and `/dashboard` go to Home. Anything else becomes `.portal(PortalPage(url:))` on the current tab.

Every signed-in Portal page has a native screen; `PortalParityTests` checks that each one resolves to a native route. The review screen, story ideas, the Class Board, Managers, View as and Passwords read Portal APIs added for the app (`GET api/media/<id>/review`, `api/media/<id>/versions/<versionId>/poster`, `api/ideas`, `api/class-board`, `api/managers`, `api/auth/view-as/status`, `api/vault/access`); a Portal without them answers 404 and those screens can't load, so deploy the Portal first. These parts stay on the web on purpose:

- On the web review and project pages: quick grades, transcripts, comment import, member assignment, moving media, project download, new versions of an item and legacy Bunny uploads.
- `/g/<token>` guest review pages, for people without a Portal account.
- The equipment checkout kiosk and equipment passkeys (the Equipment toolbar menu).
- Admin > School year and Admin > System (integrations and reset), the Instagram Post Maker, the password vault's CSV import, and the browser- or Mac-only Settings sections.
- Package of the Cycle certificate downloads, and Publishing Queue final-cut downloads.
- Editing's Machines, Settings and How to views, a machine's link approval, recording previews, debug-log downloads and Change details (the upload dialog with the edited file).
- Formatting in Master Calendar notes (bold, italics, underline, lists): the native editor shows it and keeps it exactly, edits only plain paragraphs and pills, and links to the Portal to change formatted parts.

## Talking to the Portal

```swift
@Environment(\.portalClient) private var client

struct GroupTile: Decodable, Identifiable { let id: String; let topic: String; let updatedAt: Date }
let tiles: [GroupTile] = try await client.get("api/groups", query: [URLQueryItem(name: "cycle", value: "2")])
try await client.post("api/comments", body: NewComment(mediaId: id, body: text))            // answer ignored
let saved: Comment = try await client.post("api/comments", body: NewComment(…))            // decoded
try await client.patch(…); try await client.put(…); try await client.delete("api/x/\(id)")
```

- Paths are relative to the Portal, like `api/...`. The client sends the signed-in session cookie, which is the same session the web view uses, along with a Mobile Safari + `InFocusiOSApp/<version>` user agent.
- The session cookie is also kept in the Keychain (`Session/SessionKeychain.swift`). On some iPhones the web view's cookie store came back empty at launch, which showed the welcome screen to people who were still signed in. Launch puts the Keychain copy back when the store has none (`PortalCookies.restoreSaved`). Sign out, a 401 and a fresh install clear it.
- Responses are the Portal's `{ data }` envelope; you get `data` decoded. Dates decode from ISO 8601 (with or without fractional seconds) or from `YYYY-MM-DD`. Keep date keys like `"2026-10-07"` as `String` when they're keys, not instants.
- Errors throw `PortalError` with words ready to show (`error.localizedDescription`):
  - `.forbidden(message)`: the person (or the sample account) can't see this. Show it as "not available", don't crash.
  - `.offline`.
  - `.server(status:message:)`: carries the Portal's `{ error: { message } }` text.
  - `.decoding`.
  - `.unauthorized` (401) is handled for you: the app goes back to sign-in.
- Find the API you need by reading the Portal repo: routes live in `app/api/**/route.ts` and logic in `src/server/`. Match the web client's calls, which are in the page's `*-client.tsx`. Don't invent endpoints. If one is missing, say so in your report.
- Files (not JSON): `let (data, response) = try await client.download("api/slack/files/\(id)")`. Same session, errors and 401 handling as the JSON calls; don't call `URLSession` yourself.
- Uploads: ask the Portal's upload route for a destination, then `PortalUpload.file(at:to:method:headers:progress:)` streams the file from disk with progress. See the Portal's `docs/NAS-STORAGE.md` for the Drive/NAS flow the web uses.
- Load state: hold a `Loadable<T>`. Render it with `LoadableView(state, retry:) { value in … }`, or by hand with `SkeletonList` / `ErrorStateView` / `EmptyStateView`. Use `.refreshable` for pull-to-refresh.

## Session and roles

`@Environment(SessionStore.self) private var session`, then `session.user` (`PortalUser`). It's loaded after sign-in from `GET api/profile`, `GET api/platform/me` and `GET api/package-cycle/stage`. The flags match the web sidebar (`components/app-shell.tsx`):

| Flag | Meaning |
|---|---|
| `role` | `PlatformRole?`; nil means a student |
| `isProducer` | associate producer and up (Groups, Members, Package Cycle, Publishing Queue, The Show) |
| `isAssociate` | `ASSOCIATE_PRODUCER` |
| `isExecutive` | stage 3: EP or super admin; never the adviser |
| `isAdviser`, `isSuperAdmin` | super admin includes the adviser (platform admin powers) |
| `onStudentPackage` | on a Package Cycle roster this cycle |
| `doesStudentWork` | `!isProducer \|\| (isAssociate && onStudentPackage)`: shows the student cycle stages |
| `seesStudentGrades` | below EP (EPs, the adviser and the super admin have no gradebook) |
| `canManageGrades`, `canManageAccounts` | EP and up |
| `sampleOnly` | the Apple App Review account (see below) |

The server enforces access no matter what. These flags only decide what to show.

### The App Review sample account (`sampleOnly`)

Apple's reviewer signs in through **Sign in with an email code** on the welcome screen. That's the Portal's own `/sign-in` page in a web view, and its code field accepts 6–32 digits. The account is confined on the server: only its dashboard/workspace/projects, settings and the `/api/workspaces|projects|media|comments|guest-links|profile|onboarding|notification-preferences|push|auth` APIs. Everything else answers **403**, or redirects pages to `/dashboard`. `GET api/profile` returns `sampleOnly: true` for it, and the app then:

- shows only the **Home** and **More** tabs (`AppTab.visible(for:)`), with More holding just the profile row and **Settings**;
- refuses routes outside Home, Settings and Portal pages in `Router` (deep links land on Home);
- skips `platform/me`, `package-cycle/stage` and badge calls.

Feature agents:
- **Work (Home):** for `session.user?.sampleOnly == true`, Home must show that account's workspace and projects: a sample project with images and comments, which it can comment on. Use only the allowed APIs above, and none of the class surfaces (packages, groups, cycle).
- **Every agent:** never call class APIs when `sampleOnly`, and treat `PortalError.forbidden` as "not available here" with an `EmptyStateView`, not an error screen.

## Navigation, deep links, badges

- `@Environment(Router.self) private var router`. Use `router.push(_:)`, `router.openPortal("announcements/submitted", title: "Submitted")`, or `router.open(url)` for a deep link (switches tab and resets it). Tapping the selected tab pops to its root.
- Notification taps carry `url` (a Portal page): `NotificationRouter` → `AppModel.open` → `Router.open` → `DeepLink.resolve`. If the person is signed out, the page opens right after sign-in.
- `@Environment(BadgeCenter.self) private var badges`, then `badges.set(count, for: .messages)` to set your tab's badge (unread chats, stages waiting on you). More's badge is extension requests waiting on this person. It refreshes on sign-in and whenever the app becomes active.

## Fallback web view

`PortalPageScreen(page:)` or `PortalPageScreen(path:title:)` shows any Portal page in its own `PortalWebController` (`embedded: true`). It shares the cookie store with every other web view, so it's signed in. It has the page title, a progress line, the offline view, and Back/Reload/Share. Links keep the Portal's in-app/out-of-app policy (`PortalNavigation`): Google sign-in becomes the native hand-off, and the Portal's Sign out becomes the native sign-out. The Portal page shows its own header too; that's expected for fallbacks.

## Design

Follow the Portal's `DESIGN.md` §10 (same tokens as the website):
- Planes instead of outlines: page, `card()` (14pt radius), wells (`Brand.raised`) and quiet fills (`Brand.quiet`). `Brand.line` is for row dividers, `Brand.control` for field borders. No card inside a card, no shadows, no gradients.
- Main buttons and selected chips are `Brand.primary` (black in light, Soft White in dark). `Brand.green`/`Brand.fill` is for small marks, links and progress, never a button. Record Red only for a LIVE dot. Errors use `Brand.danger`, never Record Red.
- Lexend everywhere (`.lexend(size, weight)`, `.h1/.h2/.h3/.section/.bodyText/.small`), dates included. `.mono` (Geist Mono) only for timecodes, timers, compared numbers and IDs. Sentence case, no all-caps labels, no wide tracking.
- `Nameplate` is the page header, right on the page. Leave its eyebrow empty when the bar's title already says it, or use `.quietBarTitle()` when the title repeats.
- States are a dot and a word (`StatusTag`), never color alone.
- Bars are opaque, never system glass (`Design/Bars.swift`): `BarItem` instead of `ToolbarItem`, `.holdsBack(_:)` instead of `navigationBarBackButtonHidden`. The tab bar is `Navigation/BrandTabBar.swift`.
- Lists: `BrandList` / `BrandForm` with `.scrollContentBackground(.hidden).brandBackground()`. Scrolling screens use `.screenPadding()`. Touch targets at least 44pt.

## DEBUG helpers

`-InFocusStubSession <student|associate|producer|admin|sample>` shows the tabs without a Portal, with fictional people. `-InFocusOpen <portal path|more|portal-pages>` opens a screen at launch. For screenshots, build with `INFOCUS_PORTAL_HOST=portal.example.com` so no web view loads the real Portal (never QA the live Portal in a simulator), then use `xcrun simctl io <device> screenshot`.

## Placeholder screens

`PortalFallback(path:title:)` (Web/) shows a Portal page in the in-app web view. New areas start with it in their `…Destination` and swap in native views case by case. More → **Producer tools** (producers only; Grade Editor needs `canManageGrades`) links Meetings, Package Cycle, People (Members), Publishing Queue, Grade Editor (with Participation, executives only) and Submitted announcements. **Class** links story ideas, the submit form and the Class Board; **Admin and tools** links Admin (`canManageAccounts`), Managers and Passwords (producers, and anyone a producer shared a login with, from `api/vault/access`). Both are hidden for the sample account.
