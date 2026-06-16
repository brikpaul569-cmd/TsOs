# Architecture Blueprint — Trasteos Express (TsOs)

> Última actualización: Sprint 9 — Ponytail Hardening. Estado refleja el código real.

---

## Executive Summary

Trasteos Express es una plataforma de mudanzas bajo demanda tipo Uber/DiDi para el mercado colombiano. Backend NestJS + MongoDB, app móvil Flutter (clientes y conductores) y panel administrativo web separado (en STOP hasta validar el MVP).

Arquitectura: **Modular Monolith en NestJS** con WebSockets Socket.IO, colección geoespacial `driver_locations` con TTL, motor de asignación por lotes con cron de reconciliación, y Google Maps server-side con fallback Haversine mientras el billing de GCP no esté activo.

---

## Stack tecnológico

| Capa | Tecnología | Estado |
|------|-----------|--------|
| App móvil | Flutter + Dart | ✅ Implementado |
| Estado móvil | flutter_bloc / Cubit | ✅ Implementado |
| Navegación | go_router | ✅ Implementado |
| DI móvil | get_it | ✅ Implementado |
| HTTP móvil | Dio + interceptor JWT | ✅ Implementado |
| Tiempo real móvil | socket_io_client (reconexión automática) | ✅ Implementado |
| Mapas móvil | google_maps_flutter | ✅ SDK instalado, render activo cuando billing GCP activo |
| Ubicación | geolocator + permission_handler | ✅ Instalado |
| Storage JWT | flutter_secure_storage | ✅ Implementado |
| Backend | NestJS (Node.js) | ✅ Implementado |
| Base de datos | MongoDB + Mongoose | ✅ Implementado |
| Auth | JWT + Passport | ✅ Implementado |
| Tiempo real backend | Socket.IO | ✅ Implementado |
| Validación | class-validator + class-transformer | ✅ Implementado |
| Contratos compartidos | @trasteos/shared (TS) | ✅ Implementado |
| Cron jobs | @nestjs/schedule | ✅ Instalado y activo |
| Google Directions API | Backend, server-side, key en URLSearchParams | ✅ Implementado — activa con billing |
| Google Places API | Backend, server-side | ✅ Implementado — activa con billing |
| Fallback cotización | Haversine + 25 km/h | ✅ Activo mientras no hay API key |
| Deploy backend (demo) | Render (free tier) | Pendiente deploy |
| Deploy DB (demo) | MongoDB Atlas M0 | Pendiente config |
| Push notifications | Firebase FCM | Pendiente — Sprint 6 |
| Panel admin | SPA web separada | EN STOP |

---

## Diagrama de arquitectura

```
┌─────────────────────────────────────┐
│         Apps Móviles Flutter        │
│  ┌─────────────┐  ┌──────────────┐  │
│  │  App Cliente │  │ App Conductor│  │
│  └──────┬──────┘  └──────┬───────┘  │
└─────────┼────────────────┼──────────┘
          │ HTTPS REST      │ HTTPS REST
          │ WebSocket ←────►│ WebSocket
          ▼
┌─────────────────────────────────────────────┐
│           Backend NestJS — Render           │
│                                             │
│  ┌──────┐ ┌───────┐ ┌──────────────────┐   │
│  │ Auth │ │ Users │ │     Services      │   │
│  └──────┘ └───────┘ │  ┌────────────┐  │   │
│                     │  │ Assignment  │  │   │
│  ┌───────┐          │  │ Engine     │  │   │
│  │ Maps  │          │  │ (cascade + │  │   │
│  │ Svc   │          │  │  cron 10s) │  │   │
│  └───┬───┘          │  └────────────┘  │   │
│      │              │  ┌────────────┐  │   │
│      │              │  │   Quote    │  │   │
│      │              │  │  Engine    │  │   │
│      │              │  └────────────┘  │   │
│      │              └──────────────────┘   │
│      │                      │              │
│      │              ┌───────────────┐      │
│      │              │ ServicesGateway│      │
│      │              │   (Socket.IO) │      │
│      │              └───────────────┘      │
└──────┼──────────────────────┼──────────────┘
       │                      │
       ▼                      ▼
┌────────────┐    ┌────────────────────────┐
│ Google     │    │   MongoDB Atlas M0     │
│ Places API │    │                        │
│ Directions │    │  users  services       │
│ (billing)  │    │  driver_locations      │
└────────────┘    │  (TTL 300s, 2dsphere)  │
                  └────────────────────────┘
```

