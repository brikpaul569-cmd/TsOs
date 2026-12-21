# Improve the app UI in phases

Objective: a consistent, simple and accessible app UI, delivered in phases the user approves. Branch: `feat/frontend-ui` (base `fix/stabilize-mvp-core`). Delivery: `ask-on-risk`. Runner: `flutter test`, `flutter analyze`.

## Specs

- **S1**: "quiero mejorar la ui frontend los hacemos por fasese que sugieres"
- **S2** (user, 2026-12-21): "crees que puedas usar MATERIAL 3 DESING KIT para que se vea a este estilo" (references: Material 3 kit, a mint and black finance app, RunMate) and "negro y mental suave porfa": black and soft mint replace purple.
- **S3** (assumption, same): phase order as in Tasks; the user approves before/after captures of each phase.

## Tasks

| ID | Specs | Route | Status |
|----|-------|-------|--------|
| P1 | S1-S3 | inline | done: theme, text scale, shared widgets, applied to every screen; restyled in black and soft mint, waiting for approval |
| P2 | S1-S3 | inline | implemented, waiting for approval: vehicle cards with drawings, counters, price always visible |
| P3 | S1-S3 | inline | implemented, waiting for approval: grey map, route line, own markers, progress, driver card. Draggable panel not done |
| P4 | S1-S3 | inline | pending: driver (one main action per step; home and offer already restyled in P1) |
| P5 | S1-S3 | inline | pending: access and finish (sign-up in steps, app icon, empty and error states, accessibility) |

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
