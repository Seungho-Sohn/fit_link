# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

**짐비아 (GYMVIA)** — formerly FIT LINK, renamed 2026-11-24; Korean name 짐비아 for the app label/copy, GYMVIA for the wordmark/logo, no WILD WEAR branding anywhere — is a Flutter port of a single-file HTML prototype (`FIT_LINK_prototype.html`, not in this repo). Screens, copy (Korean), mock data and interactions were reproduced 1:1 from the HTML/CSS/JS. **Scope adjustment (2026-11-21, `docs/FITLINK 기능추적표_범위 조정안.xlsx`)**: the market tab, delivery tab and WILD WEAR point hub (points, tiers, attendance, weekly missions, carts) were removed — the pre-removal code is kept at tag `archive/store-delivery-points`; don't re-add them unless asked ("after the service gains recognition"). There is no backend: data (gyms, products, posts) is mock, user state is persisted locally, the gym map is real (OpenStreetMap), and camera/AI/payment/watch features are still demo fakes. The README's "HTML 프로토타입 → Flutter 대응" table is the reference when matching behavior to the original prototype.

## Commands

```bash
flutter pub get
flutter analyze                       # lint (flutter_lints; prefer_const_constructors and avoid_print are disabled)
flutter test                          # all tests
flutter test test/app_state_test.dart # single file
flutter test --plain-name "출석"       # single test by name (substring)
flutter run -d chrome                 # quickest visual check; also windows / emulator
```

- Requires Flutter 3.44+ / Dart 3.12+ (`go_router` 18); development and CI use Flutter 3.47.9.
- CI (`.github/workflows/ci.yml`) runs `flutter analyze`, `flutter test` and `flutter build web` on every push to `master` and every PR — keep all three green. Pushes to `master` that pass are deployed to GitHub Pages (https://seungho-sohn.github.io/fit_link/), built with `--base-href /fit_link/` (in Git Bash locally, prefix `MSYS_NO_PATHCONV=1` or the path gets mangled).
- Tests: `test/app_state_test.dart` unit-tests `AppState` logic via `AppState.fresh()` (a non-singleton instance; needs `TestWidgetsFlutterBinding.ensureInitialized()` because `toast()` touches a `GlobalKey`). `test/widget_test.dart` pumps every `AppPage`/`B2BPage` and fails on any exception (layout overflow, missing font). New pages/views are covered automatically since it iterates the enums' `values`.

## Signature feature: gear → gyms with the same machine (`GearFlow`)

- Flow: photo (real `image_picker` via `lib/services/photo_picker.dart`) or "직접 찾기" → analysis → **user confirms a candidate or browses the catalog** → gym matching → map → confirm. The "분석 결과 보기" button stays disabled until the recognizer returns.
- Recognition is behind `GearRecognizer` (`lib/services/gear_recognizer.dart`). Only `DemoGearRecognizer` exists (fixed candidates, labelled "데모 후보" in the UI); an AI recognizer just implements the interface — the confirm screen stays human-in-the-loop.
- Rules live in `lib/data/equipment.dart` (`GearModel`, `matchLevel`: exact > same brand & category > same category, `matchGyms`). **Data comes from CSV**: `data/gear_catalog.csv`, `data/gyms.csv`, `data/gym_gear.csv`, `data/exercises.csv` (Korean headers, guide in `data/README.md`) → `dart run tool/data/import_gym_data.dart` validates them (errors with file + spreadsheet row) and generates `lib/data/gym_data.dart` (`gearCatalog`, `gyms`, `gymGear`, `exercises`; re-exported by `equipment.dart` / `mock_data.dart`). Never edit `gym_data.dart` by hand — edit the CSV and rerun; `test/gym_data_test.dart` fails if they diverge. Parser/validator/generator: `tool/data/gym_data_csv.dart` (pure Dart). Data is still mock until partner-gym data arrives; keep the rules and `test/equipment_test.dart` checks.
- `GearFlow` takes `recognizer`, `pick`, `locate`, `mapTiles` for tests (`test/map_test.dart`).
- **Routine search (F-SIG-7)**: step 1 → "오늘 할 운동으로 찾기" (`routine` mode inside `GearFlow`): pick `exercises` (from `data/exercises.csv`; `Exercise.needs` = gear categories, any one suffices) → `routineGyms(plan, from:, gear:)` lists gyms that can do ≥1 exercise, most exercises first, ties in `from` order (UI then sorts ties by distance).
- **Chain pass mode (F-SIG-8)**: `Gym.chain` (`gyms.csv` 체인 column, blank = independent); `AppState.myChains` (persisted) → `AppState.gymsForMe` is passed as `from:` to both `matchGyms` and `routineGyms`. Empty set = all gyms.
- **Data loop** (on `AppState`, persisted): operators register their gym's gear in B2B (`B2BPage.gear`, `/b2b/gear`, gym = `AppState.myGym`) → `operatorGear` replaces `gymGear` for that gym; members answer "이 기구가 실제로 있나요?" on step 6 → `gearReports` (`'gym|gearId'` → bool; "없어요" removes it from matching; no point reward since points were removed). Always match with `matchGyms(g, gear: s.gymGearNow)`, never the raw `gymGear`; `gearSource()` gives the trust label (`GearSource`: 등록 정보 / 운영자 등록 / 이용자 확인). Re-registering clears that gym's reports.
- **Sharing via Firebase** (`lib/services/gear_cloud.dart`): `main()` → `_connectCloud()` (after `runApp`, non-blocking) initializes Firebase with `firebaseOptions` (`lib/firebase_options.dart`, project `fit-link-6922f`; web + Android, null elsewhere → local-only), signs in anonymously and calls `AppState.attachCloud(FirestoreGearCloud)`. **Only member reports are shared**: `gear_reports/{uid}__{gym}__{gearId}`; others' reports live in `AppState.sharedReports` (not persisted). **Operator registrations stay on the device** until real operator verification exists (everyone can open the demo B2B screen, so sharing would let anyone rewrite a gym's list). Matching: my own "없어요" hides a gear for me; others hide it for everyone only at ≥ `missingQuorum` (2) and more than "있어요"; on a gym I registered as operator my list wins. Reports made before the first connection are uploaded once (`uploadedLocal`, set only after all uploads succeed). Rules: `firestore.rules` (published in the console; only `gear_reports` is readable/writable). Tests: `test/gear_cloud_test.dart` (in-memory `GearCloud`, `fake_cloud_firestore`, `firebase_auth_mocks`).

