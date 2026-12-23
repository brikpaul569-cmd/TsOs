# Cover what client and driver need when something goes wrong

Objective: close the gaps found in the user experience review, one phase at a time. Branch: `feat/client-cancellation` (base `develop`). Delivery: `ask-on-risk`. Runners: `npm test`, `npm run test:e2e` (backend); `flutter test`, `flutter analyze` (app).

## Specs

- **S1** (user, 2026-12-22): "si empecemos con esa fases con mucho cuidado para solventar todo esto", answering "¿Empiezo por la cancelación del cliente y los datos de contacto para el conductor?"
- **S2**: the client can cancel their own trip. Assumption: until loading starts; from `LOADING` on, their things are in the truck and they must settle it with the driver.
- **S3**: cancelling frees the driver, withdraws pending offers and tells the driver at once. It must hold when it coincides with an acceptance, a driver step or an offer round.
- **S4**: the driver sees the client's name and phone and can call. Assumption: only while the trip is active.
- **S5** (user, 2026-12-22): "seria 80 mil pesos colombiano aparte del acarreo es decir si es un ayudante y cantidad de pisos pero eso es un promedio". Chosen rule: "Se mantiene la tarifa del ayudante y cada piso de escaleras suma 17.500 por ayudante." Example: medium vehicle, one helper, third floor without elevator: 45.000 + 2 × 17.500 = 80.000. Assumptions: floor 1 is street level; pickup and delivery add up; without helpers nothing is charged because nobody is hired to carry.
- **S6**: the client lists large items and leaves notes. The driver sees floors and large items before accepting, and the notes only afterwards, since they may hold personal details. Large items do not change the price.
- **S7** (user, 2026-12-22): "si porfa" to: "Con anticipación (recomendado): el cliente reserva y los conductores ven los trasteos programados y los aceptan días antes." Assumptions: 2 hours to 60 days ahead; priced for the time of the move; approved drivers with a suitable vehicle see an open list without exact address, client or notes; a booking does not take the driver off the market; two bookings of one driver are at least 4 hours apart; the driver can start up to 3 hours before and can give the booking back; without a driver 45 minutes before, the normal search runs every 5 minutes until 30 minutes past the time.
- **S8** (user, 2026-12-22): "puedes basarte en el flujo de uber masomenos ?", in answer to: payment method (cash, Nequi or Daviplata, chosen by the client, seen by the driver before accepting, receipt confirmed by the driver; paid directly between them), driver cancellation with a reason while the app looks for another driver, and mutual rating with stars and an optional comment. Assumptions: a no-show or a move that is not as described ends the trip; a vehicle or personal problem also takes the driver offline; rating can be skipped and is not editable.
- **S9** (user, 2026-12-22): "si dale", in answer to: clean up the end of the trip (it said completed three times), make the plate stand out on the driver card, shorten the request summary with the price detail folded, and complete the profile. Photos, welcome screen and dark mode are left for later; account deletion is its own task.
- **S10** (user, 2026-12-22): "si", in answer to: "Al eliminarla, borraría nombre, correo, teléfono y documentos, y conservaría los viajes sin esos datos para no dañar el historial de la otra persona. No se podría eliminar con un viaje en curso. ¿La construyo con esas reglas?" Assumptions: it asks for the password; pending requests are cancelled and booked moves return to the list; past trips keep only the area; stars stay but comments go; admins cannot delete themselves from the app.
- **S11** (user, 2026-12-22): "no podemos hacer esa prueba automatica desde aca desde mi maquina? y si es necesario crear la pantalla de admin y demas ?"
- **S12** (user, 2026-12-22): "si", in answer to: "¿Construyo ahora el envío de documentos del conductor (licencia, tarjeta de propiedad y SOAT), para que puedas verlos antes de aprobarlo?"
- **S13** (user, 2026-12-22): "Si dale vanos por esos puntos", in answer to the offer to build, without accounts or payments, the points 2 (location with the screen off, and resuming mid-trip), 5 (sending documents back with a reason), 6 (reporting a problem to the admin), 8 (changing the phone or the vehicle from the profile) and 9 (limit of trips left: 3 in 24 hours).
- **S14** (user, 2026-12-23): "Por ahora es dejar lo más listo posible todo no puedo probar ahorita pero que las hace falta a nivel de flujo y diseño?" and then "Si porfavor", in answer to the offer to start with the points 1 (search again or schedule when no driver was found), 2 (distances, sound and vibration in the offer), 3 (arrival time), 4 (longer history with dates), 5 (earnings of today and the week), 8 (welcome screen), 10 (4 steps instead of 9) and 11 (driver home, filled by 5).
- **S15** (user, 2026-12-23): "Si", in answer to the offer to build the second batch on a new local branch: photos of the cargo before and after, photo of the driver, and saved and recent addresses.

