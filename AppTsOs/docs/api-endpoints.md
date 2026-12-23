# Endpoints del backend

Referencia breve de los contratos actuales. El detalle de cada campo está en Swagger (`/api-docs`), disponible solo cuando `NODE_ENV` no es `production`.

Salvo que se indique lo contrario, todos requieren `Authorization: Bearer <token>`. Las coordenadas son GeoJSON: `[longitud, latitud]`.

## Sistema

| Endpoint | Acceso | Descripción |
|---|---|---|
| `GET /health` | Público | Estado del servicio y de la base de datos |

## Autenticación

Límite: 20 solicitudes por minuto por cliente; al superarlo responde 429.

| Endpoint | Acceso | Descripción |
|---|---|---|
| `POST /auth/register` | Público | `name`, `email`, `password`, `phone`. 409 si el correo ya existe |
| `POST /auth/register-driver` | Público | Lo anterior más `vehicle` (`plate`, `brand`, `model`), `vehicleType`, `vehicleColor`, `cargoCapacity`. Queda pendiente de aprobación |
| `POST /auth/login` | Público | Devuelve `accessToken` y `user` |
| `GET /auth/me` | Sesión | Perfil actual, con los mismos campos que `user` al iniciar sesión, más `userId` |
| `PATCH /account` | Autenticado | Cambia el teléfono propio (`phone`) |
| `GET /account/places` | Sesión | Direcciones guardadas: `address`, `latitude`, `longitude` |
| `PUT /account/places` | Sesión | Las reemplaza por `places` (máximo 10) |
| `POST /account/delete` | Cliente o conductor | Elimina la cuenta propia con `password`. **No se puede deshacer.** 403 si la contraseña no es correcta, 409 con un trasteo en curso. Cancela lo que el cliente tenga pendiente y devuelve a la lista lo que el conductor reservó. Borra nombre, correo, teléfono, vehículo, documentos, ubicación, notas y comentarios. Los viajes quedan para la otra parte solo con la zona, y las estrellas siguen contando. Las sesiones abiertas dejan de servir. Si algo falla a mitad, se reintenta cada minuto |

## Servicios

| Endpoint | Acceso | Descripción |
|---|---|---|
| `POST /services/quote` | Sesión | Cotiza la ruta, el vehículo y los ayudantes. Con `floorOrigin`, `floorDestination`, `elevatorOrigin` y `elevatorDestination` suma 17.500 por ayudante y piso de escaleras (el piso 1 está a nivel de calle) |
| `POST /services` | Cliente | Crea el servicio. **El precio lo calcula el servidor**; cualquier `totalPrice` enviado se ignora. Los pisos y ascensores van en `inventory`; `notes` (300 caracteres) solo lo ve el conductor asignado. `paymentMethod`: `CASH` (por defecto), `NEQUI` o `DAVIPLATA`; el pago es directo entre las partes |
| `GET /services` | Sesión | Cliente: los suyos. Conductor: los asignados. Admin: todos |
| `GET /services/:id` | Participantes y admin | Servicio más `myRating` y el resumen `driver` (nombre, teléfono, vehículo, calificación). El conductor asignado recibe además `client` (nombre, teléfono) mientras el viaje está activo |
| `POST /services/:id/start-driver-search` | Dueño y admin | Inicia la búsqueda por radios. Repetirla no abre una segunda |
| `POST /services/:id/driver-response` | Conductor con oferta | `accept` (boolean). Solo un conductor puede ganar el servicio |
| `PATCH /services/:id/status` | Conductor asignado y admin | Avanza el viaje. 409 si el estado cambió entretanto |
| `POST /services/:id/photos` | Cliente y conductor del viaje | Foto de la carga (`file`, JPG o PNG, 10 MB). `BEFORE` en `DRIVER_ARRIVED` y `LOADING`; `AFTER` en `UNLOADING` y hasta 24 horas después de `COMPLETED`. Máximo 6 por persona y momento; no se pueden borrar. `GET /services/:id` las lista en `photos` |
| `GET /services/:id/photos/:photoId` | Participantes y admin | La foto, sin caché |
| `GET /services/:id/driver-photo` | Participantes y admin | Foto del conductor, sin caché. 404 si no la envió o se le pidió otra. `driver.photoAt` dice si hay |
| `POST /services/:id/retry` | Dueño | Cuando no se encontró conductor: busca de nuevo, o lo programa si lleva `scheduledAt`. Mantiene el precio; 409 si pasó más de un día |
| `GET /services/open` | Conductor aprobado | Trasteos programados sin conductor que su vehículo puede hacer. Solo muestra la vía principal y la localidad o municipio reconocidos, sin cliente ni notas |
| `POST /services/:id/book` | Conductor aprobado | Reserva un trasteo programado. 409 si ya no está disponible o hay otra reserva a menos de 4 horas |
| `DELETE /services/:id/book` | Conductor que lo reservó | Lo devuelve a la lista. No podrá volver a reservarlo, y con 3 devoluciones en 24 horas no podrá reservar otros. 409 si ya empezó |
| `POST /services/:id/cancel` | Dueño | Cancela antes de `LOADING`, libera al conductor y retira las ofertas. Repetirla no falla. 409 si la carga ya empezó o el viaje terminó |
| `POST /services/:id/driver-cancel` | Conductor asignado | Deja el viaje antes de `LOADING` con un `reason`. `VEHICLE_PROBLEM`, `PERSONAL_PROBLEM`, `TOO_FAR` y `OTHER` buscan otro conductor (los dos primeros además lo ponen fuera de línea). `CLIENT_NO_SHOW` (solo tras `DRIVER_ARRIVED`) y `NOT_AS_DESCRIBED` terminan el viaje. Repetirla no cambia nada |
| `POST /services/:id/payment-received` | Conductor asignado | Registra `paidAt` cuando el trasteo ya terminó. Repetirla no cambia nada |
| `POST /services/:id/rating` | Cliente y conductor del viaje | `stars` (1 a 5), `tags` y `comment` (300 caracteres) opcionales, solo tras `COMPLETED`. La primera calificación es la que cuenta. La otra parte solo ve el promedio |
| `POST /services/:id/assign-driver` | Admin | Asigna un conductor manualmente; el conductor debe confirmar |
| `POST /services/search-drivers` | Cliente | Conductores cercanos. `maxDistanceMeters` entre 1 y 50000 |
| `POST /services/driver/location` | Conductor | Publica su posición. **Caduca a los 5 minutos**: hay que reenviarla aunque no se mueva |

