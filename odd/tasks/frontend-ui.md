# Improve the app UI in phases

Objective: a consistent, simple and accessible app UI, delivered in phases the user approves. Branch: `feat/frontend-ui` (base `fix/stabilize-mvp-core`). Delivery: `ask-on-risk`. Runner: `flutter test`, `flutter analyze`.

## Specs

- **S1**: "quiero mejorar la ui frontend los hacemos por fasese que sugieres"
- **S2** (user, 2026-12-21): "crees que puedas usar MATERIAL 3 DESING KIT para que se vea a este estilo" (references: Material 3 kit, a mint and black finance app, RunMate) and "negro y mental suave porfa": black and soft mint replace purple.
- **S3** (assumption, same): phase order as in Tasks; the user approves before/after captures of each phase.

## Tasks

| ID | Specs | Route | Status |
|----|-------|-------|--------|
| P1 | S1-S3 | inline | done, approved: theme, text scale, shared widgets, applied to every screen in black and soft mint |
| P2 | S1-S3 | inline | done, approved: vehicle cards with drawings, counters, price always visible |
| P3 | S1-S3 | inline | done, approved: grey map, route line, own markers, progress, driver card; the panel now also opens by dragging |
| P4 | S1-S3 | inline | done, not yet seen by the user: driver wording per step, next address with directions, one fixed action |
| P5 | S1-S3 | inline | done, not yet seen by the user: driver sign-up in two steps, app icon and launch colour, way back from ended trips, large text checked |

## Log

- L1 (2026-12-21): "Si que revise gentle y adicional quiero mejorar la ui frontend los hacemos por fasese que sugieres"
- P1: colours and text sizes live in `core/config/app_theme.dart`; shared widgets in `core/widgets` (AppButton, AppCard, AppBadge, AppPill, RoutePoints). Screens no longer set their own font sizes.
- P1 finding: the driver home nested two `Expanded` widgets, a layout error in debug builds. Fixed; the home test covers it.
- P1 evidence: 39 Flutter tests pass and the analyzer is clean as of the contrast fix that follows a9d5e33 (that commit alone fails the contrast test). Rendered with Roboto and without the live map; not checked on a phone. Tracking was restyled but not captured.
- Open: Inter is downloaded at runtime by google_fonts, so a first start without network shows the system font. Bundling it needs the font files.
- Risk: none (presentation only; no request, state or contract changed).
- Native assessment of P1: high (auth screens touched). Not started: it needs the user's consent and will run once the look is approved. The follow-up fixes 1664dfb..HEAD are also pending review.
- L2 (2026-12-21): "crees que puedas usar MATERIAL 3 DESING KIT para que se vea a este estilo", then "negro y mental suave porfa".
- The Design Kit is a Figma file; the app uses Flutter's own Material 3 components, themed in `app_theme.dart`.
- Added a bottom bar (Inicio, Viajes, Perfil). Signing out moved from the home header to Perfil.
- The request screen quotes on open and on every vehicle or helper change, discards late answers, and quotes again before the summary. This means more quote requests, each of which may use Google Directions.
- The tracking screen asks for the route once per visit; a failure only hides the line.
- Not checked on a phone or with the live map: map style, route line and markers are only covered by analysis and the polyline decoding test.
- Risk: item 6 (no test covers how the live map draws).
- L3 (2026-12-21): "si de una" (approves the black and mint look; continue with the remaining phases).
- P3 fix: the expanded panel overflowed a 360x640 screen. It now takes at most 80% of the height, scrolls, and keeps the action in sight. The map no longer decides the size of the screen.
- P4: "Navegar" opens Google Maps in the external app with the coordinates of the next stop.
- P5: every screen rendered at 360x640 with text at 160% without layout errors; tap size and label guidelines pass on the rendered screens.
- Evidence: 49 Flutter tests pass, analyzer clean, debug APK builds. Not checked on a phone or with the live map; the icon was only seen as an image.
- New dev dependency: `google_maps_flutter_platform_interface` (already in the lock file), for the fake map in tests.
- Risk: item 6 (no test covers how the live map draws or the external maps app).
- Native review (2026-12-21), with the user's consent for each part: `1664dfb..26b0859`, `26b0859..79edeac`, `79edeac..d850e18` and `d850e18..87014f0` approved without blockers and acknowledged. The whole range was too large for one review.
- Fixed from its warnings: price requests wait until the user settles (400 ms), a damaged route only hides the line, distinct fallback markers, slow drags open the panel, a trip without a screen below goes home, and a rejected step waits for the newest reload. New tests cover each except the fallback markers and going home without a screen below. 53 tests pass.
- Left as they are: naming suggestions (form field `hint`, controllers used as text holders, sketch `size`).
- "Item 6" in the risk lines means: no test would catch a regression in what changes.
