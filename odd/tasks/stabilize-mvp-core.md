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

Acceptance: each S# has backend tests (S2-S4) or a reasoned exception (S1: Flutter socket I/O); backend suite green; `flutter analyze` clean for touched files.

Assumption: since no admin can be created through the API, S4 includes a `create-admin` script so the approval endpoint is usable.

## Tasks

| ID | Specs | Route | Status | Commit |
|----|-------|-------|--------|--------|
| T1 | S5 | inline | pending | |
| T2 | S2 | inline | pending | |
| T3 | S3 | inline | pending | |
| T4 | S4 | inline | pending | |
| T5 | S1 | inline | pending | |
| T6 | S5 | inline | pending | |

- T1: Jest config + `test` script in the backend; existing spec runs (baseline).
- T2: Gateway JWT handshake middleware + room authorization; HTTP ownership checks (list/get/start-search/status).
- T3: `create()` computes `totalPrice` on the server (client value ignored); `/services/quote` requires JWT.
- T4: `PATCH /drivers/:id/approval` (ADMIN); `scripts/create-admin.js`; restore driver availability on COMPLETED/CANCELLED.
- T5: Flutter `SocketService` tracks rooms, joins on connect, rejoins after reconnect; stop sending `totalPrice`.
- T6: Update `estado-general-del-proyecto.md` and `AppTsOs/docs/api-endpoints.md`; replace the default Flutter counter test.

Route evidence: no Writer trigger (the units are sequential and depend on shared files `services.service.ts` and `services.controller.ts`), so everything runs inline.

## Log

- L1 (2026-12-15): "puedes dejar estables esos 5 punto y ya no hace falta acelerarnos por salir solo es dejarlo medianammente funcional"