---

## Modelo de datos — Entidades clave

### Service
```typescript
{
  userId: string,          // cliente
  driverId?: string,       // conductor (asignado después)
  origin: GeoJSON Point,
  destination: GeoJSON Point,
  originAddress: string,
  destinationAddress: string,
  status: ServiceStatus,   // 12 estados canónicos
  vehicleType: ServiceType,
  totalPrice: number,      // COP, redondeado al millar
  helpersCount: 0 | 1 | 2,
  inventory: {
    rooms, largeItems[], boxesEstimated,
    hasFragileItems, hasStairsOrigin, hasStairsDestination,
    floorOrigin?, floorDestination?, elevatorOrigin?, elevatorDestination?
  },
  evidence: Array<{ type, url, uploadedBy, uploadedAt, note? }>,
  assignment: {
    strategy: 'BATCH_NEAREST',
    batchSize: 3, batchTimeoutSeconds: 15, maxSearchSeconds: 55,
    currentBatch, currentRadiusMeters, activeOfferBatchId?,
    offeredDriverIds[], rejectedDriverIds[], expiredDriverIds[],
    startedAt?, lastBatchAt?, expiresAt?
  },
  acceptedAt?: Date
}
```

### DriverLocation (colección ligera)
```typescript
{
  driverId: ObjectId,  // único por conductor
  location: GeoJSON Point,  // índice 2dsphere
  heading: number,
  speed: number,
  isActive: boolean,
  updatedAt: Date  // TTL 300s — se borra solo si el conductor no publica
}
```

### User (conductor)
```typescript
{
  name, email, phone, role: 'DRIVER',
  vehicleType, vehiclePlate, vehicleBrand, vehicleColor, cargoCapacity,
  vehicle: { plate, brand, model },
  available: boolean,   // disponible para recibir ofertas
  isApproved: boolean,  // aprobado por admin
  isActiveDriver: boolean,
  rating: number,
  documents: Array<{ filename, url, type, uploadedAt, verified }>,
  lastLocation: GeoJSON Point  // snapshot baja frecuencia (no para búsqueda)
}
```

---

## Architecture Decision Records

### ADR-1: Modular Monolith (no microservicios)
**Status:** Accepted — un solo desarrollador, dominio fuertemente acoplado.

Un módulo NestJS por dominio (`Auth`, `Users`, `Services`, `Maps`) da límites claros y testabilidad sin el overhead operativo de microservicios. La asignación por lotes requiere baja latencia interna — partirla añadiría latencia y complejidad sin beneficio real al volumen actual.

### ADR-2: Panel administrativo como web SPA separada (EN STOP)
**Status:** Accepted — en STOP hasta validar flujo cliente-conductor.

El panel va en un repo y deploy independientes (Vercel/Netlify), consumiendo la misma API con rol `ADMIN`. Nunca en el bundle de la app móvil — aisla superficie de ataque y rutas administrativas.

### ADR-3: `driver_locations` separada con TTL
**Status:** Accepted — implementado.

Escribe ubicaciones en vivo en una colección ligera con índice `2dsphere` y TTL de 300s. Desacarga `users` de escrituras de alta frecuencia. El TTL garantiza que conductores sin conexión no reciban ofertas.

### ADR-4: Cron de reconciliación + operación atómica
**Status:** Accepted — implementado en Sprint 9.

