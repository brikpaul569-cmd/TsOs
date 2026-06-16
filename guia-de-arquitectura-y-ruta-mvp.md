# Guía de Arquitectura, Flujos y Estabilización del MVP — Trasteos Express

> Última actualización: Sprint 9 — Ponytail Hardening. Refleja el estado real del código.

---

## 1. Mapa del Proyecto — Dónde está cada cosa

### Backend y contratos compartidos (`AppTsOs/`)

| Archivo | Qué hace |
|---------|----------|
| `packages/shared/src/enums/service-status.enum.ts` | 12 estados canónicos + legacy map + `normalizeServiceStatus` |
| `packages/shared/src/socket-events.ts` | Interfaces de todos los payloads WebSocket |
| `apps/backend/src/app.module.ts` | Módulo raíz. Carga `.env`, conecta MongoDB Atlas (lazyConnection), registra módulos |
| `apps/backend/src/auth/` | JWT, registro cliente/conductor, login, roles, guards, Passport |
| `apps/backend/src/users/` | Perfil, vehículo, disponibilidad, rating, documentos (S3 o local async) |
| `apps/backend/src/maps/maps.service.ts` | Autocomplete, PlaceDetails, Directions — todos con `response.ok` y key via `URLSearchParams` |
| `apps/backend/src/maps/maps.controller.ts` | REST protegido por JWT: `/maps/autocomplete`, `/maps/place-details/:id`, `/maps/directions` |
| `apps/backend/src/services/schemas/service.schema.ts` | Schema MongoDB: origin/dest GeoJSON, inventory, evidence, helpersCount, assignment, totalPrice |
| `apps/backend/src/services/schemas/driver-location.schema.ts` | Schema ligero: location (2dsphere) + TTL 300s + índice único driverId |
| `apps/backend/src/services/services.service.ts` | **Núcleo del negocio**: cotización COP, hora pico (Intl), cascada de lotes, cron reconciliación, `findOneAndUpdate` atómico |
| `apps/backend/src/services/services.gateway.ts` | WebSocket Gateway: salas por serviceId y `driver:<id>`, todos los eventos de ciclo de vida |
| `apps/backend/src/services/services.module.ts` | Registra `ScheduleModule.forRoot()` para el cron |

### Frontend Flutter (`trasteos_express_frontend/lib/`)

| Archivo | Qué hace |
|---------|----------|
| `core/config/app_router.dart` | Rutas: `/login`, `/register`, `/home`, `/tracking/:serviceId`, `/request-service`, `/driver-offer` |
| `core/config/app_constants.dart` | URLs base (emulador/web), keys de storage, coordenadas Bogotá, timeouts |
| `core/enums/service_status.dart` | 12 estados + `isTerminal` + `displayLabel` + `fromString` con legacy map |
| `core/di/injection_container.dart` | GetIt: ApiClient, AuthCubit, SocketService, SocketCubit, MapCubit |
| `core/network/api_client.dart` | Dio con interceptor JWT (inyecta Bearer) + manejo 401 |
| `features/auth/` | Login, registro cliente/conductor, `AuthCubit`, repositorio, use cases |
| `features/socket/data/socket_service.dart` | Conexión WebSocket con JWT, reconexión automática (delay 2-10s), streams broadcast |
| `features/socket/presentation/cubit/socket_cubit.dart` | Estado socket: SocketConnected (lastServiceUpdate, lastDriverLocation, lastDriverOffer) |
| `features/maps/data/datasources/maps_remote_datasource.dart` | Llama a `/maps/autocomplete`, `/maps/place-details`, `/maps/directions` |
| `features/maps/presentation/cubit/map_cubit.dart` | Debounce 500ms, marcadores, polilínea, LatLngBounds, decodificador polyline propio |
| `features/maps/presentation/screens/tracking_map_screen.dart` | Mapa full-screen, panel de estado, stepper, badge de conexión, info conductor |
| `features/services/presentation/screens/request_service_screen.dart` | 3 pasos: ruta+detalles, inventario, cotización real del backend |
| `features/services/presentation/screens/driver_offer_screen.dart` | Cuenta regresiva 15s, llama a `POST /services/:id/driver-response`, maneja oferta tomada |