## Tasks

| ID | Specs | Route | Status |
|----|-------|-------|--------|
| T1 | S2-S4 | inline | done, 82ec598: backend cancellation and client contact |
| T2 | S2-S4 | inline | done, c8c9eeb: app cancellation, contact card and notice to the driver |
| T3 | S5-S6 | inline | done, cac5d16: backend stairs fare, item limits, notes, offer details |
| T4 | S5-S6 | inline | done, in the commit that adds this line: app access step, large items, notes, driver view |
| T5 | S7 | inline | done, 620f41c: backend scheduled services, open list, booking and fallback search |
| T6 | S7 | inline | done, in the commit that adds this line: app date choice, open list for drivers, booked trips |
| T7 | S8 | inline | done, cdc135b: backend payment method, driver cancellation, rating |
| T8 | S8 | inline | done, in the commit that adds this line: app payment choice, end of trip, driver cancellation, rating |
| T9 | S9 | inline | done, in the commit that adds this line: end of trip, driver card, request summary, profile with rating, vehicle and help |
| T10 | S10 | inline | done, in the commits that add this line: account deletion in the backend and the app |
| T11 | S11 | inline | done, in the commits that add this line: admin panel in the app, automatic full-trip test |
| T12 | S12 | inline | done, in the commits that add this line: drivers send three documents as photos, admins see them |
| T13 | S13 | inline | done on `feat/background-location` (2d87a7c): point 2 |
| T14 | S13 | inline | done on `feat/trust-and-corrections` (e9e057d and the commit that adds this line): points 5, 6, 8 and 9 |
| T15 | S14 | inline | done on `feat/flow-and-first-impression` (cf5ee8f server, next commit app) |
| T16 | S15 | inline | done on `feat/photos-and-places` (2b8c21f server, next commit app) |

Later phases, each to be agreed before it starts: push notifications (needs Firebase); password recovery and legal pages.

## Log

