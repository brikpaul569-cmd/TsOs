# Estado General del Proyecto — Trasteos Express

> Última actualización: Sprint 9 — Ponytail Hardening aplicado.

---

## Resumen del Proyecto

**Trasteos Express (TsOs)** es una plataforma de mudanzas bajo demanda para el mercado colombiano, tipo Uber/DiDi. Permite solicitar, cotizar, asignar, ejecutar y monitorear servicios de trasteo en tiempo real.

La solución está dividida en tres partes:

- `AppTsOs/apps/backend/` — Backend NestJS + MongoDB/Mongoose, JWT, roles, WebSockets Socket.IO y motor de asignación por lotes.
- `trasteos_express_frontend/` — App móvil Flutter con BLoC/Cubit, GetIt, Dio, go_router, Google Maps y socket_io_client.
- `AppTsOs/packages/shared/` — Librería TypeScript compartida con enums, interfaces y contratos de eventos WebSocket.

---

## Estado Real por Módulo (lo que existe en el código hoy)

### Backend — `AppTsOs/apps/backend`

#### Implementado y funcional

| Módulo | Estado |
|--------|--------|
| Auth JWT (registro cliente, registro conductor, login, roles) | ✅ Completo |
| Modelo de conductor (vehículo, placa, rating, aprobación, disponibilidad) | ✅ Completo |
| Colección `driver_locations` con índice `2dsphere` + TTL 300s | ✅ Completo |
| Creación de servicios con GeoJSON origin/destination | ✅ Completo |
| Inventario estructurado (rooms, largeItems, boxes, fragile, stairs, floors) | ✅ Completo |
| Evidencia multimedia solo en ejecución/disputa (sin fotos en oferta inicial) | ✅ Completo |
| `helpersCount` (0, 1, 2) en schema, DTO y cotización | ✅ Completo |
| Cotización dinámica COP: base + km + minutos + ayudantes + hora pico | ✅ Completo |
| Fórmula hora pico con `Intl` / `America/Bogota` (sin offset manual) | ✅ Completo — Ponytail fix |
| Enum `ServiceStatus` con 12 estados canónicos + legacy map | ✅ Completo |
| Motor de asignación por lotes (`runAssignmentCascade`, 3 radios: 3/6/12 km) | ✅ Completo |
| Operación atómica `findOneAndUpdate` para evitar doble asignación | ✅ Completo |
| **Cron de reconciliación cada 10s** (`@nestjs/schedule`) | ✅ Completo — Ponytail fix |
| `onModuleInit` reconcilia servicios colgados al arrancar | ✅ Completo — Ponytail fix |
| Eventos WebSocket granulares (oferta, lote, expiración, excepción) | ✅ Completo |
| `ServicesGateway` — salas por `serviceId` y `driver:<id>` | ✅ Completo |
| Actualización de ubicación del conductor → `driver_locations` | ✅ Completo |
| Google Directions API en backend con `URLSearchParams` (key fuera de URL) | ✅ Completo — Ponytail fix |
| `response.ok` + `data.status` verificados en todas las llamadas a Google | ✅ Completo — Ponytail fix |
| Fallback Haversine cuando no hay API key (listo para cuando se active billing) | ✅ Completo |
| Upload de documentos: `fs.promises.writeFile` (no bloqueante) | ✅ Completo — Ponytail fix |
| Upload S3 con error explícito (sin swallow silencioso) | ✅ Completo — Ponytail fix |
| Swagger con `@ApiProperty` | ✅ Completo |
| `@trasteos/schedule` instalado y registrado en `ServicesModule` | ✅ Completo |

#### Pendiente de implementar en backend

- [ ] Caché de cotizaciones por par origen-destino-vehículo (reduce llamadas a Directions API).
- [ ] Endpoint `/health` para warm-up en Render.
- [ ] Tests unitarios: cotización, hora pico, transiciones de estado, concurrencia de aceptación.
- [ ] Panel administrativo web (en STOP — ver ADR-2).

---

### Frontend — `trasteos_express_frontend`

#### Implementado y funcional