---

## 2. Flujos de negocio — Cómo funciona hoy

### A. Ciclo de vida del servicio

```
[CREATED]
    │
    ▼
[SEARCHING_DRIVER] ──(sin conductores)──► [NO_DRIVERS_AVAILABLE]
    │                                     [CANCELED_BY_TIMEOUT]
    ▼
[DRIVER_ASSIGNED] ──(timeout o cancelación)──► [CANCELED_BY_TIMEOUT]
    │
    ▼ (conductor acepta — findOneAndUpdate atómico)
[DRIVER_ACCEPTED]
    │
    ▼
[DRIVER_ARRIVED] → [LOADING] → [IN_TRANSIT] → [UNLOADING] → [COMPLETED]
                                                              (o CANCELLED en cualquier paso)
```

Estados terminales: `COMPLETED`, `CANCELLED`, `NO_DRIVERS_AVAILABLE`, `CANCELED_BY_TIMEOUT`.

### B. Motor de asignación por lotes

1. Cliente crea servicio → `POST /services` → estado `CREATED`.
2. Cliente confirma → `POST /services/:id/start-driver-search` → estado `SEARCHING_DRIVER`.
3. Backend ejecuta `runAssignmentCascade` (async, no bloquea el request):
   - Radio inicial: **3 km** → envía oferta a los 3 conductores más cercanos activos, aprobados, disponibles, con vehículo compatible.
   - Espera **15 segundos**.
   - Si nadie acepta → radio **6 km** → siguiente lote.
   - Si nadie acepta → radio **12 km** → último lote.
   - Si agota radios → `NO_DRIVERS_AVAILABLE`.
   - Si supera 55s total → `CANCELED_BY_TIMEOUT`.
4. **Cron de reconciliación** corre cada 10s: detecta servicios en `SEARCHING_DRIVER` con `assignment.expiresAt < now` y los cierra. Esto protege contra cold starts de Render.
5. Conductor acepta → `POST /services/:id/driver-response { accept: true }`:
   - `findOneAndUpdate` atómico verifica que `status == SEARCHING_DRIVER` y `driverId` no existe.
   - Solo el primero que llegue gana. El segundo recibe 400 y la app muestra "oferta ya tomada".

### C. Cotización dinámica

```
Precio = TarifaBase + (km × $/km) + (min × $/min) + (ayudantes × $/ayudante) + RecargoPico
```

| Vehículo | Base | /km | /min | /ayudante | Hora pico |
|----------|------|-----|------|-----------|-----------|
| SMALL | $18.000 | $3.800 | $350 | $35.000 | $8.000 |
| MEDIUM | $25.000 | $4.800 | $450 | $45.000 | $10.000 |
| LARGE | $35.000 | $6.200 | $600 | $55.000 | $15.000 |

**Hora pico** (calculada con `Intl` / `America/Bogota`, sin offset manual):
- Lunes a viernes: 6–9 AM y 5–8 PM.
- Sábados: 8 AM–12 M.

**Fuente de distancia/tiempo:**
- Con `GOOGLE_MAPS_API_KEY`: Directions API con tráfico real.
- Sin key (o error de billing): fallback Haversine + 25 km/h urbano. Loguea el motivo.

**Resultado redondeado** al millar superior en COP.

### D. Ubicaciones en vivo

- Conductor publica posición → `POST /services/driver/location`.
- Se escribe en `driver_locations` (colección ligera, TTL 300s, índice 2dsphere único por driverId).
- Si no publica en 5 min, MongoDB borra el registro automáticamente → no se asignan conductores con ubicación stale.
- Backend busca conductores con `$geoNear` sobre `driver_locations` (no sobre `users`).

### E. Google Maps — preparado para billing

El backend tiene tres endpoints de Maps listos:
- `GET /maps/autocomplete?input=...` — sugerencias de Places API (Colombia, español).
- `GET /maps/place-details/:placeId` — coordenadas + dirección formateada.
- `POST /maps/directions` — polilínea + distancia + tiempo con tráfico.

