# Improve the app UI in phases

Objective: a consistent, simple and accessible app UI, delivered in phases the user approves. Branch: `feat/frontend-ui` (base `fix/stabilize-mvp-core`). Delivery: `ask-on-risk`. Runner: `flutter test`, `flutter analyze`.

## Specs

- **S1**: "quiero mejorar la ui frontend los hacemos por fasese que sugieres"
- **S2** (assumption, announced to the user, not explicitly confirmed): keep purple as the brand colour, with light backgrounds and few gradients.
- **S3** (assumption, same): phase order as in Tasks; the user approves before/after captures of each phase.

## Tasks

| ID | Specs | Route | Status |
|----|-------|-------|--------|
| P1 | S1-S3 | inline | done, waiting for approval: theme, text scale, shared widgets, applied to every screen |
| P2 | S1-S3 | inline | pending: requesting a move (vehicle cards, inventory, price always visible) |
| P3 | S1-S3 | inline | pending: tracking (own markers, sliding panel, progress, driver card) |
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