| Feature | Estado |
|---------|--------|
| Login y registro (cliente y conductor diferenciado) | ✅ Completo |
| `AuthCubit` con JWT en `flutter_secure_storage` | ✅ Completo |
| `SocketService` + `SocketCubit` con streams reactivos | ✅ Completo |
| **Reconexión automática WebSocket** (`enableReconnection`, delay 2-10s) | ✅ Completo — Ponytail fix |
| `HomeScreen` con lógica por rol | ✅ Completo |
| `TrackingMapScreen` con mapa, stepper, badge de conexión, info conductor | ✅ Completo |
| Estados terminales de excepción en stepper (`noDriversAvailable`, `canceledByTimeout`) | ✅ Completo |
| Enum Dart `ServiceStatus` — 12 estados + `isTerminal` + `displayLabel` | ✅ Completo |
| `RequestServiceScreen` — 3 pasos: ruta/detalles, inventario, cotización | ✅ Completo |
| Selector de ayudantes (0, 1, 2) en solicitud | ✅ Completo |
| Cotización real desde backend con desglose COP | ✅ Completo |
| `POST /services` + `POST /services/:id/start-driver-search` conectados | ✅ Completo |
| **`DriverOfferScreen` conectada a `POST /services/:id/driver-response`** | ✅ Completo — Ponytail fix crítico |
| Countdown 15s en oferta del conductor | ✅ Completo |
| Botones aceptar/rechazar con loading state y manejo de error 400 | ✅ Completo — Ponytail fix |
| Rechazo fire-and-forget al backend cuando conductor rechaza | ✅ Completo |
| `_extractErrorMessage` usando `DioException` tipado (sin dynamic cast) | ✅ Completo — Ponytail fix |
| `MapCubit` con debounce 500ms para autocompletado | ✅ Completo |
| Polilínea de ruta desde backend (cuando API key activa) | ✅ Preparado |
| Cámara del mapa se ajusta a `LatLngBounds` | ✅ Completo |
| `go_router` con rutas: `/login`, `/register`, `/home`, `/tracking/:id`, `/request-service`, `/driver-offer` | ✅ Completo |
| GetIt + injectable DI | ✅ Completo |

#### Pendiente de implementar en frontend

- [ ] Conectar `SocketCubit` para redirigir automáticamente al conductor a `DriverOfferScreen` al recibir `driver:offerReceived`.
- [ ] UI de búsqueda por lotes: mostrar "Buscando en radio de 3km", "Expandiendo búsqueda…" según eventos `service:batchExpanded`.
- [ ] `largeItems` en formulario de inventario (actualmente hardcoded `[]`).
- [ ] Evidencia fotográfica durante ejecución (LOADING, UNLOADING, DAMAGE, DISPUTE).
- [ ] Activación de disponibilidad del conductor (botón funcional, no "próximamente").
- [ ] Publicación de ubicación del conductor con throttling.
- [ ] Calificación al finalizar servicio.
- [ ] Notificaciones push FCM.

---

### Paquete compartido — `AppTsOs/packages/shared`

#### Estado actual

```typescript
// 12 estados canónicos implementados:
export enum ServiceStatus {
  CREATED, SEARCHING_DRIVER, DRIVER_ASSIGNED, DRIVER_ACCEPTED,
  DRIVER_ARRIVED, LOADING, IN_TRANSIT, UNLOADING, COMPLETED, CANCELLED,
  NO_DRIVERS_AVAILABLE, CANCELED_BY_TIMEOUT,
  // Legacy (normalizados al arrancar):
  PENDING, SEARCHING, ASSIGNED, ON_WAY, ARRIVED, DELIVERED
}
```

Interfaces WebSocket (`SocketServerToClientEvents`, `SocketClientToServerEvents`) completas con todos los eventos de oferta, lote y estado.

---

## Google Maps — Estado y Plan

### Estado actual

| Componente | Estado |
|------------|--------|
| `MapsService` en backend (autocomplete, placeDetails, directions) | ✅ Implementado, preparado para API key |
| `MapsController` en backend con rutas REST protegidas por JWT | ✅ Implementado |
| `MapsRemoteDatasource` en Flutter | ✅ Implementado |
| `MapCubit` con debounce, marcadores, polilínea, bounds | ✅ Implementado |
| SDK `google_maps_flutter` en `pubspec.yaml` | ✅ Instalado |
| `geolocator` + `permission_handler` en `pubspec.yaml` | ✅ Instalado |
| **API key activa en GCP** | ⏳ Pendiente — requiere activar Billing en GCP |
| Render del mapa en app | ⚠️ Plano hasta activar Billing |

### Bloqueo actual

El Maps SDK for Android ya está habilitado en Google Cloud. El único bloqueo es **activar la cuenta de facturación en GCP** para usar el crédito gratuito de $200 USD/mes. Sin ello, el mapa renderiza en gris.

### Qué pasa cuando actives el Billing

No se necesita cambiar código. Solo agregar `GOOGLE_MAPS_API_KEY=<tu-key>` al `.env` del backend:

1. **Backend** — `MapsService` detecta la key automáticamente:
   - `autocomplete` devuelve sugerencias reales de Places API (Colombia, idioma español).
   - `getDirections` devuelve polilínea y tiempo con tráfico real.
   - `getRouteMetrics` en cotización usa Directions en lugar de Haversine.
   - Todos los endpoints verifican `response.ok` + `data.status === 'OK'` y loguean cualquier error de billing.

2. **Flutter** — Sin cambios de código:
   - `MapCubit` ya consume las polilíneas y las dibuja.
   - La cámara ya usa `LatLngBounds` para encuadrar la ruta.
   - El autocompletado en `HomeScreen` ya tiene debounce de 500ms.

3. **Para Flutter Maps SDK** — Agregar la key en:
   - Android: `android/app/src/main/AndroidManifest.xml` → `<meta-data android:name="com.google.android.geo.API_KEY" android:value="TU_KEY"/>`
   - iOS: `ios/Runner/AppDelegate.swift` → `GMSServices.provideAPIKey("TU_KEY")`

### Seguridad de la API key

- La key **nunca va en el bundle Flutter**. Está solo en el backend.
- Todas las llamadas a Google se hacen server-side con `URLSearchParams` (la key no aparece en logs de request-line).
- Configurar alertas de presupuesto en GCP: $5 USD dispara email antes de incurrir en cobros reales.

---

## Sprints completados

| Sprint | Objetivo | Estado |
|--------|----------|--------|
| 1 | Refactor backend, módulos NestJS, shared package, JWT, roles | ✅ |
| 2 | Modelo conductor, vehículo, aprobación, disponibilidad | ✅ |
| 3 | Estados avanzados, normalización legacy, validación de transiciones | ✅ |
| 4 | WebSockets, salas por servicio, eventos granulares, ubicación | ✅ |
| 5 | Frontend Flutter: BLoC/Cubit, GetIt, go_router, Dio, JWT storage | ✅ |
| 6 | Pantallas auth, Home por rol, TrackingMap, stepper, WebSocket en Flutter | ✅ |
| 7 | Motor de asignación por lotes, operación atómica, cascada de radios | ✅ |
| 8 | Cotización dinámica COP, hora pico, inventario estructurado, evidencia, ayudantes | ✅ |
| 9 (Ponytail) | Cron reconciliación, timezone fix, maps safety, driver offer conectado, socket reconnect, error handling | ✅ |

## Sprint actual — Sprint 10

**Objetivo:** Conectar el flujo completo conductor en tiempo real y preparar demo.

Prioridades:
1. Redirigir automáticamente al conductor a `DriverOfferScreen` al recibir `driver:offerReceived` por WebSocket.
2. UI de búsqueda por lotes en el lado del cliente (eventos `service:batchExpanded`).
3. Activación de disponibilidad del conductor (botón funcional).
4. Publicación de ubicación del conductor con throttling.
5. Endpoint `/health` para warm-up de Render.
6. Activar Billing en GCP para desbloquear Google Maps.

---

## Pendientes globales

### Tests (ninguno implementado aún)
- Tests unitarios: cotización, hora pico, `helpersCount`, transiciones de estado.
- Tests de concurrencia: aceptación simultánea de N conductores.
- Tests de integración: búsqueda geoespacial, WebSocket, cron de reconciliación.
- Tests Flutter: parseo de estados, UI de excepciones.

### Panel administrativo (EN STOP)
Web SPA separada (Vercel/Netlify) consumiendo la API con rol `ADMIN`. No iniciar hasta que el flujo cliente-conductor esté validado en demo.

---

## Observaciones técnicas vigentes

- El cron de reconciliación corre cada 10s y también en `onModuleInit`. Render puede dormir el proceso, pero al despertar los servicios colgados se cierran en el primer ciclo del cron.
- La API key de Google nunca va en el cliente ni en query strings. Toda la integración es server-side.
- `driver_locations` con TTL de 300s garantiza que no se asignen conductores con ubicación stale. La colección es la fuente de verdad geoespacial, no `users.lastLocation`.
- `largeItems` está modelado en backend y schema, pero el formulario Flutter todavía lo hardcodea como `[]`. Es YAGNI temporal — conectar cuando el producto valide que los usuarios necesitan ese nivel de detalle.
- Los warnings de `withOpacity` deprecated en Flutter son del SDK 3.7 y no afectan funcionalidad. Migrar a `.withValues()` en un sprint de pulido.