El Flutter tiene `MapCubit` que consume estos endpoints y dibuja marcadores, polilínea y ajusta la cámara. **Sin cambios de código al activar billing** — solo agregar `GOOGLE_MAPS_API_KEY` en `.env` del backend y la key del SDK en `AndroidManifest.xml` / `AppDelegate.swift`.

---

## 3. Ruta para completar el MVP demo

### Paso 1 — Activar Google Maps (cuando tengas billing)
```
# En AppTsOs/.env:
GOOGLE_MAPS_API_KEY=AIza...

# En android/app/src/main/AndroidManifest.xml dentro de <application>:
<meta-data android:name="com.google.android.geo.API_KEY" android:value="TU_KEY"/>

# En ios/Runner/AppDelegate.swift:
GMSServices.provideAPIKey("TU_KEY")
```
El resto funciona solo. Configura alerta de presupuesto en GCP a $5 USD.

### Paso 2 — Conectar flujo conductor en tiempo real
En `SocketCubit`, cuando `lastDriverOffer` llega con `event == 'driver:offerReceived'`, navegar a `/driver-offer` con `offerData`. Esto cierra el loop completo cliente→backend→conductor.

### Paso 3 — Activar disponibilidad del conductor
El endpoint `POST /services/driver/availability { available: true/false }` ya existe en el backend. El botón en `HomeScreen` solo necesita llamarlo y actualizar el estado local.

### Paso 4 — Publicar ubicación con throttling
En el lado del conductor, usar `geolocator` con `distanceFilter: 20` (metros) y llamar a `POST /services/driver/location` con las coordenadas y heading. No publicar más frecuente de cada 3s.

### Paso 5 — Warm-up de Render
Agregar endpoint `GET /health` que retorne `{ status: 'ok' }`. Llamarlo desde un cron externo (cron-job.org, UptimeRobot free) cada 14 minutos para que Render no duerma el backend durante una demo.

---

## 4. Tabla de intervención rápida

| Quieres cambiar... | Backend | Flutter |
|--------------------|---------|---------|
| Tarifas COP | `getColombiaRate` en `services.service.ts` | No requiere cambios |
| Franjas hora pico | `isColombiaPeakHour` en `services.service.ts` | No requiere cambios |
| Radios de búsqueda (km) | `assignmentRadiiMeters` en `services.service.ts` | No requiere cambios |
| Tamaño de lote (conductores por batch) | `assignmentBatchSize` en `services.service.ts` | No requiere cambios |
| Timeout por oferta (segundos) | `batchTimeoutMs` en `services.service.ts` | `_secondsLeft` en `driver_offer_screen.dart` |
| Nuevo estado de servicio | `service-status.enum.ts` + `validateStatusTransition` | `service_status.dart` + stepper en `tracking_map_screen.dart` |
| Campos del inventario | `CreateServiceDto` + `service.schema.ts` | `_buildStep2()` en `request_service_screen.dart` |
| Nuevo evento WebSocket | `socket-events.ts` + emitir en `services.gateway.ts` | Listener en `socket_service.dart` + handler en `socket_cubit.dart` |
| URL del backend | `.env` → `MONGODB_URI` / variable de red | `app_constants.dart` → `apiBaseUrl` y `socketUrl` |
| API key Google Maps | `.env` → `GOOGLE_MAPS_API_KEY` | `AndroidManifest.xml` + `AppDelegate.swift` |

---

## 5. Notas de seguridad y costos

- **API key de Google nunca en el cliente.** Solo en el backend. Ni en `.env` de Flutter, ni en el bundle APK.
- **Debounce 500ms** en autocompletado de Maps (ya implementado en `MapCubit`). Sin debounce, cada keystroke genera una llamada a Places API.
- **`response.ok` + `data.status`** verificados en todos los endpoints de Google. Si el billing se agota, se loguea y se usa el fallback — no falla silenciosamente.
- **Cron de reconciliación** cada 10s en el backend. Render puede dormir el proceso, pero al despertar los servicios colgados se cierran en el primer tick.
- **TTL 300s en `driver_locations`** — nunca se asigna un conductor con ubicación de hace más de 5 minutos.
