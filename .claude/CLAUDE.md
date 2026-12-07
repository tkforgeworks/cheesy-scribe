# cheesy-scribe — Claude reference

## What this is

Cheese-tasting notes app modeled on the 33Books tasting notebook: track,
record, and look back at cheeses tasted. **v0.4.0 is released** (2026-12-07;
v0.3.0 on 2026-10-19; v0.2.0 on 2026-10-16; v0.1.0 on 2026-10-12; GitHub
release + Play internal testing). The original plan is
`docs/CHEESE-1-decomposition.md` (inventory of the design handoff, decisions,
architecture, and the ticket list mirrored in Jira epics CHEESE-3..12). The
design handoff itself lives in `docs/design_handoff_cheesy_scribe/`
(`DESIGN_SPEC.md`, `lib/theme.dart`, `lib/models.dart`, JSON schemas, hi-fi
HTML mockups). Keep this file in sync as decisions land.

## Stack & commands

Flutter 3.47.5 / Material 3, **Android only** (no desktop, iOS or web
targets). Dart package `cheesy_scribe`, application id
`com.tkforgeworks.cheesy_scribe`. Android platform only; portrait-only via the
manifest and `SystemChrome`.

Layout so far:

- `lib/main.dart` — `ProviderScope` + `ScribeApp` (`MaterialApp.router`;
  creates the router once in its State; `initialLocation` param for tests).