- L1 (2026-12-22): "en cuanto a experiencia de usuario que le hace falta a la app", then S1.
- Finding: the search cascade sends offers without checking that the trip is still being searched, so a trip cancelled during the lookup would still be offered.
- T1: `POST /services/:id/cancel` changes the status in one conditional write, so it cannot be lost to a simultaneous acceptance. The cascade now stops if the trip is no longer being searched. RED: 6 new e2e tests failed first. GREEN: 31 unit and 35 e2e tests, tsc clean.
- T2: events that arrive after a trip has ended are ignored. The driver app now joins its own room even when unavailable, since a driver on a trip always is. Tests written before the code but not run red. GREEN: 61 Flutter tests, analyzer clean.
- Not covered: with the app closed the driver is not told (needs push notifications). Cancelling is free and unlimited. The driver has no cancel button in the app, though the server allows it. Not tried on phones.
- Risk: item 4 (cancellation races with acceptance, driver steps and offers).
- Review of develop..f757f44 (native, high, granted): approved with no blockers and acknowledged. Two warnings fixed test-first in the next commit: repeating a cancellation now frees a driver whose release failed, and a late reply no longer reopens an ended trip. Not applicable: restarting a search without drivers, which the backend refuses. The offer errors shown to drivers were translated to Spanish.
- After the fixes: 31 unit, 36 e2e and 62 Flutter tests pass.
- T3-T4: the server computes the stairs fare for the quote and again on creation. Floors are capped at 60, items at 30 kinds and 50 each, names at 60 characters, notes at 300. Tests written first and seen failing in the backend; the app tests were written first but only run after the code. GREEN: 37 unit, 43 e2e and 66 Flutter tests, analyzer and tsc clean.
- The shared package changed: run `npm run build:shared` before starting the backend on another computer.
- Risk: item 3 (the quote and offer contracts gain fields; older apps keep working because the new fields are optional).
- T5-T6: backend tests written first and seen failing (10), then GREEN: 37 unit, 56 e2e. App tests were written after the code: 75 Flutter tests, analyzer clean. Not tried on physical phones.
- Without push notifications, a client only learns of a booking, or of its return, by opening the app.
- Risk: item 4 (simultaneous bookings and the every-minute search job).
- Native review of da8a0b1..3c67e7a: one critical finding (addresses without "#" reached the open list) fixed in 3c67e7a, then approved and acknowledged. Its warnings were fixed in the commit that adds this line: returned bookings are limited, no-shows are replaced after 10 minutes, repeated requests, unreadable dates, overlaps with a trip under way, revocation and room eviction. Not changed: the open list stops at the 50 soonest moves. One warning was wrong: each search already starts with empty driver lists. GREEN: 37 unit, 70 e2e, 75 Flutter.
- T7-T8: backend tests written first and seen failing (9), then GREEN: 37 unit, 79 e2e. App tests were written after the code: 81 Flutter tests, analyzer clean. Each search now has an identity, because an accepted and quickly abandoned trip left two of them running. Not tried on physical phones.
- Push notifications postponed by the user on 2026-12-22: they cannot create the Firebase project now.
- Risk: item 4 (a trip changes driver while the previous search is still finishing).
- Review of 9d18670..8454bf0 (risk, resilience, reliability): one blocker, a replaced search withdrew the new offer of a driver, fixed in 7ed9798, approved and acknowledged. Its warnings: a repeated driver cancellation failed, and it could unregister the live search (both reproduced and fixed); simultaneous ratings and the return to the list already worked and now have tests. Checks: 37 unit, 81 e2e.
- Open decision for the user: no limit on how many immediate trips a driver may accept and leave in a day.
- Risk: item 4 (registry of overlapping searches).
- Review of 7ed9798..eb1755c (resilience, reliability): one blocker, a driver given the trip back by an admin could not leave it again, reproduced and fixed in 219d091, approved and acknowledged. Accepted: if the server stops halfway through a driver cancellation, a repeated request does not redo the remaining steps.
- T9 on `feat/design-polish`: `GET /auth/me` returned only the token's data, so the rating shown was the one from the sign-in; it now returns the current profile and keeps `userId`, `email` and `role`. The price detail adds up to the total (the old "Tarifa base" left out distance and time). Tests written with the code, not run red. GREEN: 37 unit, 81 e2e, 82 Flutter. Seen only in rendered captures, not on a phone.
- Risk: none (`/auth/me` only gains fields and nothing used it yet; it answers 401 if the account no longer exists).
- Review of 219d091..e4efda8 (risk, reliability): approved with no blockers and acknowledged. Its warnings were fixed test-first in the commit that adds this line: a profile that arrives late no longer replaces another account's data or a newer change. 85 Flutter tests pass.
- Risk: none (local copy of the user's own profile).
- T10 on `feat/account-deletion`: closing the account is one write; erasing follows and is retried every minute until it finishes. Tokens of a deleted account are rejected on every request, which adds one lookup per request. Backend tests written first and seen failing (5), then two more for races and a storage failure written with the code. GREEN: 37 unit, 88 e2e, 86 Flutter, tsc and analyzer clean. Deleting files from S3 is not tried against a real bucket: it needs the `s3:DeleteObject` permission. Database backups are not covered.
- Risk: items 1 and 2 (deletes personal data for good; changes how sessions are checked).
- Review of af222da..4ea9e04 (risk, resilience, reliability): approved with no blockers and acknowledged. Four warnings reproduced and fixed test-first in the commit that adds this line: a guessable replacement email, failing deletions holding back the rest, comments written after the deletion, and a trip left behind by a failed request. S3 deletion now has unit tests with a stubbed client. Not applicable: a trip started while the account closes, since the driver is reserved first. 40 unit and 92 e2e tests pass.
- Risk: item 1 (what a deletion erases, and its retries).
- T11 on `feat/admin-panel`: admins approve and suspend drivers and cancel trips from the app. `npm run test:app` (from `AppTsOs`) runs the real app against the real server with a temporary database; only the map drawing, GPS and address search are replaced. The other side of each trip acts through the API, so two physical phones are still untested.
- The full-trip test found two defects, now fixed: messages covered the button below them after requesting and after rating. Its screenshots showed a third, also fixed: a chosen address showed its end instead of its start (test seen failing first). GREEN: 40 unit, 93 e2e, 90 Flutter tests and the full trip; analyzer and tsc clean.
- Not covered: drivers cannot send documents from the app, and admins only see the names of those stored.
- Risk: none (`GET /drivers/approved` is new and only for admins; existing routes keep their behavior).
- Review of acc11ff..e102f72 (risk, reliability): approved with no blockers and acknowledged. Fixed in the commit that adds this line: the full-trip test uses a free port, so it can never reach another server; it cleans up if Flutter is missing; admin cancellation has a cubit test.
- Risk: none (test tooling only).
- T12 on `feat/driver-documents`: each document is stored under a fixed name, so a new photo replaces the old one and account deletion erases them all. The server checks the bytes, not the declared type. Only admins can read a photo, and it is never cached. Backend tests seen failing first (5), then GREEN: 42 unit, 98 e2e, 96 Flutter tests and the full trip, which now sends and opens the documents. App tests were written after the code; they found a broken retry button.
- Assumption: missing documents do not block an approval; the admin is warned in the confirmation.
- Not covered: the real camera and gallery, a real S3 bucket, and reminders when a document expires. Without S3 the photos stay on the server's disk.
- Risk: item 2 (personal documents and who can see them).
- Review of e102f72..c7ee043 (risk, resilience, reliability): approved with no blockers and acknowledged. Fixed test-first in the commit that adds this line: the admin sees which photos changed after the approval, deletion also erases a photo the database never recorded, and a photo taken while Android closed the app is sent on return. Accepted: files sent through the older `POST /drivers/me/documents`, which no app uses, have no kind and are not listed. GREEN: 43 unit, 99 e2e, 98 Flutter tests and the full trip.
- Risk: item 2 (what is erased and shown of personal documents).
- T13 and T14: a driver keeps sharing the location behind other apps and after reopening mid-trip. The admin asks for another photo with a reason, only about the photo they saw. A new vehicle sends the driver back to review and frees their bookings; `PUT /drivers/me` no longer changes type or plate, which skipped that review (the app never used it). Either side reports a problem once per trip; a second report replaces the first. After leaving 3 accepted trips in 24 hours a driver gets no requests, but can still do what they booked.
- Backend tests seen failing first (7), then GREEN: 43 unit, 106 e2e, 109 Flutter tests; analyzer and tsc clean; the full trip now covers each point except the limit and the location. App tests of T14 were written after the code.
- Assumptions: every reason but those that end the trip counts for the limit; a document sent back does not suspend an approved driver.
- Not covered: the location on a real phone with the screen off; on Android 13 and later its notice may be hidden, because the app does not ask for the notifications permission; a report does not alert the admin outside the app.
- Risk: item 2 (who may drive) and item 3 (`PUT /drivers/me` accepts fewer fields).
- Review: c7ee043..d8602f2 did not fit the reviewer budget, so nothing ran. The server part alone, 2d87a7c..e9e057d (risk, resilience, reliability), was approved with no blockers and acknowledged; the app part and T13 were not reviewed. Fixed test-first (3 seen failing) in the commit that adds this line: resolving a report and approving a driver only apply to what the admin saw, the old vehicle's documents are flagged in the same update as the change, and the limits have an index. Accepted: the admin sees at most the 100 oldest open reports.
- Risk: item 2 (who may drive).
- T15: a search that found nobody can start again or move to a later date within 24 hours at the same price (`POST /services/:id/retry`). Offers and open moves carry distances. The app estimates the arrival with a route every 4 minutes, and by distance without one. Offers ring and vibrate through a small Android channel.
- Backend tests seen failing first (5), then GREEN: 43 unit, 111 e2e, 119 Flutter tests; analyzer and tsc clean; the full trip passes (4:02) and covers the welcome screen, searching again, the arrival time and the earnings. App tests were written with the code, not seen failing.
- Assumptions: trips completed before this change count as earnings on their agreed or request date; earnings are the price of the trips, paid or not.
- Not covered: the ringing on a real phone (it only compiles), and arrival times with real traffic.
- Risk: none (new endpoint and optional fields).
- T16: each side adds up to 6 photos before loading and 6 at the delivery (or within 24 hours); nobody can delete them, and they go away with the account of the client. The photo of the driver is one more reviewed document (`PHOTO`), shown to their clients unless it was sent back. Saved addresses live in the account; recent ones come from past trips. File storage moved to its own class without changing how documents are stored.
- Backend tests seen failing first (5), then GREEN: 43 unit, 116 e2e, 127 Flutter tests; analyzer and tsc clean; the full trip passes (4:15) and covers the cargo photos and the photo of the driver. App tests were written after the code.
- Not covered: the real camera, a real S3 bucket, and automatic removal of old photos. Drivers approved before this change are not asked for their photo. A photo is lost if Android closes the app behind the camera; it has to be taken again.
- Risk: item 2 (who can see private photos and addresses, and their removal).
- T16 review of the server commit (granted by the user; risk and reliability): 1 critical finding, real. Deleting the account while a photo was being uploaded left the file stored with no record of it. Fixed by removing that file by name, with a test seen failing first; 117 e2e pass. The app commit was not reviewed.
- T16 follow-up to the minor findings (not reviewed again): photos and driver documents are stored without the place where they were taken or any other metadata, keeping orientation and colors; a photo whose upload fails leaves no file; the test about storage locations now checks them. 48 unit, 118 e2e; also tried with a real JPEG. The full trip was run before these server changes.
