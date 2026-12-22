# Cover what client and driver need when something goes wrong

Objective: close the gaps found in the user experience review, one phase at a time. Branch: `feat/client-cancellation` (base `develop`). Delivery: `ask-on-risk`. Runners: `npm test`, `npm run test:e2e` (backend); `flutter test`, `flutter analyze` (app).

## Specs

- **S1** (user, 2026-12-22): "si empecemos con esa fases con mucho cuidado para solventar todo esto", answering "¿Empiezo por la cancelación del cliente y los datos de contacto para el conductor?"
- **S2**: the client can cancel their own trip. Assumption: until loading starts; from `LOADING` on, their things are in the truck and they must settle it with the driver.
- **S3**: cancelling frees the driver, withdraws pending offers and tells the driver at once. It must hold when it coincides with an acceptance, a driver step or an offer round.
- **S4**: the driver sees the client's name and phone and can call. Assumption: only while the trip is active.

## Tasks

| ID | Specs | Route | Status |
|----|-------|-------|--------|
| T1 | S2-S4 | inline | in progress: backend cancellation and client contact |
| T2 | S2-S4 | inline | pending: app cancellation, contact card and notice to the driver |

Later phases, each to be agreed before it starts: date and time, floor and elevator, large items; push notifications (needs Firebase); payment method, password recovery, rating, legal pages and account deletion.

## Log

- L1 (2026-12-22): "en cuanto a experiencia de usuario que le hace falta a la app", then S1.
- Finding: the search cascade sends offers without checking that the trip is still being searched, so a trip cancelled during the lookup would still be offered.