- `lib/app/router.dart` — `createScribeRouter()`: `ShellRoute` for every
  drawer destination, `/notes` (initial), `/library`, `/stats`, `/settings`,
  `/account`, `/about` (`NoTransitionPage`, reached with `context.go`, menu
  icon in the app bar; CHEESE-47 moved Account and About in, against
  DESIGN_SPEC §6/§7's "back app bar"), plus
  root-navigator routes `/notes/new` and `/notes/:id/edit` (`slideUpPage`,
  fullscreen dialog), `/notes/:id`, `/library/:styleId`,
  `/account/check-email`, `/auth/set-password` (CHEESE-61),
  `/account/add-password` (CHEESE-64), `/tour` (CHEESE-49, `slideUpPage`),
  `/licenses`, `/feedback`, `/glossary`, `/glossary/:section` (`_pushedPage` = Flutter's `MaterialPage`: Android
  slide-and-fade + predictive back). No `/login`. `new` is declared before
  `:id`. **Every root route needs a `pageBuilder`**: go_router 18 looks for
  `material_ui`'s `MaterialApp`, misses ours and gives plain `builder:`
  routes a `NoTransitionPage` (CHEESE-43; `test/app_test.dart` pins it).
  A top-level `redirect` sends the auth-callback URI (`isAuthCallback`:
  the App Link `https://tkforgeworks.com/apps/cheesy-scribe/auth/` plus
  whatever the mail appended, matched by scheme, host and path prefix
  since go_router drops the trailing slash; Android hands the router the
  whole URI, cold or warm) to `/account`; forge_core verifies the token
  from the same link itself (CHEESE-61, found on rc.2 as "no routes for
  location"; CHEESE-68 for the App Link and the token links). `test/support.dart`'s `openLink()` sends the
  engine's `pushRouteInformation` for the warm case.
- `lib/app/shell/` — `ScribeShell` (Scaffold owning the drawer; screens are
  their own Scaffolds and call `ScribeShell.openDrawer(context)`, not
  `Scaffold.of`. Its `PopScope(canPop: false)` makes system back on a
  destination open the drawer, and back with the drawer open call
  `SystemNavigator.pop()`; pushed screens, sheets and the search view sit
  on navigators go_router pops first, so back stays a real back there.
  Costs the predictive back-to-home preview on destinations), `ScribeDrawer` (`DrawerDestination`/`DrawerPill`; no Sign
  out — local-first), `ScribeSearchBar` (menu icon + avatar), providers
  `appVersionProvider` (package_info_plus) and `displayNameProvider`
  (derived from settings). No placeholder screens remain.
- `lib/data/models/` — `TastingNote`, `CheeseStyle`, `AppSettings`,
  `TastingStats`, enums (`MilkType`, `TextureLevel`, `RindType`,
  `FlavorNote`, `PriceUnit`, each with a `label`); import the `models.dart`
  barrel. Plain immutable classes with `==`, `copyWith` (sentinel-based, so
  `copyWith(price: null)` clears) and JSON matching
  `docs/design_handoff_cheesy_scribe/schema/*.schema.json` — the schemas are
  maintained, and `test/data/models_test.dart` validates emitted JSON
  against them with `json_schema`. `tastedAt` is a local-midnight date
  (`YYYY-MM-DD` in JSON); `createdAt` is UTC date-time; `updatedAt`
  (CHEESE-58) defaults to `createdAt`, is stamped by the repository on
  save, and is **sync metadata excluded from `==`/`hashCode`** so the
  form's dirty check and "stored equals draft" tests are unaffected.
  `NoteTombstone` (id + `deletedAt`) is the deletion marker type.
- `lib/data/db/app_database.dart` — drift schema v5 (v2 changed no
  table, CHEESE-45; v3 added the sync bookkeeping, CHEESE-58; v4 the
  ownership model, CHEESE-62; v5 dropped the never-used `photo_url`,
  CHEESE-82, with drift's `dropColumn`: drift_flutter bundles its own
  SQLite, so the OS version does not matter): `notes` (16 `fl_*` flavor int columns, ISO
  text dates, enums by name, a normalised `search_text` haystack, plus
  `updated_at`, `dirty` and `owner_user_id`, null = made while signed
  out), `recent_searches`, `settings` (key/value), `note_tombstones` (id +
  `deleted_at` + `owner_user_id`, kept until sync has pushed the
  deletion; only owned notes leave one), `sync_meta`
  (key/value for the sync engine; separate from `settings` because
  `SettingsRepository.save` rewrites every row).
  `app_database.g.dart` is generated and committed: after any table change
  run `dart run build_runner build --delete-conflicting-outputs` **then
  `dart format .`** (the generator's output is not format-clean and CI
  checks it). Schema bumps: raise `schemaVersion`, add a `case` to
  `_upgradeTo`; never edit a released case. The haystack stores flavor
  **labels**, so relabelling one means raising `schemaVersion` and
  `AppDatabase.searchTextVersion` together: upgrading from below it
  rebuilds every note's `search_text` after all schema steps
  (`test/data/migration_test.dart`, which starts from the **released DDL
  frozen in the test**, not from `createAll`: a subclass with a lower
  `schemaVersion` would create today's columns and make `addColumn` fail).
  The v3 step backfills `updated_at = created_at` and leaves every existing
  note dirty; it creates `note_tombstones` from **frozen v3 DDL** (a
  `createTable` would build today's columns and v4's `addColumn` would
  fail). v4 leaves existing notes unowned: the first sign-in offers to
  attach them. Enum names are what's stored and
  never change; `FlavorNote.lemon` is labelled CITRUS since CHEESE-45. `search_text.dart` holds
  `normalizeForSearch` (lower-case, diacritics folded, `[a-z0-9 ]` only),
  applied to both the stored haystack and the typed query.
- `lib/data/repositories/` — `NotesRepository` (**scoped to one `owner`**,
  CHEESE-62: an account id or null for unowned; `notesRepositoryProvider`
  passes `currentOwnerProvider`, so every stream restarts under the new
  scope when the session changes; `NotesQuery` = search +
  minRating + styleId + paging; `watchPage/watchCount/watchNote/
  watchNewest/watchAll/watchStyleCounts/watchTopStyleIds`, `newId()`;
  **`save` stamps `updatedAt` with the injectable `now`, files the row
  under `owner` and marks it dirty**, returning the stamped note; `delete`
  leaves a tombstone only for an owned note. Cross-scope calls:
  `watchUnownedCount`, `attachUnownedTo(userId)` (dirty, stamps kept),
  `removeOwned(userId)` (sign-out / deletion), `syncStamps(ids)`,
  `watchTombstoneCount`. Sync
  bookkeeping (CHEESE-58): `watchDirty/dirtyNotes`, `markClean(pushed)`
  (clears only rows whose `updated_at` still matches, so an edit during a
  push stays dirty), `applyRemote(notes)` (keeps the remote stamp, clean),
  `applyRemoteDeletions(ids)` (no tombstone), `tombstones()`,
  `clearTombstones(ids)`), `SyncMetaRepository` (`get/set/watch/clear`;
  `set(key, null)` removes), `SettingsRepository` (`watch/load/save/
  update`; `update` reads, changes and writes in one transaction, so
  overlapping writers such as the tour, sync's memberSince and the
  display name never drop each other's change, CHEESE-83),
  `RecentSearchesRepository` (cap 10). Domain types in, domain
  types out; drift row classes (`NoteRow` etc.) never leave `lib/data`.
- `lib/data/repositories/library_repository.dart` + `assets/data/
  cheese_styles.json` — the bundled read-only library (27 styles, curated
  file order, ids are stable slugs: never rename one after release; add
  new styles at the end). `LibraryRepository.load()` caches; static
  `search()` folds diacritics. The six mocked styles keep the mockup's
  example strings (asserted in `test/data/library_test.dart`, which also
  schema-validates every entry). Tim owns the prose; edit in place.
- `lib/data/forge_providers.dart` (CHEESE-59) — the backend handle:
  `scribeSupabaseConfig` (`ForgeSupabaseConfig.fromEnvironment` with
  `authRedirectUrl: scribeAuthRedirectUrl` =
  `https://tkforgeworks.com/apps/cheesy-scribe/auth/`, an Android App Link
  since CHEESE-68 (rc.9): the website's `/.well-known/assetlinks.json`
  names every certificate Play signs the package with (four, from Play
  Console → Grow → Deep links), so a Play-signed install opens the app
  for that path, and its landing page catches everyone else (TKFW-85).
  Since rc.10 the mail templates (forge-core FC-13) link to that URL with
  `?token_hash=…&type=…` instead of GoTrue's `/verify` redirect, whose 303
  body ("See Other") stayed behind as a tab in Gmail's browser on rc.3 and
  rc.9; forge_core verifies the token on arrival (`signedIn`,
  `passwordRecovery`, or `mailLinkFailed`; `createScribeRouter`'s
  `onMailLink` tells `ScribeApp` a link arrived, and `_onAuthState` greets
  the state it produces with a snackbar: `emailConfirmedMessage`,
  `resetLinkVerifiedMessage`, or `authErrorCopy` for a failed link,
  copy in `auth_copy.dart`). The trailing slash is part of the
  allow-list entry, which `{{ .RedirectTo }}` is validated against. The
  rc.2–rc.8 custom scheme `com.tkforgeworks.cheesyscribe://auth-callback`
  (the application id **minus its underscore**; rc.1 used
  `cheesy_scribe://` and GoTrue sent every mail link to the Site URL) is
  gone: GoTrue's `html/template` would rewrite it to `#ZgotmplZ` in the
  token links anyway; the test pins the manifest against the constant),
  `forgeCoreProvider`
  (`ForgeCore?`, null by default; `main()` overrides it with
  `ForgeCore.initialize` when `isConfigured`), `forgeAuthProvider` /
  `forgeAccountsProvider` (derived, null without a backend; tests override
  these two with the fakes), `backupAvailableProvider`,
  `authStateProvider` (StreamProvider over `ForgeAuth.changes`; a
  StreamProvider nobody watches reads as loading, so hold a listener in
  tests) and `sessionProvider`. The three defines (`FORGE_SUPABASE_URL`,
  `FORGE_SUPABASE_PUBLISHABLE_KEY`, `FORGE_GOOGLE_WEB_CLIENT_ID`) come
  from `--dart-define-from-file=config/dev.json` (gitignored; shape in
  `config/dev.example.json`, notes in `config/README.md`); release builds
  from `config/release.json`, which the pipeline writes from the
  `DART_DEFINES_JSON` repo secret (TKFW-84) and `build-android.sh` passes
  when present. A build without them runs local-only; CI and tests never
  have them, and initialising opens no connection until a sign-in.
- `supabase/` (CHEESE-60; `docs/supabase.md` is the runbook) — forge_core's
  migrations, functions and templates copied by `dart run
  forge_core:sync_supabase` with `forge_core.lock` (re-run when the pin
  moves; `test/supabase_drift_test.dart` fails on drift; never edit the
  copies), plus the app's own `migrations/20261018150000_cheesy_scribe_
  tables.sql`: dedicated `notes` (one row per note) and `profiles` (one row
  per user, `id = user_id`) tables in the entries-template shape with a
  constant `kind`, so `core.entries<T>(table:)` reads them. `data` =
  `TastingNote.toJson()` minus search text plus integer `schemaVersion`;
  server checks (object ≤ 64 KB, schemaVersion unless tombstone,
  `updated_at` ≤ now + 1 day), server-stamped immutable
  `created_at`/`id`/`user_id`, RLS own-row + `forge_account_active()`, DML
  grants only. `smoke/cheesy_scribe_tables.sql` proves all of it and rolls
  back. Applied to the live project through the Management API and
  recorded in `schema_migrations`. Dashboard-only settings are listed in
  the runbook; the project-scoped token cannot change them.
- `lib/data/sync/` (CHEESE-62) — `sync_payload.dart` (`noteToPayload` =
  `toJson()` + `schemaVersion` 1, `noteFromPayload` strips/migrates it),
  `sync_status.dart` (`SyncPhase` signedOut/idle/syncing/offline/error,
  `SyncStatus` with `lastSyncAt`, `pending`, `message`),
  `sync_service.dart` (`SyncService(notes: owner-scoped, meta, remote)`;
  `sync()` is single-flight and **compares before pushing**: list server
  keys since `last_sync_at` minus a 1-day `overlap` for clock skew, push
  dirty notes and tombstones only when newer than the server's copy (older
  ones are dropped and the server's version pulled), apply remote
  deletions newer than the local note, fetch remote notes newer than the
  local copy, record the high-water mark; network → `offline`, else
  `error` remembered in `sync_meta`; every remote call is wrapped in
  `_call` with a 20 s `callTimeout`, a timeout counting as network, so a
  dead connection ends as `offline` rather than spinning, CHEESE-88;
  `SyncStatus.pending` is live, dirty notes + tombstones from the
  repository streams, one per note, CHEESE-87), `sync_coordinator.dart`
  (`SyncCoordinator`: first sync on creation, resume via
  `WidgetsBindingObserver`, 3 s debounce after `watchDirty`/tombstone
  changes, retry with backoff 30 s doubling to 15 min after `error`;
  after `offline` nothing retries and edits do not schedule a sync until
  Sync now, a resume or a successful sync; it reacts to phase changes
  only, so a count-only status update never advances the backoff;
  `syncNow()` for Sync now and the sign-out flush), `sync_providers.dart`
  (`remoteNotesProvider` = `core.entries<TastingNote>(table: 'notes', kind:
  'tasting_note')`, `remoteProfileProvider` (`profiles`, kind `profile`),
  `syncServiceProvider`, `syncCoordinatorProvider` kept alive by
  `ScribeApp`, `syncStatusProvider`). `profile_payload.dart` (CHEESE-63):
  `ProfilePayload(memberSince, recentSearches)` + `schemaVersion`; the
  service reconciles the one `profiles` row (id = user id) after the
  notes on every run: recent searches follow the later side (the local
  side's stamp is the newest `searched_at`,
  `RecentSearchesRepository.entries()`/`replaceAll()`; the repository
  takes an injectable `now`), member since is the earlier date, a
  difference is pushed with the device time; `sync_meta.profile_synced_at`
  is the server stamp last reconciled. The server's `keep_newer` trigger
  enforces LWW against racing phones. `android:allowBackup="false"`: the
  account is the backup.
- `lib/data/providers.dart` — `appDatabaseProvider` (drift_flutter
  `driftDatabase(name: 'cheesy_scribe')`; tests override it), the
  repository providers, `appSettingsProvider` (StreamProvider),
  `cheeseStylesProvider` / `cheeseStyleProvider(id)` (FutureProviders).
  The shell's `displayNameProvider` and `ScribeApp`'s `themeMode` read
  from settings.
- `lib/features/account/account_screen.dart` — `AccountScreen`
  (`/account`, CHEESE-34): local profile — 72 px initial avatar, name
  (default "You"), mono `MEMBER SINCE <year> · N NOTES` (year = earliest
  note, else `AppSettings.memberSince`, which the screen stamps on first
  visit), DISPLAY NAME `ForgeBoxedField` saved on blur / Done. The drawer and
  search-bar avatar read the same `displayNameProvider`; the name stays
  local even when signed in. Beneath it (CHEESE-61): no backend →
  `AccountScreen.backupUnavailable`; signed out → `ForgeSignInPanel`
  (`signInHeading`/`signInBlurb`; Google, sign in, create, forgot) whose
  callbacks run through `_run` (busy flag, `ForgeAuthEmailSent` and
  `emailNotConfirmed` push check-email, failures show
  `authErrorCopy(error)` from `auth_copy.dart`, Tim's prose); signed in →
  `ForgeAccountSettings` with the email and linked methods and Sign out
  (`offerLocalErase: false`; CHEESE-62 sign-out = `syncNow()`, a
  `showForgeConfirmSheet` warning (`unsyncedTitle`) when something is
  still unpushed, `signOut()`, `removeOwned(userId)`, `sync_meta.clear()`;
  Delete account (CHEESE-65): `onDeleteAccount` runs inside forge_ui's
  typed-DELETE sheet (`deleteTitle`/`deleteAside`, purge "within
  minutes"), calls `ForgeAccounts.deleteAccount()` (flags for the purge,
  signs out everywhere), then `removeOwned` + `sync_meta.clear()` and the
  `deletedMessage` snackbar; a `ForgeFailed` returns `dataErrorCopy` so
  the sheet stays open). CHEESE-64 fills the rest: `username` from
  `accountProvider` (`ForgeAccounts.watchAccount`, invalidated after a
  write) saved through `setUsername` (`usernameSavedMessage`,
  `dataErrorCopy` on failure), Link Google → `linkGoogle()` through `_run`
  (copy for `identityAlreadyLinked`), Set a password →
  `/account/add-password` (`AddPasswordScreen`, a `ForgeSetPasswordScreen`
  over `setPassword()`; leaving it changes nothing, unlike the reset
  flow). The DISPLAY NAME hint gains `displayNameSignedInHint` ("lives on
  this phone; your account's username is below"). MEMBER SINCE keeps the
  earliest-tasting rule (decision 3b) rather than the account's
  `created_at`. Ownership UI (CHEESE-62): on a `signedIn`
  event with unowned notes present, `_offerAttach` shows a confirm sheet
  (`attachTitle(n)`, "Add them" / "Not now") → `attachUnownedTo`;
  declined notes stay hidden while signed in and a "Signed-out notes"
  group (`unownedRowKey`, `attachKey`) re-offers them.
  `check_email_screen.dart` — `CheckEmailScreen` (`/account/check-email?
  email=&purpose=confirm|reset`, `CheckEmailScreen.location()`), a
  `ForgeCheckEmailScreen` whose Send again calls `resendConfirmation` /
  `sendPasswordReset` and which pops itself when `signedIn` arrives.
  `set_password_screen.dart` — `SetPasswordScreen` (`/auth/set-password`),
  pushed by `ScribeApp`'s `ref.listen(authStateProvider)` on
  `passwordRecovery` (`pushReplacement` when check-email is showing, so the
  two never stack); success snackbars `savedMessage` and pops. The reset
  link is itself a sign-in (Supabase opens the recovery session on
  verification), so leaving set-password without saving signs out again
  (`PopScope` → `signOut()`, `leftMessage` snackbar; rc.3 left the user
  signed in). Forgot password for an unknown address reports success by
  Supabase design (no account enumeration); forge_ui rc.6's check-email
  reset copy is conditional ("If there is an account for …"). The manifest
  declares an `autoVerify` https intent filter for
  `tkforgeworks.com` + `pathPrefix /apps/cheesy-scribe/auth` (CHEESE-68),
  the only link filter; CI's `-debugsigned`
  and local debug builds cannot verify the App Link (their key is not in
  the statement file), so there the mail link opens the website's landing
  page, whose "Open Cheesy Scribe" intent link still reaches the app.
  forge_core consumes the link, nothing here parses it.
- `lib/features/about/about_screen.dart` — `AboutScreen` (`/about`,
  CHEESE-33): a thin wrapper over forge_ui's `ForgeAboutScreen` (layout
  and the maker line with the tinted mark live in the package; pass
  `tintMark: true`, this palette has no purple). The app supplies the
  badge, version, `AboutScreen.blurb` (TKFW voice; Tim owns the copy),
  `privacyLine`, the menu-icon `leading`, and the link callbacks:
  tkforgeworks.com and the privacy policy (`privacyUri`,
  `https://tkforgeworks.com/privacy/cheesy-scribe/`) via `url_launcher`, licences via `context.push('/licenses')`, Send feedback via
  `context.push('/feedback')` (`onSendFeedback`, forge_ui since rc.3),
  the floating `FeedbackFab` in its `floatingActionButton` slot (forge_ui
  0.2.1, FU-8, CHEESE-72), and
  Delete account (`onOpenDeleteAccount`, CHEESE-65: `/account` when signed
  in, the website form `deleteAccountUri` when signed out, hidden without
  a backend). The blurb and `privacyLine` mention the optional backup
  since 0.3.0 (Tim's copy to review). Rows are
  found in tests by the package's keys (`ForgeAboutScreen.licensesKey`,
  `feedbackKey`, …).
- `lib/features/feedback/` (CHEESE-51) — `FeedbackScreen` (`/feedback`):
  topic chips (`FeedbackTopic`), optional 1-5 `StarRating`, required
  comments (≤ 4,000), optional reply email, a "Sent with your feedback"
  card showing app version, Android version and device model
  (`feedbackDeviceProvider`, `device_info_plus`), discard sheet,
  `ForgeErrorCard` with retry on failure, snackbar + pop on success.
  Since CHEESE-72 the form always carries where it was opened from:
  `FeedbackSource` (`feedback_client.dart`; `id` is the relay's `screen`
  value, TKFW-89, ≤ 60 chars; `label` is shown), `FeedbackScreen(source:)`
  from the `/feedback?screen=<id>` query (`FeedbackScreen.location(source)`;
  missing or unknown → `other`), a fourth plain-text line on the "Sent with
  your feedback" card (`sourceLine`), `'screen'` in the payload. The way
  in is `FeedbackFab` (`feedback_fab.dart`: a `FloatingActionButton.small`,
  bordered surface, own `heroTag`, `buttonKey`) set as the
  `floatingActionButton` of every browse-only screen (note detail incl. the
  gone state, library, style detail, stats, settings, both glossary pages)
  and on About through `ForgeAboutScreen.floatingActionButton` (forge_ui
  0.2.1, FU-8; the first commit overlaid it with a `Stack`, since the
  package had no slot, and the package pads the list for it); on Home
  it sits above `ForgeFab` in one `Column` inside the slide/fade pair, so
  both hide on scroll-down (bottom sliver padding 136). Never on the note
  form, Account, the auth screens, licences or the form itself. Those
  screens' bottom scroll padding is 72 so the last card clears the button.
  `FeedbackClient` POSTs JSON to `https://tkforgeworks.com/api/feedback`,
  the relay in the TKForgeWorks_website repo (`functions/api/feedback.ts`,
  TKFW-82) that holds the Resend key and emails
  `support@tkforgeworks.com` from `feedback+cheesy-scribe@`. The JSON shape and the `cheesy-scribe` app id must match that function.
  Until 0.3.0 this was the app's only network call; since CHEESE-59/61
  the optional account (Supabase through forge_core) is the other one,
  and both are why the manifest declares `INTERNET`. `PRIVACY.md`
  (CHEESE-66) is the data inventory; the privacy policy describes both.
- `lib/features/about/licenses_screen.dart` — `LicensesScreen`
  (`/licenses`, CHEESE-41), opened from About and Settings: a wrapper
  over `ForgeLicensesScreen` (app Apache-2.0 + GitHub `sourceUri`,
  Flutter/packages, OFL fonts, all-rights-reserved brand line) with
  "View all notices" → `showLicensePage`
  (`ForgeLicensesScreen.allNoticesKey`). It takes the app bar's automatic
  back button, so it only has one when pushed. Don't trim that full list:
  the engine and packages compiled into the APK need their notices
  shipped. Flutter's generated `NOTICES` also lists dev_dependencies
  (build_runner, drift_dev, …; ~2 % of it) and there is no supported way
  to drop them. The fonts aren't in `NOTICES`, so `main()` calls
  forge_ui's `registerForgeFontLicenses()` to add them to
  `LicenseRegistry`.
- `lib/features/glossary/` (CHEESE-45) — `GlossaryScreen` (`/glossary`,
  pushed; "Tasting terms" in the drawer, a `pushes` entry like New tasting
  note) is the index: one row per `GlossarySection` (title, `summary`, term
  count) pushing `GlossarySectionScreen` (`/glossary/:section`, the enum
  `name`; unknown → "No such section"). The two routes are top-level
  siblings, not nested, so the note form's `?` (`GlossaryButton(section:)`:
  Rind field trailing, Milk and Texture card labels, `FlavorEntryCard.help`)
  pushes the section page alone and back returns straight to the form,
  which stays mounted with its draft. `glossary_terms.dart` holds all the
  copy (`glossaryTerms(section)`, exhaustive `definition` switches on the
  enums, so a new term doesn't compile without one); Tim owns the prose,
  edit in place. Keys: `GlossaryScreen.rowKey`,
  `GlossarySectionScreen.termKey`; tooltips `GlossaryButton.tooltipFor`
  ("Texture terms").
- `lib/features/settings/settings_screen.dart` — `SettingsScreen`
  (`/settings`, CHEESE-31): `ForgeSettingsGroup` cards (APPEARANCE theme +
  units segmented rows persisting via `SettingsRepository.update`;
  BACKUP (CHEESE-63): no backend → `AccountScreen.backupUnavailable`
  dimmed, signed out → `signInRowKey` "Sign in to back up your notes" →
  `/account`, signed in → `BackupStatusRow` + `accountRowKey` (email) →
  `/account`; NOTIFICATIONS reminder row disabled at 45 % until CHEESE-12;
  ABOUT: "Take the tour again" (CHEESE-49, `tourRowKey` → `/tour`), then
  "Share Cheesy Scribe" (CHEESE-71, `shareRowKey`; `share_app.dart`
  holds `shareAppUrl` = `https://tkforgeworks.com/apps/cheesy-scribe/`, the
  website's share page (TKFW-88) that sends each visitor to the right
  store, so **the app never carries a store URL**; `shareAppMessage`,
  Tim's copy; `shareAppProvider`, a `ShareText` over share_plus that
  `pumpApp(share:)` replaces in tests, failing the test on an unexpected
  call like `feedbackHttp`), then version, `showLicensePage`, link to
  `/about`). No DATA group: CSV
  export (CHEESE-32) was dropped on 2026-10-14.
  `lib/features/account/backup_status_row.dart` — `BackupStatusRow`
  (CHEESE-63; also `ForgeAccountSettings.status` under "Backup"): title
  per `SyncPhase` (`upToDate`/`changesWaiting`, `syncing`, `offline`,
  `failed`), hint copy never the server's message, `pendingLine(n)`
  whenever there are changes and no sync is running (CHEESE-87), trailing Sync now (`syncNowKey` → `coordinator.syncNow()`) or
  a spinner; `relativeTime()` ("just now", "4 minutes ago", "yesterday",
  "on Aug 3").
- `lib/features/library/` — `LibraryScreen` (`/library`, CHEESE-29):
  `ScribeSearchBar` with a controller filters the 2-col `StyleCard` grid
  inline via `LibraryRepository.search`; counts from `styleCountsProvider`.
  `StyleDetailScreen` (`/library/:styleId`): description, TYPICAL PROFILE
  (milk capsules + read-only `TextureMeter`), the user's notes for that
  style (`notesPageProvider(NotesQuery(styleId:))`), untasted state with a
  "New tasting note" CTA → `/notes/new?style=<id>` (the form's
  `initialStyleId`; preselection is not "dirty").
- `lib/features/stats/stats_screen.dart` — `StatsScreen` (`/stats`,
  CHEESE-30) derives `TastingStats.fromNotes(allNotesProvider)`: two
  `StatTile`s, `TopFlavorsCard` (≤ 6 bars, counts = notes scoring ≥ 3),
  `MilkBreakdownCard` (stacked bar in `lightSeries`/`darkSeries`, legend
  with rounded percents, `verdictLine`). Under 3 notes both charts give
  way to `StatsScreen.needMaterial`. Model rules (CHEESE-23) live on
  `TastingStats`: `hasEnoughForCharts`, `milkShares`, `dominantMilk`
  (strict lead, else null), `verdictLine`; `test/fixtures/
  stats_128_notes.json` reproduces the mockup's 128 / 4.2 / 62-22-11-5.
- `lib/features/notes/notes_home_screen.dart` — `NotesHomeScreen` for
  `/notes` (CHEESE-24): pinned search-bar header, "Your tastings" + mono
  count, chips (All · 4★ and up · top style ids from `topStyleIdsProvider`
  named via the library), `FeaturedNoteCard` (newest note, hidden while a
  filter is active, and excluded from the rows), `NoteRow`s with dividers,
  paging by growing `NotesQuery.limit`, long-press sheet Edit / Delete →
  confirm sheet, FAB slides/fades out on scroll-down. The FAB ("New
  tasting note", singular everywhere since CHEESE-49) is the one way to
  start a note: the empty state has no button of its own. Providers:
  `notesPageProvider(query)`, `notesCountProvider(query)`,
  `newestNoteProvider`, `topStyleIdsProvider`. The header's bar is
  `NotesSearchAnchor` (`notes_search.dart`, CHEESE-25): a full-screen
  `SearchAnchor` view; blank query shows recent searches
  (`recentSearchesProvider`, remove per row), typing lists `NoteRow`
  results for `NotesQuery(search:)`, result tap / submit records the
  term, "0 RESULTS" state has a Clear search button. The search haystack
  includes flavor labels scored ≥ 3 only.
- `lib/features/notes/note_form_screen.dart` — `NoteFormScreen({noteId})`
  for `/notes/new` and `/notes/:id/edit` (CHEESE-27): controllers per text
  field, picker fields (date, rind, style) use display-only controllers,
  `_build()` assembles a `TastingNote` from state and the dirty check is
  `_build() != _initial` (model equality). Save → upsert; new notes
  `pushReplacement` to `/notes/:id`, edits `pop`. `PopScope` + close X
  share the discard sheet. `note_dates.dart` `formatTastingDate` ("Aug 12,
  2026"; English only, no intl). `widgets/pickers.dart`: `showRindPicker`,
  `showStylePicker` (searchable) returning `PickResult` (cleared vs value
  vs dismissed).
- `lib/features/notes/note_detail_screen.dart` — `NoteDetailScreen`
  (CHEESE-28) streams `noteProvider(id)`; pops itself when the note is
  deleted underneath it (`ref.listen`: had data → `AsyncData(null)`);
  unknown id shows the "This note is gone" empty state with no pencil.
  Sections hide when empty (stars if unrated, NOTES, wheel). Shows the
  verdict as an italic line under the maker line (not in the mockup; the
  field otherwise never surfaces outside the featured card).
- `lib/features/notes/widgets/texture_meter.dart` — `TextureMeter`
  (Slider when `onChanged` is set, painted track + thumb when read-only)
  shared by form and detail. `PriceUnit.format(28)` → `$28/LB`.
- `lib/features/notes/widgets/` — `FlavorWheel` (+ `FlavorWheelGeometry`:
  spec-sheet SVG maths scaled to width; `hitTest` → (spoke, ring), ring 0 =
  clear; polygon animates 250 ms; `onChanged == null` = read-only),
  `FlavorList` (5 pips per row, `FlavorList.pipKey(flavor, n)` for tests),
  `FlavorEntryCard` (Wheel/List toggle, helper line; read-only card when
  `onChanged` is null). Both modes edit one `Map<FlavorNote,int>`; zeros
  are removed from the map, never stored.
- **`forge_core`** (CHEESE-59) — the shared tkforgeworks Supabase package
  (`tkforgeworks/forge-core`, git dependency pinned to `v0.1.0`, stable since 2026-10-19;
  local checkout `~/Projects/forge-core`; Jira `FC`): config, `ForgeAuth`
  (Google + email/password, linking, sign-out), `ForgeAccounts`,
  `ForgeEntriesRepository`, the Supabase SQL/functions/templates and
  `dart run forge_core:sync_supabase`. Fakes in
  `package:forge_core/testing.dart`. Same rule as forge_ui: defects are
  fixed upstream and the pin moves.
- **`forge_ui`** (CHEESE-48) — the shared tkforgeworks package
  (`tkforgeworks/forge-ui`, a git dependency pinned to an exact tag,
  `v0.2.1` since CHEESE-72 (2026-10-31; FU-8 gives `ForgeAboutScreen`
  a `floatingActionButton` slot, cut as a patch so FU-7 keeps 0.3.0;
  rc.1 was pinned the same day and the final, identical in code, the same
  evening); `v0.2.0` stable since 2026-10-19 (rc.6 since CHEESE-61; v0.2 added
  the sign-in panel and screens, check-email and set-password screens,
  typed confirm sheet, `ForgeAccountSettings`, sign-out sheet); local
  checkout `~/Projects/forge-ui`;
  Jira project `FU` since 2026-10-17, forge-core's is `FC`). It owns the theme
  builder, type, radii, the forge gradient, every component theme, the
  bundled fonts and the shared atoms. A defect in any of that is fixed in
  forge-ui and the pin moved to the tag that carries the fix, never
  patched here. Import `package:forge_ui/forge_ui.dart`.
- `lib/app/theme/scribe_theme.dart` — this app's palette only:
  `ScribeTokens` (raw colours), `ScribeTheme.light()/dark()`, which call
  `forgeTheme(colorScheme:, tokens:, extensions:)` with the hand-tuned
  schemes and `ForgeTokens`, and the `ScribeColors` extension for the four
  roles forge_ui has no slot for (`dottedLine`, `starActive`,
  `starInactive`, `wheelGrid`). Read colours through `context.colors`,
  `context.forge` (`textTertiary`, `rowDivider`, …) and `context.scribe`;
  text styles through `context.text` and `ForgeType.ui/serif/mono`.
- `lib/app/session_guard.dart` (CHEESE-65) — `SessionGuard`, built by
  `ScribeApp` with the app's `scaffoldMessengerKey` and `watch()`ed from
  its build: when `syncStatusProvider` reports `SyncPhase.accountGone`
  (the sync's first step asks `ForgeAccounts.getAccount()`; a flagged or
  purged account, or a `42501` on a write, means deleted from the website
  or another phone) it signs this phone out, removes the account's notes
  and sync state and shows `accountDeleted`; when the auth stream signs
  out on its own (refresh failed after a purge) it does the same cleanup
  with `sessionEnded`. `signOutIntentProvider` (`SignOutIntent.mark()`
  before a user-initiated sign-out or deletion, `take()` by the guard)
  keeps those quiet.
- `lib/app/widgets/` — the atoms that are this app's own: `StarRating`,
  `JournalField`, `ForgeLogoBadge`/`WedgeGlyph`; import the `widgets.dart`
  barrel. The rest of DESIGN_SPEC §5 comes from forge_ui:
  `ForgeMonoLabel`, `ForgeTagCapsule`, `ForgeStatusCapsule`,
  `ForgeBoxedField`, `ForgeFab` (needs a `label`), `ForgeSkeletonList`,
  `ForgeErrorCard`, `ForgeEmptyState`, `ForgeSettingsGroup`,
  `showForgeConfirmSheet`, `ForgeWorksMark`, and the
  `EdgeInsets.withNavBarInset(context)` extension. Android draws
  edge-to-edge and a scroll view with an explicit `padding` drops the
  MediaQuery inset, so every bottom-reaching scroll padding uses
  `withNavBarInset` (CHEESE-44).
- `assets/brand/` (CHEESE-18; all rights reserved via `NOTICE`, not
  bundled): `wedge.svg`, `tkforgeworks-mark.svg` (verbatim from the parent
  design system), `launcher/*.png` (512² adaptive foreground / monochrome /
  legacy sources) and a README with the regenerate recipe: `flutter test
  tool/brand/render_launcher_sources_test.dart` renders the PNGs from the
  app's own painters (note flutter_launcher_icons adds a 16 % inset, so the
  66 dp safe zone is 90 % of the source canvas), then `dart run
  flutter_launcher_icons` (config in `pubspec.yaml`; background `#FAF6EE`)
  rewrites `android/app/src/main/res/mipmap-*`, `drawable-*dpi/
  ic_launcher_*`, `mipmap-anydpi-v26/ic_launcher.xml` and `values/
  colors.xml`. Launch (splash) background is cream / charcoal at night
  (`drawable-v21` + `drawable-night-v21/launch_background.xml`).
- Tests: `test/support.dart` — `wrap()` (themed MaterialApp for atoms),
  `openTestDatabase()` (in-memory drift, closed on teardown), `pumpApp()`
  (real app on an in-memory DB, optional seeded `AppSettings`, mocked
  package info (`version:`, default `0.1.0`), the first-use tour marked
  seen unless `tourSeen: false` (merged into what is stored, so a
  re-launch on the same DB keeps the test's settings), `testDevice` for the feedback form, and `feedbackHttp:` a
  `MockClient` for the relay; without one any network call fails the
  test; `auth:` / `accounts:` / `remote:` a `FakeForgeAuth` /
  `FakeForgeAccounts` / `FakeForgeEntriesRepository<TastingNote>`, fresh
  signed-out ones by default, and `backup: false` for a build with no
  backend; a pre-signed-in test should use `FakeForgeAuth(initial:)` with
  event `initial`, since a `signedIn` event triggers the attach offer;
  `settingsRepository:` swaps in a slow or failing `SettingsRepository`
  subclass, CHEESE-83) and
  **`testApp()`**, which must replace `testWidgets` for
  any test that calls `pumpApp`: it unmounts the tree and pumps 1 ms so
  drift's stream-cancel timer fires before flutter_test's pending-timer
  check (otherwise the test fails and `db.close()` hangs the runner).
  Repository tests use plain `test()` against `openTestDatabase()`.
  `systemBack(tester)` sends the engine's `popRoute` (the Android back
  button), unlike `tester.pageBack()`, which taps the app-bar arrow.
  **Inside a widget-test body, every direct DB call goes through
  `onDb(tester, () => …)`** (`tester.runAsync`): a drift stream read such
  as `.first` on the fake clock leaves state that makes `db.close()` hang
  at teardown (symptom: the test "did not complete" and the per-test
  timeout never fires because `pumpAndSettle`/the binding spin). `pumpApp`
  pre-loads the cheese library on the real loop and overrides
  `libraryRepositoryProvider`; `LibraryRepository.load()` answers from
  memory once loaded so providers resolve under `pumpAndSettle`. Form tests
  set a tall viewport (`tallScreen`) so the whole `ListView` is built.
- `tool/visual/render_screens_test.dart` (CHEESE-48) — renders every
  screen of the real app, seeded, in light and dark, to PNG with the real
  fonts (168 files as of 0.3.0; not part of `flutter test`): `RENDER_OUT=<dir> flutter
  test --concurrency=4 tool/visual/render_screens_test.dart`, default
  `tool/visual/out/` (gitignored). Runs are deterministic within a day
  (the new-note form defaults to today's date, so it and the rind dialog
  over it differ between days), so render before and after a change and
  compare with ImageMagick `compare -metric
  AE`: zero means pixel-identical. Use it for any change meant to leave
  the look alone, and add a scene when a screen is added.
- `tool/visual/build_tour_assets.sh` (CHEESE-49) — rebuilds the tour's
  pictures: `render_tour_test.dart` drives the real app through the demo
  notebook in `tour_demo.dart` ("Chuck", 18 tastings, Brie de Meaux
  featured; no debug banner; package info reports `tourAppVersion`) and
  measures each slide's highlight from the widgets themselves;
  ImageMagick converts the 40 PNGs to 720×1600 WebP in `assets/tour/`
  (~1.6 MB) and `write_tour_highlights.dart` regenerates
  `lib/features/tour/tour_highlights.dart` (never edit it by hand). Re-run
  it after any change to a screen the tour shows; `test/features/tour/`
  fails if a slide's picture or highlight is missing or left over.
- `tool/screenshots/store_screenshots_test.dart` (CHEESE-85) — the Play
  Store phone screenshots, rendered with `golden_screenshot` (dev
  dependency, with `image` for the RGB encode) from the real app seeded
  with the tour notebook (`tour_demo.dart`; signed in through the fakes
  for the backup shot): seven 1080×1920 RGB PNGs, full-bleed Android
  frame with a clean status bar, in `metadata/en-US/images/
  phoneScreenshots/` (committed). Not run by CI (it lives outside
  `test/`); regenerate with `flutter test --concurrency=4 --no-pub
  --update-goldens tool/screenshots/` and re-run without the flag to
  compare. Captions, backgrounds and the feature graphic are added in
  Figma (CHEESE-70); the iPhone sizes for CHEESE-80 are one more
  `ScreenshotDevice` in `_devices`. The feedback FAB shows on screens
  that embed it.

Local toolchain (Tim's machine): Flutter 3.47.5 (Dart 3.13.4; the same
version CI and release builds pin since CHEESE-54) through FVM at
`~/fvm/versions/3.47.5` (`.fvmrc`). `~/flutter` no longer exists, and the
`flutter` on PATH is `~/fvm/default` (stable, 3.47.8 as of 2026-12-06), so
agent shells must `export PATH="$HOME/fvm/versions/3.47.5/bin:$PATH"`
first, and a Codex worker needs `--add-dir ~/fvm/versions/3.47.5` or
Flutter's cache writes stop at an approval prompt. Android SDK 37
in `~/Android/Sdk`; Java 25 (system Corretto, and Android Studio's bundled
JBR runs Gradle). One AVD, `Medium_Phone` (API 37, Play Store image,
1080×2400 @ 420 dpi), whose config says GPU `auto`: always pass the
software-GPU flag (hardware GL segfaulted on this box). From an agent
shell, launch detached with `nohup ~/Android/Sdk/emulator/emulator -avd
Medium_Phone -gpu swiftshader_indirect -no-boot-anim -no-audio &` and poll
`adb shell getprop sys.boot_completed` (~2 min cold, ~30 s warm). The
running process is `qemu-system-x86_64 -avd Medium_Phone …`, so a liveness
check must match `"[q]emu-system.*Medium_Phone"`, not `emulator -avd`.
Stop it with `adb emu kill`. Since 2026-10-03 its QEMU process has
segfaulted (`coredumpctl`) within a minute or so once the app runs page
transitions under SwiftShader, and a crash rolls back to the boot snapshot
(installs are lost; `-no-snapshot` cold-boots). Use widget-test frame
renders for motion and Tim's phone for the device pass. `flutter emulators --launch` never returns.
Emulator screenshots look soft from display scaling; that is not an app
bug. Emulation is slow on this hardware — prefer widget-test PNG renders
for routine visual checks and the emulator for confirmation. **Run tests
with `flutter test --concurrency=4` on this machine**: the default (one
runner per core, 20) peaks at 4.4 GB against 2.3 GB, and on 2026-10-13
that pushed RAM and the 4 GB zram swap past 90 %, so `systemd-oomd`
killed the whole desktop session. **Never run
a Gradle build and the emulator at the same time** (15 GB box; both get
OOM-killed): build, `pkill -f "[G]radleDaemon"`, then launch. Release
APKs are debug-signed until the CHEESE-38 keystore exists, so
`flutter build apk --release` (~100 s, ~63 MB) is installable; copies
live in `~/cheesy-scribe-builds/`. Drive the emulator with
`adb shell input tap/text/swipe` (1080×2400 px) and
`adb exec-out screencap -p`; `adb shell uiautomator dump` exposes Flutter
text as `content-desc`, handy for finding rows. Bracket `pkill -f`
patterns (`"[q]emu-system"`) or the shell kills itself.

| Task | Command |
|---|---|
| Install | `flutter pub get` |
| Format | `dart format --output=none --set-exit-if-changed .` |
| Analyze | `flutter analyze` |
| Test | `flutter test` |
| Build | `scripts/release/build-android.sh` (→ `release/cheesy-scribe-<v>-android.apk` + `.aab`; `ANDROID_SIGNING=debug` for a debug-signed dry run) |

CI is `ci-flutter.yml`. Releases: `.github/workflows/release.yml` calls the
org `release-flutter.yml` (`build-windows: false`, `java-version: '21'`,
`ticket-prefix: CHEESE`) on every push to `main` / `v*/main`; it self-gates
on the pubspec version (RC on the release branch → prerelease; stable on
`main` → release; else no-op) and creates the tag when it publishes. Bumps
only via `scripts/release/bump-version.sh <rc|final>` (vendored from the
org, unchanged). `scripts/release/new-android-keystore.sh` makes the
upload keystore + `key.properties` once (both gitignored, 1Password). **Signing
is live (2026-09-12):** Tim created the keystore with the script and set
`ANDROID_KEYSTORE_BASE64` / `ANDROID_KEYSTORE_PASSWORD` / `ANDROID_KEY_ALIAS`;
`v0.1.0-rc.2` and rc.3 are keystore-signed (rc.2 still carried the
`optional` line, which is moot once the secrets exist). rc.1 was a
keystore-less dry run via `android-signing: optional` (an input added to
the org workflow for that): CI builds the debug-signed fallback, named
`-debugsigned`, with a **per-runner throwaway debug key**, so such an APK
never installs over another build (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`).
Repo
variable `JIRA_BASE_URL` is set for release-notes linking. **Play upload
(CHEESE-42):** `release.yml`'s second job, `play-store`, calls the org
`release-play-store.yml` once `release` reports `released == 'true'`: it
uploads the release's AAB and rolls it out (What's new = the release-note
bullets, links stripped, ≤ 500 chars). Track (CHEESE-52, org TKFW-118):
RCs to internal, stable releases to the repo variable `PLAY_STABLE_TRACK`
(internal / alpha / beta, unset = internal; Tim sets `alpha` before the
1.0.0 final); the org workflow refuses anything else. Production is only
reached through `.github/workflows/promote.yml`, a `workflow_dispatch`
caller of the org `promote-play-track.yml` that moves a build already on
Play to another track (same versionCode; dry run by default; production
needs `user-fraction` and `confirm: com.tkforgeworks.cheesy_scribe`; with
managed publishing on, CHEESE-46, the commit is staged for review). Keyless auth via
Workload Identity Federation (the Cheesy Scribe Google Cloud project, repo
variables `GCP_WORKLOAD_IDENTITY_PROVIDER` + `PLAY_SERVICE_ACCOUNT`; key
creation is blocked by org policy, so no JSON key). A failed upload leaves
the GitHub release in place; re-run just that job. **Discord announcement
(CHEESE-86):** a third job, `announce`, runs beside `play-store` on the same
`released == 'true'` gate and calls the org `announce-release.yml` (TKFW-101)
with the tag and `product-name: Cheesy Scribe`, so every release, RC
included, posts its notes to the Cheesy Scribe Discord channel. The
channel's webhook is the `DISCORD_RELEASE_WEBHOOK_URL` repo secret (1Password;
runbook in the org README, "Release announcements (Discord)"), passed
explicitly, not by `secrets: inherit`. A failed post turns the run red but
leaves the release and the Play upload alone; re-run just `announce`. `dart format` does not honour
`analysis_options.yaml` excludes, so the handoff's remaining reference Dart
file is `docs/design_handoff_cheesy_scribe/lib/theme.dart.txt` (models.dart
was adopted and deleted in CHEESE-20; theme.dart.txt can go once nothing
else refers to it).

## Repo & process conventions (org standard)

- Branching (`tkforgeworks/.github/docs/branching-and-release.md`): `main` is
  the released state; work accumulates on the current release branch
  `vX.Y.Z/main` (currently **`v1.0.0/main`**, cut from `main` after the
  v0.4.0 release PR, #88, CHEESE-90); topic branches PR **into the release branch**,
  never into `main`; the release branch reaches `main` via a release PR.
  The release branch does not start on the new version: the first
  `bump-version.sh rc` takes it from the branch name.
- Branch names: `v1.0.0/CHEESE-N-short-topic`, cut from and PR'd into
  `v1.0.0/main`. GitHub deletes the remote branch when its PR merges (repo
  setting `delete_branch_on_merge`, on since 2026-10-12; it is a repository
  setting, not a ruleset rule). A branch whose PR was closed unmerged is
  still deleted by hand, as is the local copy. The exception is a release
  PR's head: the `release-branches` ruleset blocks its deletion, so a
  finished `vX.Y.Z/main` stays until it is removed with the ruleset-toggle
  runbook in the org `branch-protection-ruleset.md` (disable, delete,
  re-enable at once, verify).
- **Two repository rulesets** (`tkforgeworks/.github/docs/branch-protection-ruleset.md`):
  - `main` (ruleset id 20916528): PR-only (0 approvals, self-merge allowed),
    no force-push or deletion, **no bypass actors** (not even admins).
    **Required check `ci / ci`** (strict: branch must be up to date with
    `main`), added 2026-09-06 (CHEESE-16) after the check first reported on
    PR #6. To change it, `PUT` (not `PATCH`, which 404s) the ruleset with the
    full body; the context must match the job name as shown in the Actions
    run.
  - `release-branches` (ruleset id 22367582, applied 2026-09-05): matches
    `refs/heads/v*/main`; deletion + non-fast-forward only. Deliberately no
    PR rule and no required check, because the release bump scripts push
    directly to the release branch.
  - Rulesets are edited with `gh api`; verify with
    `gh api repos/tkforgeworks/cheesy-scribe/rules/branches/<branch>`.
- CI: `.github/workflows/ci.yml` consumes
  `tkforgeworks/.github/.github/workflows/ci-flutter.yml@main`
  (`flutter-version: '3.47.5'`, as does `release.yml` and the repo's
  `.fvmrc` for FVM checkouts; it matches the local
  toolchain and forge-ui's CI, whose goldens are pinned to it, so move all
  of them together. `environment.sdk` stays `^3.13.2`: nothing needs a newer
  floor, and a lower floor costs nothing) with the canonical envelope — `push` on every
  branch but `main`, `pull_request` into `main` and `'v*/main'`. Contract from
  the repo root: `dart format --output=none --set-exit-if-changed .`,
  `flutter analyze`, `flutter test`. Don't hand-roll steps that belong in the
  shared workflow.
- **Commit subjects are the changelog.** `CHEESE-N: Imperative summary`; bug
  fixes `CHEESE-N: Fix ...`. Release notes are generated from subjects
  (`release-notes.yml`, `ticket-prefix: CHEESE`).
- Jira project **Cheesy Scribe**, key **`CHEESE`**
  (`https://tkforgeworks.atlassian.net/browse/CHEESE`). Move a ticket to
  *In Progress* when its branch opens. **Never close a ticket unless asked** —
  comment "Actions taken" + commit hash and leave it for the human to verify.
- Releases: **never hand-edit the version or push tags.** The pipeline is
  the org `release-flutter.yml` (see "Stack & commands"); RCs are cut with
  `scripts/release/bump-version.sh rc` on the release branch.
- License: **Apache-2.0** (`LICENSE` is the verbatim Apache text — never edit
  it). Image assets (`.svg`/`.png`/etc.) are **all rights reserved** via
  `NOTICE`. Manifest `license` field (if the toolchain has one) must say
  `Apache-2.0`. Standard: `tkforgeworks/.github/docs/licensing.md`.
- `.claude/settings.json` has a PreToolUse hook that reminds you to review
  this file before any `git commit` — update it as the last step of closing
  any ticket that changed conventions, architecture, or status.

## Architecture decisions (locked)

Decided 2026-09-05 during CHEESE-1; reasoning in `docs/CHEESE-1-decomposition.md` §3.

- **Flutter / Material 3, Android only, signed APK** on GitHub Releases; Play
  Store readiness is a separate epic (CHEESE-10). Every release also
  publishes the signed AAB for the Play Console (CHEESE-35). Because the app is
  mobile-only by intent and the handoff is Flutter-shaped.
- **Local-first v0.1.0: no login, no backend.** Notes in SQLite (`drift`) on
  the device; app opens on `/notes`. Auth, cloud backup, delete-account are
  deferred (CHEESE-11) because the handoff names no backend and identity adds
  a project's worth of scope. The one exception (CHEESE-51, 2026-10-14): the
  feedback form posts what the user writes, on Send only, to the website's
  relay.
- **0.3.0 account and sync** (Tim, 2026-10-17, CHEESE-57; spec revised in
  forge-core FC-1, the canonical copy at
  `forge-core/docs/forge-ui_forge-core_Shared_Flutter_Packages_Spec.md`):
  Supabase through **`forge_core`** (git dependency like forge_ui), on a Pro
  org, us-east-1; Tim created the project. **Google and email/password**
  sign-in (confirmation required, forgot-password, Resend as Supabase SMTP,
  Google + email linking); Apple waits for an iOS app. **Sign-in stays
  optional**, reached from Account, and only turns on backup. Sync is
  app-side: last-write-wins per note with tombstones as a manifest diff,
  needing schema v3 first (`updated_at`, `dirty`, a tombstones table, a
  `sync_meta` table — not `settings`, whose save rewrites every row). Note
  ids are already UUID v4 and become the server `entries.id`. In-app
  deletion types DELETE; sign-out and deletion keep local notes with an
  "also erase this phone" option; the web deletion form is a website Pages
  Function at `/privacy/cheesy-scribe/delete-account/`. Sign-in and
  deletion ship in the same build (Play). **Revised 2026-10-18 (CHEESE-62):
  the ownership model replaces "keep local notes + erase option".** Every
  note has an owner (an account, or nobody for notes made while signed
  out); the notebook shows one owner at a time. Sign-out pushes what it
  can, warns if that failed, removes the account's notes from the phone
  (the server keeps them) and leaves the signed-out notes. Sign-in
  downloads the account's notes and offers to attach the signed-out ones;
  declined ones stay hidden while signed in and are re-offered from
  Account. Deletion has the same local effect plus the server purge.
  Schema decisions (CHEESE-60): payload = `toJson()` + integer
  `schemaVersion`; dedicated `notes` + `profiles` tables; last write wins
  per whole note on device stamps with a 1-day listing overlap; Android OS
  backup off; everything but theme and units syncs (display name via
  `accounts.username`, memberSince + recent searches in `profiles`, still
  to build). Supabase URL, publishable key and
  Google web client ID arrive as `--dart-define`s (release-pipeline input,
  gitignored local define file), never committed; CI's `-debugsigned`
  builds can never sign in (no OAuth client for their key). Theme and units
  stay per device; the display name is not prefilled and is stored as
  `accounts.username` once entered. forge-ui builds the sign-in and account
  screens first (v0.2), high-reuse screens are shared-first now.
- **State: `flutter_riverpod` 3 without codegen; routing `go_router` with a
  `ShellRoute` for the four top-level destinations.** lazy-sleeper-app
  precedent.
- **Models: the handoff's plain classes**, amended: nullable `verdict` (one-line
  quote for the featured card), `price` + `priceUnit` replacing `pricePerLb`
  (no offline currency conversion), `attributeOther`, rating 0 = unrated,
  `tastedAt` date-only + `createdAt` tiebreak, `UserProfile` dropped in
  favour of `AppSettings.displayName` (CHEESE-20, 2026-09-11). No freezed.
- **STYLE picker on the note form** sets `cheeseStyleId`; the library's
  "N TASTED", style-detail notes and Home style chips depend on it.
- **Cheese library is a bundled JSON asset** (~25–35 styles drafted by Claude,
  reviewed by Tim). Read-only reference data, no DB table.
- **Fonts bundled as static instances**, since CHEESE-48 by forge_ui
  rather than this repo (families resolve as `packages/forge_ui/Poppins`
  and so on; the files are byte-identical to the ones this repo carried):
  Poppins 400/500/600/700, Source Serif 4 400/600 + italics, JetBrains
  Mono 400/500, all OFL. Static rather than variable so `FontWeight`
  selects the face directly (lazy-sleeper-app went variable +
  `FontVariation`; this repo does not). Icons via the `heroicons` package.
- **The look comes from forge_ui, pinned to an exact tag** (CHEESE-48,
  2026-10-13). The app keeps its palette and the widgets only it has;
  shared code is changed upstream and released, then the pin moves.
- **Weekly reminder deferred** (CHEESE-12), past 1.0.0 since 2026-10-28;
  Settings row shown disabled.
- **Photos scrapped** (Tim, 2026-10-28): `TastingNote.photoUrl` was
  modelled in the handoff but never got a picker or a view, and the
  feature is out of scope for good, not deferred. CHEESE-82 removed the
  field, column (schema v5) and schema entry; `fromJson` ignores the key
  from older server rows. Store copy and screenshots must never
  mention photos or CSV export (the latter dropped 2026-10-14).
- **Portrait-only phone UI**; English only.
- Tests are behaviour-level widget tests with an in-memory drift DB.
- **Riverpod 3 does not export `Override`**, so helpers cannot take a
  `List<Override>`; seed state through the DB instead (`pumpApp(settings:)`).

## Current status

- 2026-09-05: `v0.1.0/main` cut. LICENSE + NOTICE merged in. Both org
  rulesets applied (CHEESE-2). Design handoff decomposed (CHEESE-1): plan in
  `docs/CHEESE-1-decomposition.md`, epics CHEESE-3..12 with tasks in Jira.
  No CI, no app code.
- 2026-09-06: toolchain verified (CHEESE-13), Android-only Flutter scaffold
  (CHEESE-14), org template files (CHEESE-15), CI + required `ci / ci` check
  on `main` (CHEESE-16), theme + bundled fonts + shared atoms (CHEESE-17).
- 2026-09-11: app shell — go_router ShellRoute + drawer + placeholder
  screens, riverpod and package_info_plus added (CHEESE-19). Domain models + maintained JSON schemas
  (CHEESE-20). Drift DB + repositories + providers, settings wired into
  the shell (CHEESE-21). Bundled cheese library + loader (CHEESE-22).
  Flavor wheel / list / entry card (CHEESE-26). Note form, new + edit
  (CHEESE-27). Note detail (CHEESE-28). Home list (CHEESE-24). All of
  #8–#16 merged into `v0.1.0/main` the same day and the tickets closed;
  the end-to-end goal (enter a note, view it) was confirmed on the
  Pixel_8 emulator and on Tim's Pixel 10 Pro Fold via a debug-signed
  release APK. Stacked-PR lesson: retarget dependents with the REST API
  (`gh api -X PATCH …/pulls/N -f base=…`) before deleting a merged base
  branch, or GitHub closes them; `gh pr edit --base` is broken by a
  GraphQL deprecation. Search view (CHEESE-25, merged) and library grid +
  style detail (CHEESE-29, merged). Stats + fixtures
  (CHEESE-30 + 23). Settings (31), About (33), Account (34) — all merged;
  every route is real now. Brand assets (CHEESE-18): wedge + TKFW mark
  SVGs, adaptive launcher icon, About mark, cream launch background.
- 2026-09-12: CSV export (CHEESE-32) deferred out of v0.1.0 by Tim. Release
  pipeline wired (CHEESE-38) in keystore-less dry-run mode; org
  `release-flutter.yml` gained the `android-signing` input for it (org PR
  #10). `v0.1.0-rc.1` cut the same night (CHEESE-39, `60e8fab`, run
  34674193787): tag created server-side, notes generated with Jira links,
  debug-signed APK published and verified on the Pixel_8 emulator. Tim then
  made the keystore, set the secrets and cut rc.2 and rc.3 (both
  keystore-signed; rc.3 also dropped the `optional` line). rc.3 was
  installed on his phone after one uninstall. Next:
  Tim's device pass on rc.3 → CHEESE-40 close-out.
- 2026-09-26: Play Console developer account confirmed and the app record
  created (CHEESE-36 underway, Tim). CHEESE-35: `build-android.sh` also
  builds the AAB; org `release-flutter.yml` uploads/publishes `release/*.aab`
  (org PR). Privacy policy hosted on the website
  (`TKForgeWorks_website` `content/privacy/cheesy-scribe.md` →
  `https://tkforgeworks.com/privacy/cheesy-scribe/`, the URL for the Play
  Console field) and linked from About. Flutter 3.47.2 defaults to
  targetSdk 36 / minSdk 24, which meets Play's API 36 requirement. First
  AAB to Play arrives with the next RC. Later that day: rc.4 carried the
  first AAB; Play Console internal testing is live and installs on Tim's
  test phone (CHEESE-36), listing assets are in the Console (CHEESE-37);
  35/36/37 and epics 5–8 + 10 closed (3 and 4 left for Tim). CSV
  export (CHEESE-32) is an orphan task now, no epic or fix version.
  Testers are on rc.4.
- 2026-09-27 to 2026-10-08: rc.5 (CHEESE-41 licences summary, CHEESE-42 Play
  upload job), rc.6 (CHEESE-43 page transitions, CHEESE-44 nav-bar inset),
  rc.7 (CHEESE-47 Account/About in the shell + system back).
- 2026-10-12: **v0.1.0 released** (CHEESE-40). `bump-version.sh final` →
  `0.1.0+9` (`e326eb7`), release PR #34 merged into `main` (`ff34cc6`), the
  first stable release through the pipeline (run 38333242641: GitHub
  release with APK + AAB, Play internal upload); same code as rc.7. The
  generated notes read "No notable changes": with no earlier stable tag the
  org generator diffed against rc.7. The release body was corrected by hand
  and the generator fixed in org PR #18; Play's "What's new" for build 9
  is the upload job's fallback, "Bug fixes and improvements."
  `v0.2.0/main` cut from `main`. `v0.1.0/main` was deleted the same day:
  the `release-branches` ruleset blocks deletion and has no bypass, so it
  was disabled, the branch deleted, and the ruleset re-enabled at once (the
  runbook is in the org `branch-protection-ruleset.md`). That rule also
  stops the release PR's head being auto-deleted on merge (seen with the
  0.2.0 release PR). Scope agreed the same day. **0.2.0** (the closed-testing release): CHEESE-45 glossary of tasting
  terms, CHEESE-32 CSV export (pulled forward from 1.0.0; dropped
  2026-10-14, placeholder removed in CHEESE-55), CHEESE-51 "Send
  feedback" link in About, CHEESE-48 forge_ui adoption, CHEESE-50 opening
  the Play closed testing track (Console work; promoted from internal by
  hand), CHEESE-53 the Dependabot updates in one bundled change plus a pub
  `groups` entry, done last before the final bump (Dependabot PRs target
  `main` and are never merged there directly). **1.0.0** (the public store release): CHEESE-46 production track,
  CHEESE-49 guided first-use tour, CHEESE-52 choosing the Play track from
  the pipeline, CHEESE-11 account + sync, CHEESE-12 weekly reminder
  (CHEESE-11 moved to its own 0.3.0 on 2026-10-16).
- 2026-10-13: forge_ui adopted (CHEESE-48): theme, fonts, shared atoms,
  About and licences now come from `forge_ui`; 26 files and
  `assets/fonts/` deleted. Pinned to `v0.1.0-rc.2`: rc.1 required Dart
  `^3.13.4`, which CI's Flutter 3.47.2 (Dart 3.13.2) could not resolve and
  the local 3.47.5 could, so a green local run does not prove `pub get`
  works in CI. forge-ui lowered its floor (forge-ui PR #9); moving this
  repo's own Flutter pin is CHEESE-54. Checked with `tool/visual` renders against the
  pre-adoption build, 94 per run: 90 pixel-identical, 4 intended (the date
  picker's headline is now Poppins instead of the platform font, and
  Flutter's licence page gets the Heroicons back arrow). `v0.2.0-rc.1`
  shipped it; Tim's device pass on rc.1 found it matching (2026-10-14).
- 2026-10-14: CHEESE-51 rescoped by Tim from a mailto link to an in-app
  form that submits itself. forge-ui PR #10 added
  `ForgeAboutScreen.onSendFeedback` (released as `v0.1.0-rc.3`); TKFW-82 adds the website relay (PR #26, Resend key in the Pages
  secret `RESEND_API_KEY`, WAF rate limit 3 per 10 s per IP on
  `/api/feedback`) and the privacy-policy update (PR #27, a draft to merge
  when the RC with the form is cut). Preview deploys sit behind
  Cloudflare Access, so the relay is tested from a logged-in browser.
  The Play Data safety form must be updated in the Console before that RC
  reaches testers.
- 2026-10-14: CHEESE-45 glossary. Tim reviewed the terms first: no change
  to the set of flavors, textures, rinds or milks; LEMON relabelled CITRUS
  (search text rebuilt by the v2 migration); CRUMBLY / CRYSTALLINE stay on
  the wheel and are defined as textures; STINKY stays informal (definition
  says pungent); ROBUST = savory with richness and depth; GRASSY = the farm
  and barnyard, HERBAL = its more floral cousin. Claude drafted the copy in
  Tim's voice; Tim kept it. Shipped in rc.3 as one long page; after the
  device pass Tim asked for an index plus a page per section, with the
  form's `?` going straight to its section (PR #45, rc.4); Tim passed it
  on rc.4.
- 2026-10-14: CSV export (CHEESE-32) dropped by Tim in favour of
  account-based cloud backup (CHEESE-11); it may return only if a web or
  desktop app is spun off. CHEESE-55 removes the Settings placeholder.
- 2026-10-16: Flutter pin moved 3.47.2 → 3.47.5 in CI and release
  (CHEESE-54; Tim chose 3.47.5 over the newer 3.47.7 so local, CI and
  forge-ui stay on one version). Local renders were already on 3.47.5, so
  the first build on the new engine to check is the next RC on a device.
- 2026-10-16: Dependabot's five pub PRs (#35–39, against `main`) taken
  as one change on `v0.2.0/main` (CHEESE-53): build_runner 2.16.2, drift
  2.35.2, drift_dev 2.35.1, url_launcher 6.3.3, go_router 18.1.0 (one minor
  past the PR's 18.0.2). Regenerated drift code was identical; renders
  pixel-identical. `.github/dependabot.yml`'s pub block now has a
  `pub-minor-patch` group, effective once it reaches `main` with the 0.2.0
  release PR. Future Dependabot PRs still target `main` and are handled
  the same way: bundled on the release branch, never merged into `main`.
- 2026-10-14: forge_ui `v0.1.0` released (forge-ui PRs #11 status, #12
  release; the package code is identical to rc.3) and re-pinned here under
  CHEESE-48. No RC was cut for the re-pin; it ships with the next one.
- 2026-10-16: rc.5 (CHEESE-53, 54, 55 and the forge_ui re-pin) passed
  Tim's device pass; the Play Data safety form was updated for the
  feedback form and sent for review. **v0.2.0 released**:
  `bump-version.sh final` → `0.2.0+15` (`8c2a531`), release PR #50 merged
  into `main` (`dd39d21`), run 38987356589 (GitHub release with APK + AAB,
  Play internal upload); same code as rc.5. The notes diffed against
  v0.1.0 as intended (org PR #18). Dependabot's grouping took effect at
  once: one grouped PR, #51 (package_info_plus 10.2.2), against `main`,
  left open and bundled on the release branch before the 0.3.0 final, as
  CHEESE-53 did. Old branches cleared with the runbook: here
  `v0.2.0/main`; in forge-ui `v0.0.1/main`, `v0.1.0/main` and six merged
  `v0.1.0/*` topic branches (forge-ui now has only `main`).
- 2026-10-16: **0.3.0 split out** by Tim: account and cloud sync
  (CHEESE-11) is big enough to test on the closed track by itself before
  the store release, so it is the whole of 0.3.0. 1.0.0 keeps CHEESE-46,
  49, 52 and 12. `v0.3.0/main` cut from `main` at `dd39d21` (CHEESE-56).
  CHEESE-50 (closed track) is still Tim's to open.
- 2026-10-17: **0.3.0 plan settled** (CHEESE-57). Tim answered the ten
  decisions (recorded as a comment there; summary under "Architecture
  decisions"). Jira projects `FC` (forge-core) and `FU` (forge-ui) created.
  Spec revised in forge-core FC-1 (PR #7 into its `v0.1.0/main`), forge-ui's
  copy replaced by a pointer in FU-1 (PR #13; `v0.2.0/main` cut there).
  CHEESE-11 retitled "Account and cloud sync (0.3.0)" with the agreed scope.
  Tickets created 2026-10-18 (CHEESE-57 comment has the map and order):
  FC-2..12, FU-2..6, CHEESE-58..67 under CHEESE-11, TKFW-83 (website
  deletion page) and TKFW-84 (`release-flutter.yml` dart-define input).
  Tim authorised merging own PRs once CI passes, except any cheesy-scribe
  PR that preps an RC.
- 2026-10-18: schema v3 sync bookkeeping (CHEESE-58): `updated_at` +
  `dirty` on notes, `note_tombstones`, `sync_meta`, the repository's sync
  calls, `TastingNote.updatedAt`; migration test rebuilt on frozen released
  DDL. Renders pixel-identical. The sync engine (CHEESE-62) builds on it
  once forge-core FC-8 exists.
- 2026-10-18: forge-core v0.1.0 (rc.10) and forge-ui v0.2.0 (rc.5) complete
  (FC-1..12, FU-1..6); the Supabase project has the forge migrations,
  three Edge Functions, cron jobs, Vault entries and function secrets, and
  purge, web deletion and the Resend deletion mail are verified live.
  CHEESE-59 adopted both pins and the define plumbing
  (`lib/data/forge_providers.dart`, `config/`, `build-android.sh`;
  TKFW-84 adds the `DART_DEFINES_JSON` secret to the org workflow). Tim
  chose to wire sign-in (CHEESE-61: the Account page's signed-out and
  signed-in states, check-email and set-password, the auth-callback intent
  filter, plain Sign out) next and to discuss the `entries` schema
  (CHEESE-60) before any sync work. Sign-in has not yet run on a device:
  the first real Google and email round trip needs `config/dev.json`
  (values from Tim) and a debug build on his phone, whose debug SHA-1 has
  an Android OAuth client. CHEESE-65 (deletion) must ship in the same RC
  as sign-in before any tester build.
- 2026-10-18 (later): rc.1 → rc.4 device passes with Tim fixed three
  sign-in issues in turn: the redirect scheme (underscore; CHEESE-61,
  forge-core rc.11 asserts), the deep link reaching go_router as a route
  (top-level `redirect`), and set-password leaving the user signed in when
  abandoned (sign out on leave; forge-ui rc.6 made the reset copy
  conditional, Tim chose no email-existence check). App Links for the mail
  redirect are CHEESE-68 + TKFW-85, later in 0.3.0. Schema decided
  question by question (CHEESE-60 comment) and the `notes` + `profiles`
  tables applied live. CHEESE-62: Tim replaced the "keep local notes"
  decision with the ownership model (schema v4, scoped repository, attach
  offer, sign-out removal) and the sync engine shipped with it (compare-
  before-push LWW, coordinator, server `keep_newer` trigger as migration
  20261018160000). rc.5 passed Tim's multi-account and attach checks.
  CHEESE-63 added the profile row sync and the backup status row in
  Settings and Account with Sync now. CHEESE-64 the username, Link
  Google and Set a password rows (its PR #63 was merged with CI red by a
  chained merge command; #64 fixed the test, and merges now gate on the
  check state). CHEESE-65 the typed-DELETE account deletion and About's Delete account
  row. CHEESE-66 added `PRIVACY.md` (the inventory with the store
  checklist; the Console items are Tim's) while TKFW-83 (website deletion
  page + policy) ran in parallel.
- 2026-10-18 (night): rc.5–rc.8 passed Tim's device checks (multi-account,
  attach, deletion, forced sign-out from a web deletion). Tim finished the
  Console items (deletion URL, Data safety, reviewer account, consent
  screen published); the closed track stays on 0.2.0 for a two-week
  usability review, so 0.3.0 RCs remain on internal testing (CHEESE-50
  ready to close). CHEESE-68 + TKFW-85: the mail redirect became the
  Android App Link `https://tkforgeworks.com/apps/cheesy-scribe/auth/`
  (website PR #30 live: statement file with both Play fingerprints, landing
  page, analytics off under `/apps/`). rc.9 showed the App Link verified
  but Gmail still kept a tab with GoTrue's 303 body, so forge-core FC-13
  (rc.12) moved the mail templates to token links
  (`{{ .RedirectTo }}?token_hash=…&type=…`, verified in-app by forge_core)
  and rc.10 took the pin, the re-synced templates, the `mailLinkFailed`
  snackbar and dropped the legacy scheme; rc.11 added the greetings for a
  verified link. Tim pasted the templates; rc.10 and rc.11 passed on his
  phone, and he ran the same-note edit race on two devices with no issue.
- 2026-10-19: **CHEESE-67 release pass.** `test/data/sync_service_test.dart`
  gained a `KeepNewerRemote` (the server's `keep_newer` trigger emulated
  over the package fake, plus a hook into the listing/pushing window) and
  four edit-race tests: concurrent syncs, a newer edit landing between a
  phone's key listing and its push (both directions), and a deletion
  racing an older edit. forge-core `v0.1.0` and forge-ui `v0.2.0` finals
  cut from rc.12 / rc.6 and re-pinned here; Dependabot #51
  (package_info_plus 10.2.2) bundled. Then `bump-version.sh final` and the
  release PR into `main` (Tim merges); website PR #29 (policy) merges once
  0.3.0 is on `main`.
- 2026-10-19: **v0.3.0 released.** `bump-version.sh final` → `0.3.0+27`
  (`81d07ba`), release PR #72 merged into `main` (`795d289`), run
  39204910237 (GitHub release with APK + AAB, Play internal upload); same
  code as rc.11. Website PR #29 went live the same day: the policy at
  `tkforgeworks.com/privacy/cheesy-scribe/` names Supabase and us-east-1,
  Resend, the purge window and both deletion paths (PRIVACY.md checklist
  ticked). `v0.3.0/main` deleted with the ruleset runbook; Dependabot #51
  closed itself. CHEESE-11, 50, 57–68, FC-1..13, FU-1..6 and TKFW-83..85
  marked ready-to-close (Tim closes). `docs/device-pass-0.3.0.md` records
  the device pass. 0.3.0 stays on Play internal until the 0.2.0
  closed-track review window ends (around 2026-11-01; promotion is
  CHEESE-81).
- 2026-10-28: **1.0.0 replanned** (Tim). The closed-test report produced
  CHEESE-69–72 (ASO description, rendered store screenshots, "Share
  Cheesy Scribe", floating feedback button), and the 2026-10-26 decision
  that 1.0 launches on Google Play and the App Store together with Sign
  in with Apple on every platform produced the iOS epic CHEESE-73
  (74–80, with forge-core FC-14/15 → 0.2.0, forge-ui FU-7 → 0.3.0,
  website TKFW-86/87). Split: **0.4.0** (`v0.4.0/main`, cut from `main` at
  `795d289`) is the Android tester-feedback release on the closed track:
  CHEESE-49 first-use tour, 71 Share (one tkforgeworks.com link for every
  device, page TKFW-88; no store URL in the app), 72 feedback button
  (relay `screen` field TKFW-89), 81 promote 0.3.0 to closed, 82 remove
  `photoUrl`, Console-only 69 and 70, and Dependabot #73 bundled before
  the final. **1.0.0** is the Apple epic plus CHEESE-46 and 52. Photos
  scrapped outright; CHEESE-12 deferred past 1.0. iOS work builds on
  Tim's M1 Air (8 GB: builds, signing, simulator and device runs only;
  development stays on Linux) with `scripts/release/build-ios.sh` as the
  gate before any macOS Actions run, and iOS CI only on release-branch
  pushes or by hand, since macOS minutes cost ten times Linux ones
  (CHEESE-74 has the four-PR split). Tim's new `cheesyscribe` domain has
  no site yet (TKFW-90). Jira note: a `- [ ]` checklist line containing
  backticks turns the whole list into literal text.
- 2026-10-31: CHEESE-71 (Settings → "Share Cheesy Scribe", share_plus, PR
  #76) and the website's share page + project page (TKFW-88) and relay
  `screen` field (TKFW-89, one website PR #32) shipped together; the share
  page fetches the app icon from this repo's `main` at build time
  (`scripts/fetch-app-icons.mjs` there), so the brand art stays here.
  CHEESE-72 added the floating feedback button and the `screen` field;
  About needed a FAB slot in `ForgeAboutScreen`, opened as forge-ui FU-8,
  shipped as `v0.2.1-rc.1` the same day and as the `v0.2.1` final that
  evening (forge-ui PR #23), pinned here. Every Flutter repo got a
  `.fvmrc` pinning 3.47.5 on its release branch (forge-core's
  `v0.2.0/main` was cut from `main` for it).
  Both tickets ran through the orchestrate skill; the ledger, briefs and
  lessons under `.claude/orchestrator/` are committed as a distinct final
  commit per ticket (Tim's call).
- 2026-11-01: CHEESE-49 first-use tour. Tim's review of a screens page
  and then a tour design page (both Claude artifacts) settled it: a
  19-slide, four-chapter slide show (your first note, find your way
  around, backup if you want it, tell us) of pictures of the real app
  with highlights, Tim's copy in `tour_slides.dart`. `TourScreen`
  (`/tour`, `lib/features/tour/`): Skip on every slide (Done on the
  last), Back/Next, swipe, chapter dots, system back steps back and
  closes on the first slide, "Write my first note" on the last pushes
  `/notes/new`. Shown once to everyone, testers upgrading included:
  `AppSettings.tourVersion` (local, never synced; text in the settings
  table) below `TourScreen.version` opens it on launch, only when the
  launch lands on `/notes` (`ScribeApp._maybeShowTour`); finishing,
  skipping or backing out stores the version; raise the constant to show
  a revised tour once more. Replay from Settings. The empty journal lost
  its duplicate button and the CTA reads "New tasting note" everywhere
  (criteria 7 and 8 added to the ticket).
- 2026-11-02: `v0.4.0-rc.1` cut (CHEESE-49, 71, 72, 82; GitHub prerelease
  and Play internal). A Codex review of v0.3.0..rc.1 produced CHEESE-83;
  CHEESE-84 bundles Dependabot (85, 86 filed later in 0.4.0). Tim closed
  49, 71, 72 and 82 on 2026-12-03.
- 2026-12-04: CHEESE-83: settings updates are transactional, closing the
  tour awaits its save (repeat closes ignored; a failed save still
  closes, so the tour comes back next launch), and a Share that fails to
  open shows `SettingsScreen.shareFailedMessage` (Tim's copy). The
  `account-sign-out-unsynced` render scene fails on `v0.4.0/main` as well
  (its Sign out button falls outside the viewport); the other 174 PNGs
  were compared.
- 2026-12-05/06: `v0.4.0-rc.2` (CHEESE-83, CHEESE-84 Dependabot bundle;
  CHEESE-89 pointed Dependabot at `v0.4.0/main` through a PR straight
  into `main`, then `main` merged back). CHEESE-86 added the Discord
  `announce` job; `v0.4.0-rc.3` (run 47738331473) was its first live post.
  0.4.0 close-out plan: Tim promotes 0.3.0 to the closed track
  (CHEESE-81); offline-sync fixes CHEESE-87/88 joined 0.4.0; CHEESE-85
  renders the store screenshots for CHEESE-70; CHEESE-69's listing text
  drafted for Tim; then rc.4, device pass, final.
- 2026-12-06/07: CHEESE-85 (store screenshots, PR #86) and CHEESE-87/88
  (offline sync: 20 s per-call timeout to Offline, no auto-retry offline,
  live pending count; PR #87) merged; `v0.4.0-rc.4` (run 47745359538)
  passed Tim's check. **v0.4.0 released**: `bump-version.sh final` →
  `0.4.0+32` (`ddd3f90`), release PR #88 merged into `main` (`16ab50f`),
  run 47748966526 (GitHub release with APK + AAB, Play internal upload,
  Discord post). CHEESE-90: `v1.0.0/main` cut from `main`, Dependabot
  retargeted to it (PR #89 straight into `main`, `bd6fe9b`, then
  fast-forwarded into `v1.0.0/main`), and `v0.4.0/main` deleted with the
  ruleset runbook. Console items left to Tim: CHEESE-81 (0.3.0 → closed
  track), CHEESE-69 (listing text posted on the ticket), CHEESE-70
  (Figma captions over the CHEESE-85 renders). CHEESE-89 and CHEESE-90
  marked ready-to-close the same night.
- 2026-12-07: **1.0.0 under way.** forge-core `v0.2.0/main`: FC-14 Sign
  in with Apple (PR #24) and FC-15 Apple token revocation + server
  notifications (PR #25) merged; FC-15's deployment (migration, `APPLE_*`
  secrets, functions, notification endpoint) waits on Tim and is listed on
  the ticket. forge-ui `v0.3.0/main` cut: FU-7 Apple button and
  three-provider panel merged (PR #30). CHEESE-52 + org TKFW-118: stable
  Play track from `PLAY_STABLE_TRACK`, promotion through `promote.yml`.
  Next: forge-core / forge-ui RCs, then CHEESE-75 adopts them; CHEESE-74
  (iOS project) needs the Mac and the bundle ID
  (`com.tkforgeworks.cheesyscribe` recommended: iOS bundle IDs take no
  underscore).
