# Stabilize MVP core (5 priority points from the Dec 2026 audit)

Objective: make the core flow reasonably functional and safe, no production rush. Branch: `fix/stabilize-mvp-core` (base `a0d9312`). Delivery: `ask-on-risk`. Runners: Jest + ts-jest (backend), `flutter test` (frontend).

## Specs

User request (L1): "puedes dejar estables esos 5 punto y ya no hace falta acelerarnos por salir solo es dejarlo medianammente funcional"

The 5 points, as stated in the audit's recommended priority list:

- **S1**: "Arreglar la unión a las salas del socket: unirse en `onConnect` y volver a unirse al reconectar. Es lo que desbloquea el MVP."
- **S2**: "Autenticación JWT en el gateway, más comprobar quién es dueño de cada servicio y quién es su conductor asignado."
  - Covers the audit findings: the WebSocket has no auth and any client joins any room; `GET /services` lists everything; any driver can `PATCH /:id/status` on any service; any client can `start-driver-search` on a service that is not theirs.
- **S3**: "Calcular el precio en el servidor y proteger `/quote`."
- **S4**: "Endpoint de administración para aprobar conductores y restaurar `available` al terminar un servicio."
- **S5**: "Después, actualizar la documentación y escribir pruebas de autorización y del flujo de asignación."

- **S6** (L2, 2026-12-21): "necesito que revises toda la arquitectura a fondo, el código, la configuración, si necesitas actualizar dependencias, hazlo. La idea es dejarlo estable y mirar el alcance. Revisa el diseño y me das un reporte al final de todo."

Acceptance: each S# has backend tests (S2-S4) or a reasoned exception (S1: Flutter socket I/O); backend suite green; `flutter analyze` clean for touched files.

Assumption: since no admin can be created through the API, S4 includes a `create-admin` script so the approval endpoint is usable.

## Tasks

| ID | Specs | Route | Status | Commit |
|----|-------|-------|--------|--------|
| T1 | S5 | inline | done | `b0fcc3e` |
| T2 | S2 | inline | done | `9a5c9e2` |
| T3 | S3 | inline | done | `1189176` |
| T4 | S4 | inline | done | `1189176` |
| T5 | S1 | inline | done | `eb36dbb` |
| T6 | S5 | inline | done | `c8e4877`, tests in `eb36dbb` |
| T7 | S6 | inline | done | `396d9d1`, `eb36dbb` |
| T8 | S6 | inline | done | `874b39d`, `1189176` |
| T9 | S6 | inline | done | `a0190e5`, `eb36dbb` |
| T10 | S6 | inline | done | report delivered in chat |

- T1: Jest config + `test` script in the backend; existing spec runs (baseline).
- T2: Gateway JWT handshake middleware + room authorization; HTTP ownership checks (list/get/start-search/status).
- T3: `create()` computes `totalPrice` on the server (client value ignored); `/services/quote` requires JWT.
- T4: `PATCH /drivers/:id/approval` (ADMIN); `scripts/create-admin.js`; restore driver availability on COMPLETED/CANCELLED.
- T5: Flutter `SocketService` tracks rooms, joins on connect, rejoins after reconnect; stop sending `totalPrice`.
- T6: Update `estado-general-del-proyecto.md` and `AppTsOs/docs/api-endpoints.md`; replace the default Flutter counter test.
- T7: Dependency upgrade (NestJS 11, Mongoose 9, Flutter packages), unused packages removed.
- T8: Backend hardening found in the audit (input validation, double acceptance, crash on background errors, uploads, rate limiting, health).
- T9: Close the core loop in the app: driver publishes location, tracking loads the real service, driver advances the trip, resume an active trip.
- T10: Design review and final report.

Route evidence: no Writer trigger (the units are sequential and depend on shared files `services.service.ts` and `services.controller.ts`), so everything runs inline.

- [x] T11 (inline): fix the confirmed native review findings. Commits 537d83b, 409c207.

## Log

- L1 (2026-12-15): "puedes dejar estables esos 5 punto y ya no hace falta acelerarnos por salir solo es dejarlo medianammente funcional"
- L2 (2026-12-21): "Bueno, lo que quiero es que revise a fondo este proyecto. Este proyecto es una aplicación mobile de Android que se encargaría de, mejor dicho, es parecido a un Uber, pero para trasteos. Entonces necesito que revises toda la arquitectura a fondo, el código, la configuración, si necesitas actualizar dependencias, hazlo. La idea es dejarlo estable y mirar el alcance. Revisa el diseño y me das un reporte al final de todo. Gracias."
- Baseline (2026-12-21): backend 31/31 tests green, 55 npm advisories (5 critical); Flutter: both suites fail to compile, 90 analyzer issues.
- Decision: NestJS 11, not 12, because 12 is ESM-only and would be a migration rather than a stabilization.
- Finding: the app never published the driver location, so `$geoNear` could never match a real driver; T9 added.
- Decision: Mongoose 9 instead of 8, because 8 kept a `mongodb` driver with critical advisories. Production audit is now 0.
- Finding: an incremental lockfile update left two copies of the Nest websocket packages, so the gateway server was null. The lockfile was resolved from scratch; the e2e suite covers it.
- Finding: rendering screens at 360x640 showed the client home collapsed to its top bar and the driver offer buttons off screen. Both fixed with regression tests.
- Evidence (2026-12-21): backend 31 unit and 23 e2e tests pass; Flutter 25 tests pass, 0 analyzer issues; debug APK builds with JDK 17. Not run on a physical device or against live Google Maps.
- 2026-12-21: user request: "Si que revise gentle y adicional quiero mejorar la ui frontend los hacemos por fasese que sugieres".
- 2026-12-21: native review in three slices (backend, app logic, app screens): all approved and acknowledged, no blocking findings. Not covered: 874b39d, 396d9d1, a0190e5, docs, lockfiles, generated files and some tests.
- 2026-12-21: T11 evidence: five backend regression tests failed first, then passed. Backend 31 unit and 28 e2e, Flutter 33, analyzer and tsc clean. App tests were written with the fixes, without an observed RED.
- Left as is: health also reports the database (single endpoint), admin assignment requires an available driver, uploads trust the declared MIME type, retry of a service creation has no test. Existing drivers need approval by an admin. Drivers on a trip at deploy time must go online again by hand.
- Risk: item 4 (driver reservation and concurrent accepts).
- Next: frontend UI phases, waiting for the user to confirm order and brand colour.
- 2026-12-21: native review of f50a8a0..1664dfb granted by the user, approved and acknowledged. Follow-ups fixed in bc4a3b5 (backend 31 unit and 29 e2e, Flutter 37). Accepted: the search guard is per process, so run a single instance.