- `findOneAndUpdate` atómico en aceptación de oferta previene doble asignación.
- `@Cron(EVERY_10_SECONDS)` + `onModuleInit` detectan servicios `SEARCHING_DRIVER` con `expiresAt` vencido y los cierran como `CANCELED_BY_TIMEOUT`. Resiliente a cold starts de Render.

### ADR-5: Google APIs server-side con fallback Haversine
**Status:** Accepted — implementado.

Todas las llamadas a Google (Directions, Places, Autocomplete) se ejecutan desde el backend:
- La API key nunca va en el cliente ni en query strings de URL.
- `response.ok` + `data.status === 'OK'` verificados — errors de billing se loguean en vez de pasar silenciosos.
- Sin API key: Haversine + 25 km/h urbano como fallback para cotización.
- Sin API key: autocompletado y polilínea retornan vacío/null gracefully.
- **Activar: solo agregar `GOOGLE_MAPS_API_KEY` en `.env` del backend + key del SDK en AndroidManifest/AppDelegate.**

### ADR-6: BLoC/Cubit (no migrar a Riverpod)
**Status:** Accepted — mantener el stack actual.

El proyecto tiene BLoC/Cubit funcionando, con `SocketCubit`, `AuthCubit` y `MapCubit` ya integrados. Migrar a Riverpod introduce riesgo de regresión sin ganancia funcional al volumen actual. Si en el futuro se necesita estado más reactivo en el mapa, se puede añadir Riverpod solo en esa feature sin tocar el resto.

---

## Infraestructura demo (costo cero)

| Componente | Servicio | Notas |
|-----------|----------|-------|
| Backend NestJS | Render Free | WebSockets soportados. Se duerme tras 15 min inactividad |
| Base de datos | MongoDB Atlas M0 | 512MB, índices geoespaciales incluidos |
| Panel admin (futuro) | Vercel o Netlify Free | Cuando se retome |
| Push (futuro) | Firebase FCM Free | Sin límite práctico para demo |

### Advertencias Render free tier
1. **Cold start ~30-50s.** Antes de una demo: llamar `/health` 1 minuto antes.
2. **WebSockets se caen al dormir.** Mitigado: `socket_io_client` tiene reconexión automática activada (delay 2-10s).
3. **Timers en memoria se pierden al reiniciar.** Mitigado: cron de reconciliación cada 10s + `onModuleInit`.
4. **MongoDB M0:** `findOneAndUpdate` atómico funciona. No usar transacciones multi-documento.

---

## Plan Google Maps — Activación cuando billing esté listo

### Qué se necesita
1. Activar cuenta de facturación en GCP (usar crédito $200 USD/mes).
2. Habilitar: Maps SDK for Android, Maps SDK for iOS, Places API, Directions API.
3. Agregar `GOOGLE_MAPS_API_KEY=AIza...` en `AppTsOs/.env`.
4. Agregar key en `android/app/src/main/AndroidManifest.xml`:
   ```xml
   <meta-data android:name="com.google.android.geo.API_KEY" android:value="TU_KEY"/>
   ```
5. Agregar key en `ios/Runner/AppDelegate.swift`:
   ```swift
   GMSServices.provideAPIKey("TU_KEY")
   ```
6. Configurar alerta de presupuesto en GCP a $5 USD.

### Qué funciona automáticamente sin más cambios
- Mapa renderiza en Android e iOS (reemplaza el fondo gris).
- Autocomplete de direcciones en `HomeScreen` retorna sugerencias reales.
- Polilínea de ruta se dibuja en el mapa de tracking.
- Cotización usa distancia y tiempo con tráfico real (Directions API).
- `MapCubit` ya tiene el debounce 500ms activo para controlar costos.

### Restricciones de seguridad que ya están aplicadas
- La key **nunca va en el bundle Flutter** — todo es server-side.
- La key no aparece en logs de Render — se pasa via `URLSearchParams`, no concatenada en la URL.
- `response.ok` + `data.status` verificados — si el billing se agota, se cae al fallback Haversine con log, no falla silenciosamente.