### Trasteos programados

Con `scheduledAt` (entre 2 horas y 60 días después) el servicio nace en `SCHEDULED` y no usa `start-driver-search`. Un conductor lo reserva (`BOOKED`) sin dejar de recibir otros viajes, salvo en las 3 horas previas, cuando puede empezarlo con `PATCH /services/:id/status` y `DRIVER_ACCEPTED`. Si el conductor no ha salido 10 minutos después de la hora, pierde la reserva y se busca otro. Sin reserva, desde 45 minutos antes se busca conductor cada 5 minutos; 30 minutos después de la hora termina en `NO_DRIVERS_AVAILABLE`.

Orden del viaje: `DRIVER_ASSIGNED → DRIVER_ACCEPTED → DRIVER_ARRIVED → LOADING → IN_TRANSIT → UNLOADING → COMPLETED`.

## Conductores

| Endpoint | Acceso | Descripción |
|---|---|---|
| `PATCH /drivers/me/availability` | Conductor | 403 si no está aprobado; 409 si tiene un viaje activo o dejó 3 viajes en 24 horas |
| `PUT /drivers/me/vehicle` | Conductor | Cambia `plate`, `brand`, `model`, `vehicleType` y `cargoCapacity` (opcional). La cuenta vuelve a revisión, se liberan sus reservas y debe reenviar tarjeta de propiedad y SOAT. 409 con un trasteo en curso |
| `GET /drivers/pending` | Admin | Conductores por aprobar |
| `GET /drivers/approved` | Admin | Conductores aprobados. `approvedAt` permite ver si un documento cambió después |
| `PUT /drivers/me/documents/:kind` | Conductor | Envía la foto (`file`, JPG o PNG, máximo 10 MB) de `LICENSE`, `OWNERSHIP_CARD`, `SOAT` o `PHOTO` (la cara del conductor, que verán sus clientes). Reemplaza la anterior |
| `GET /drivers/:id/documents/:kind` | Admin | La foto enviada. 404 si no existe |
| `PATCH /drivers/:id/documents/:kind` | Admin | Pide otra foto: `problem` (`BLURRY`, `EXPIRED`, `WRONG_DOCUMENT`, `DATA_MISMATCH`) y el `uploadedAt` de la que se revisó. 409 si el conductor ya la cambió |
| `PATCH /drivers/:id/approval` | Admin | Aprueba o revoca. Con `vehiclePlate`, responde 409 si el conductor ya cambió a otro vehículo que el que se revisó. Revocar lo retira de la búsqueda |

El primer administrador se crea en el servidor, desde `AppTsOs/apps/backend`:

```bash
ADMIN_EMAIL=admin@example.com ADMIN_PASSWORD='<12 o más caracteres>' npm run create-admin
```

## Problemas reportados

| Endpoint | Acceso | Descripción |
|---|---|---|
| `POST /services/:id/report` | Cliente o conductor del trasteo | `reason` y `details` opcional (500). Repetirlo reemplaza el anterior y lo vuelve a abrir. 409 si aún no tiene conductor |
| `GET /reports` | Admin | Los que faltan por resolver, con los datos de contacto de las dos partes |
| `PATCH /reports/:id` | Admin | `{ "resolved": true, "reportedAt": … }`, el del reporte que se vio. 409 si escribieron algo nuevo |

## WebSocket

La conexión exige el JWT en `auth.token`. El cliente se une con `joinService` (solo participantes) o `joinDriver` (solo el propio conductor) y debe volver a unirse tras cada reconexión.

- Sala del servicio: `serviceUpdated`, `driverAssigned`, `driverAccepted`, `driverArrived`, `loadingStarted`, `inTransit`, `unloadingStarted`, `serviceCompleted`, `driverLocation` (incluye `serviceId`), `service:batchExpanded`, `service:noDriversAvailable`, `service:canceledByTimeout`.
- `serviceUpdated` incluye en `event` lo que pasó: `driverCancelled`, `cancelledByDriver`, `paymentReceived`, `bookingReturned`.
- Sala del conductor: `serviceUpdated` con `event: cancelledByClient` si el cliente cancela, `driver:offerReceived` (con `pickupDistanceMeters`, `distanceInKm` y `estimatedMinutes`), `driver:offerExpired`, `driver:offerTaken`, `driver:availabilityChanged`.

## Prueba automática del viaje completo

Desde `AppTsOs`:

```
npm run test:app
```

Usa las pantallas reales de la app y este servidor, con una base de datos temporal y un puerto libre. No toca la base configurada en `.env`. Tarda unos tres minutos y necesita Flutter instalado.