## Map & location

- `GymMap` (`lib/widgets/gym_map.dart`) uses `flutter_map` + public OpenStreetMap tiles (no API key; OSM's tile policy only allows light use, so production needs a tile provider — swap `GymMap.tileUrl`). Tiles are dark-inverted via `darkModeTileBuilder`; attribution must stay visible.
- `lib/services/location.dart`: `currentLocation()` (geolocator) falls back to `gangnamStation` on any failure/denial, and `distanceLabel()` formats distances. Gym distances are always computed from coordinates on `Gym.pos` (mock gyms sit around Gangnam), never stored as strings.
- `GearFlow` steps 4–6 use the mock `_matches` list joined to `gyms` by name; it takes `locate` and `mapTiles` params so tests avoid the location plugin and tile network (`test/map_test.dart`). "길찾기" opens Naver Map walking directions via `lib/services/directions.dart` (`nmap://route/walk?dlat&dlng&dname&appname=kr.gymvia.app`, official URL Scheme, no key; app missing → Play Store / App Store; Android mobile web uses an `intent://` URL; desktop web shows a toast because Naver documents no https route URL). The `nmap`/`market` schemes are declared in `AndroidManifest.xml` `<queries>` and iOS `LSApplicationQueriesSchemes`.

## Accessibility (enforced by `test/a11y_test.dart`)

- Every tappable element needs a screen-reader label and a hit area ≥ 24×24 (WCAG 2.2 AA). For small text links/icons use `TapArea` (`lib/widgets/common.dart`): it enlarges only the hit area, adds `button`/`label`/`selected` semantics. `StepTitle` back links use 32px so the layout barely moves; use ≥36 for other standalone links.
- Text scale is clamped to `maxTextScale` (1.5) in `FitLinkApp.builder`; nothing may overflow up to that. Don't give text-bearing boxes fixed heights — use `FlexGrid` instead of `GridView.count(childAspectRatio:)`, scale fixed extents with `MediaQuery.textScalerOf(context).scale(...)`, and wrap text inside fixed-size graphics (rings, badges) in `FittedBox(fit: BoxFit.scaleDown)` (`Ring` already does).
- Text colors must keep ≥ 4.5:1 contrast on charcoal/panel/panel2/onyx (checked numerically in the test). `goldDim` and `hairline*` are for borders/decoration, not text.
- The test walks every `AppPage`/`B2BPage` plus the gear (1–6) and calorie (1–4) step flows; extend `everyScreen`/`stepFlows` when adding screens.

## Android release signing

- `android/app/build.gradle.kts` signs release builds with the key from `android/key.properties` (git-ignored; points at a keystore outside the repo) and falls back to the debug key when that file is absent, so PR/CI builds still work.
- `.github/workflows/release.yml`: pushing a `vX.Y.Z` tag runs tests, writes `key.properties` from repo Secrets, builds the APK with version name `X.Y.Z` and code `X*10000+Y*100+Z`, refuses to publish unless the APK is signed by `CN=FIT LINK` (the release key kept its original name), then attaches `gymvia-X.Y.Z.apk` to a GitHub Release. Never commit keystores, passwords, or `key.properties`.

## Project documents (`docs/`)

- Five documents `GYMVIA-1..5` (guide: `docs/README.md`): 1 service/feature definition, 2 version report (new edition per release), 3 system design, 4 build plan (costs, roadmap, decisions `D-nnn`, open questions `Q-nn`), 5 feature trace table (Excel, single source of feature IDs `F-AREA-n`). The FIT LINK-era editions (`FITLINK-n`) and older reports live in `docs/_보관/`. `docs/_보관_26.11.21/` and `IT기본개념_용어집 종합.xlsx` are the user's personal copies — never commit them.
- Never edit the .docx/.xlsx by hand: they are generated by `tool/docs/` (Python: python-docx, openpyxl, matplotlib). Run `python tool/docs/build_all.py`, then `tool/docs/finalize.ps1` (Word TOC + Excel recalc, needs Office). Feature rows (1.0.3 baseline): `feature_rows.py`; 2.0.0 scope overlay (paused/changed/new rows, decisions D-010..D-018): `scope_v2.py`; per-feature target/stage/cost links: `X` in `make_trace.py`; amounts: `cost_model.py`. Paused features keep their IDs (status 범위 제외, stage 보류). Close the documents in Word/Excel before `finalize.ps1` (Word COM hangs on open files).
- On each release: new edition of document 2 (`GYMVIA-2_버전보고서_vX.Y.Z.docx`, previous edition moved to `docs/_보관/`) and update feature status in document 5.

## App icon

- Brand source = the designer mockups in `assets/brand/짐비아_*.png` (2026-11-25; no standalone icon file exists). `python tool/brand/make_brand_assets.py` crops the icon tile from `짐비아_화이트블랙 로고.png` into `assets/icon/icon.png` (full-bleed, corners filled with `#12100A`) and `icon_foreground.png` (80% for adaptive masks), and also writes `web/og-image.jpg` (link preview, Open Graph tags in `web/index.html`), `web/icons/favicon-48.png` (compass ring only — the full icon is unreadable at tab size), `android/.../drawable/splash_icon.png` (launch screen, background `#12100A`, plus `values-v31` splash colors), `assets/brand/gymvia_hero.jpg` (onboarding intro screen, the only brand file bundled in the app) and `logo_light.png`/`logo_dark.png` (README; the app is dark-only so in-app logos use the dark variant). Then `dart run flutter_launcher_icons` (config in `pubspec.yaml`) generates all platform icons. flutter_launcher_icons 0.14.4 wrongly rewrites `ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS` in `ios/Runner.xcodeproj/project.pbxproj` and drops the trailing newline in `web/manifest.json` — revert both after running it.

## Fonts (all bundled — no runtime download)

- `main()` sets `GoogleFonts.config.allowRuntimeFetching = false`. `google_fonts` resolves each requested weight from `assets/google_fonts/<Family>-<Weight>.ttf` (e.g. `Inter-SemiBold.ttf`); files are the exact ones the package would download (sha256 = hash in the package source). **Using a family or weight/style not present there throws at runtime** — add the file first. Only normal (non-italic) styles are bundled; `NotoSerifKR` only has Regular and SemiBold.
- `NotoSerifKR-*.ttf` are **subsets** (KS X 1001 Hangul 2,350 + ASCII/Latin-1/punctuation + every character in `lib/**/*.dart` at subset time). If new `F.kr` copy uses rare syllables, they fall back to Pretendard; re-subset from the full font with `pyftsubset` if that matters.
- Pretendard (`assets/fonts/pretendard/`, declared under `flutter: fonts:` in pubspec) is set as `fontFamilyFallback` on every `F.*` Latin style and the theme text theme, so Korean renders identically on all devices.
- OFL license texts sit next to the fonts and are registered with `LicenseRegistry` in `main.dart`.
- Platform folders were generated by `flutter create`; app id is `kr.gymvia.app` on every platform (was `kr.wildwear.fit_link` up to v1.0.3 — Android treats it as a new app, so old installs don't update). The Dart package name stays `fit_link`. App code lives entirely in `lib/`.

## Architecture

**Navigation is state-driven, with the URL kept in sync.** A single global singleton `AppState.I` (`lib/state/app_state.dart`, a `ChangeNotifier`) holds `page` (`AppPage` enum) plus the operator section's internal view (`b2bPage: B2BPage`), both defined in `lib/state/routes.dart` (re-exported by `app_state.dart`). `Shell` in `lib/main.dart` wraps everything in one `ListenableBuilder` on `AppState.I` and switches on `page` to pick the screen.

- Change screens via `AppState.I.go(AppPage.x)` and `goB2B(B2BPage.x)` (mirror the HTML's `switchTab()`). Never call `context.go` directly; `AppState` stays the source of truth.
- URL sync (`lib/state/router.dart`, go_router): `AppState.notifyListeners` pushes `location` (via `onLocationChanged` = `GoRouter.go`) whenever the nav state's URL changes; router changes (deep links, browser back) call `AppState.applyLocation`. Every route renders the same `Shell` page (shared page key, no transition), so screen state survives URL changes. `locationOf`/`parseLocation` in `routes.dart` must round-trip for every page/view — `test/routes_test.dart` checks this and that each URL is in `routePaths`. Web uses hash URLs (`#/b2b/quote`) so GitHub Pages deep links work; unknown URLs (incl. old `/market`, `/delivery`, `/my/points`) redirect to `/`. Unit tests use `AppState.fresh()` with no router (`onLocationChanged` null).
- Bottom tabs: `home gear(헬스장 찾기) comm cal my`; sub-pages `coach live inbody` sit on home and `b2b` (운영자 전용관, entered from 마이 and the gear confirm screen) on my. `AppPage.tab` gives the highlighted tab and `AppPage.parent` the Android-back target. Adding a page: add the enum value, the exhaustive `switch` in `Shell._page`, `locationOf`/`parseLocation` and `routePaths` (and `tab`/`parent` if not under home).
- Each screen gets `ValueKey('$page-$pageSeq')`; `go()` bumps `pageSeq`, so re-entering a page recreates it and resets its local `State`.
- Toasts go through `AppState.I.toast(msg)` (SnackBar via a global `messengerKey`), so they can be fired without a `BuildContext`.
- Shared app state (onboarding, community posts/comments/likes, operator gear, gear reports) lives on `AppState`; mutate it there and call `notifyListeners()`. Screens access it through a file-level `AppState get _s => AppState.I;` getter. Purely local UI state stays in each screen's `StatefulWidget`.
- **Persistence**: `main()` calls `AppState.I.attachStore(PrefsStore)` (`lib/state/persistence.dart`, `shared_preferences`, one JSON string under key `fit_link.app_state`). After that, every `notifyListeners()` re-serializes `toJson()` and writes only if it changed. To persist a new field, add it to both `toJson()` and `_restore()` in `app_state.dart`; `_restore` parses everything before assigning, and any error/schema mismatch falls back to defaults — bump `_schema` on incompatible changes. **Additive fields must be optional in `_restore`** (`j['x'] as List? ?? const []`) so saves from older app versions still restore; keys of removed features (points, missions, carts) are simply ignored (see the old-format test in `test/persistence_test.dart`). Navigation/view state is intentionally not saved.
- Community: seed posts/comments are constants (`seedPosts`, `seedComments` keyed by post id); only the user's own posts, comments and like overrides are stored. `Post.tier` is only a name badge (seed `'PT'` for trainers); empty means none.
- Store date-dependent flags as dates, not bools. Use `AppState.now()` (overridable clock) rather than `DateTime.now()` for anything date-based so tests can control time. Unit tests use `MemoryStore`; `SharedPreferences.setMockInitialValues` for `PrefsStore`.
- Workout sets and water (`AppState.workoutLog` exercise id → day → `SetLog`, `waterLog` day → cups; `lib/data/workout.dart`, device-only) are keyed by `dayKey(now())`. Previous sets and the PR baseline come from the user's own earlier days (no mock baseline; first-ever session shows "첫 기록" and never a PR). Build `SetLog` from text only via `SetLog.parse` (rejects NaN/Infinity/out of range).
- Onboarding is an overlay stacked on top of the shell until `onboarded` is true, not a separate route. It starts with an intro screen showing the brand hero image (`heroImage`), then the 3 questions (`test/onboarding_test.dart`).
- Content is width-constrained to 430 logical px (phone width) on tablet/web.

**Styling conventions** (`lib/theme.dart`):
- `C` = color constants mapped 1:1 from the prototype's CSS `:root` variables (dark onyx/charcoal + gold palette). Use `C.goldA(o)` / `color.op(o)` instead of the deprecated `withOpacity`.
- `F` = text-style helpers (`F.inter`, `F.serif` (Cormorant), `F.bodoni`, `F.kr` (Noto Serif KR), `F.gnum` for gold numerals). Note `ls` is letter-spacing in **em** (multiplied by font size), matching CSS.
- CSS px values were transcribed directly as logical px.

**Other modules**:
- `lib/data/mock_data.dart` — all hardcoded data from the prototype's `<script>` plus model classes (`Post`, `Comment`, `Challenge`, `Gym`, `Trainer`, `B2BItem`, …) and helpers like `comma()`. Use model classes (shared/mutable data) or named-field records (screen-local `const` display data, e.g. `(part: '가슴', ratio: 1.0)`), never positional `List`s/`Map`s indexed with `[0]`/`['k']`.
- `lib/widgets/common.dart` — the shared UI kit (`Box`, `GoldButton`, `Ring`, `Viewfinder`, `AnalyzeLog`, `showGoldSheet`, `searchBar`, `qtyCtrl`, …). Controllers created for a `showGoldSheet` go in its `disposables:` — they are disposed when the sheet widget is removed (after the close animation), not on pop. Inline SVGs from the prototype are reproduced as `CustomPainter`s with the original coordinates (`parseSimplePath` converts simple SVG path strings).
- `lib/screens/` — one file per tab/flow; multi-step flows (gear recognition, calorie scan, B2B views) keep their step as local or `AppState` view state rather than routes. The home tab is `home_screen.dart` (top) plus one file per lower section in `screens/home/` (barrel: `home/sections.dart`). The operator section is `b2b_screen.dart` (`B2BScreen` → `B2BView` per `B2BPage`); B2B selections live in a `B2BFilters` object owned by `B2BScreen` so they survive switching between B2B views.
