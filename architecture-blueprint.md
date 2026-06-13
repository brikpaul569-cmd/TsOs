# Architecture Blueprint — Trasteos Express (TsOs)

## Executive Summary

Trasteos Express es una plataforma de mudanzas bajo demanda tipo Uber/DiDi para el mercado colombiano, compuesta por un backend NestJS + MongoDB, una app móvil Flutter (clientes y conductores) y un futuro panel administrativo web separado. La decisión arquitectónica central es mantener un **Modular Monolith en NestJS** con WebSockets para tiempo real, separando físicamente la app móvil del panel administrativo, y desplegando el demo en infraestructura de tier gratuito (Render + MongoDB Atlas + Vercel) para validar el producto sin costo antes de invertir en escala.

---

## Recommended Architecture

### Patrón: **Modular Monolith (NestJS) + App Móvil Flutter + Panel Web Separado**

Esto es lo correcto para TsOs por razones concretas:

**Por qué Modular Monolith y NO Microservicios:**
- Eres **un solo desarrollador**. Microservicios te obligarían a gestionar despliegues independientes, comunicación entre servicios, consistencia distribuida y observabilidad multiservicio — overhead que mataría tu velocidad sin aportar valor a este volumen.
- El dominio de TsOs está fuertemente acoplado por naturaleza: un servicio toca usuarios, conductores, geolocalización, asignación y estados en una sola transacción lógica. Partir esto en microservicios introduciría latencia y complejidad en el flujo crítico de asignación por lotes.
- Tu backend **ya está modularizado** (`Auth`, `Users`, `Services`, `ServicesGateway`). Esa separación por módulos te da el 90% del beneficio de los microservicios (límites claros, testabilidad) sin el 100% del costo operativo.

**Por qué el panel administrativo es una web separada (como Uber/DiDi):**
- Uber/DiDi nunca mezclan la operación administrativa con la app del usuario final. El panel vive en navegador, en un repo y deploy independientes.
- Seguridad: aislar el panel reduce la superficie de ataque. Un cliente o conductor jamás debe tener acceso al código ni a las rutas administrativas en el bundle de su app.
- El panel lo operas **solo tú** desde un computador. No necesita ser móvil ni estar empaquetado en el binario de la app.
- **Decisión:** El panel administrativo queda en STOP por ahora. Cuando se retome, será una SPA (React o Flutter Web) consumiendo la misma API REST del backend, autenticada con rol `ADMIN`.

**Por qué Flutter para la app móvil:**
- Ya está construido, funciona, y con un solo codebase cubres Android e iOS. Para un dev solo, esto no es negociable.

---

## Technology Stack

| Layer | Technology | Reason |
|-------|-----------|--------|
| App Móvil | Flutter + Dart | Codebase único Android/iOS; ya implementado con BLoC/Cubit |
| Estado móvil | flutter_bloc / Cubit | Ya integrado; predecible y testeable |
| Navegación | go_router | Declarativa, soporta deep links para notificaciones |
| DI móvil | get_it + injectable | Ya integrado; desacopla dependencias |
| HTTP móvil | Dio | Interceptores para JWT y manejo de errores centralizado |
| Tiempo real móvil | socket_io_client | Compatible con el gateway Socket.IO del backend |
| Mapas | google_maps_flutter + flutter_polyline_points | Renderizado nativo + rutas reales (no líneas rectas) |
| Ubicación | geolocator + permission_handler | GPS con throttling y permisos |
| Storage seguro | flutter_secure_storage | JWT cifrado en keystore/keychain |
| Backend | NestJS (Node.js) | Modular, TypeScript, ya implementado |
| Base de datos | MongoDB + Mongoose | Geoespacial nativo (2dsphere), flexible para inventario estructurado |
| Auth | JWT + Passport | Stateless, ya implementado con roles |
| Tiempo real backend | Socket.IO | Salas por servicio, ya implementado |
| Validación | class-validator + class-transformer | DTOs robustos |
| Contratos compartidos | @trasteos/shared (TS) | Enums e interfaces sincronizados backend↔móvil |
| APIs externas | Google Directions + Places API | Distancia/tiempo real con tráfico para cotización |
| **Deploy backend (demo)** | **Render (free tier)** | Web service gratuito con Socket.IO soportado |
| **Deploy DB (demo)** | **MongoDB Atlas M0 (free)** | 512MB gratis, índices geoespaciales incluidos |
| **Deploy panel web (futuro)** | **Vercel / Netlify (free)** | Hosting SPA gratuito |
| Push notifications | Firebase Cloud Messaging | Gratis, integrable con Flutter |

---

## System Architecture Diagram

```mermaid
graph TB
    subgraph "Apps Cliente"
        ClientApp[App Móvil Cliente<br/>Flutter]
        DriverApp[App Móvil Conductor<br/>Flutter]
        AdminWeb[Panel Admin Web<br/>SPA - EN STOP]
    end

    subgraph "Backend - Render Free Tier"
        API[NestJS API REST<br/>JWT + Roles]
        WS[Socket.IO Gateway<br/>Salas por serviceId]

        subgraph "Módulos NestJS"
            Auth[Auth Module]
            Users[Users Module]
            Services[Services Module]
            Assignment[Assignment Engine<br/>Batch + Timeout]
            Quote[Quote Engine<br/>Distancia+Tiempo+Ayudantes]
        end
    end

    subgraph "Servicios Externos"
        Directions[Google Directions API]
        Places[Google Places API]
        FCM[Firebase Cloud Messaging]
    end

    subgraph "Datos - MongoDB Atlas M0"
        DBUsers[(users)]
        DBServices[(services)]
        DBLocations[(driver_locations<br/>TTL + 2dsphere)]
    end

    ClientApp -->|HTTPS REST| API
    DriverApp -->|HTTPS REST| API
    AdminWeb -.->|HTTPS REST| API

    ClientApp <-->|WebSocket| WS
    DriverApp <-->|WebSocket| WS

    API --> Auth
    API --> Users
    API --> Services
    Services --> Assignment
    Services --> Quote

    Quote -->|distancia/tiempo| Directions
    ClientApp -->|autocomplete| Places

    Assignment <-->|ofertas/aceptación| WS
    Assignment -->|push oferta| FCM
    FCM -->|notificación| DriverApp

    Users --> DBUsers
    Services --> DBServices
    Assignment --> DBLocations
    Users --> DBLocations
```

---

## Data Model Overview

**Entidades clave y relaciones (alto nivel):**

- **User** — Documento base con `role` (USER / DRIVER / ADMIN). Los conductores extienden con `vehicle`, `isApproved`, `isActiveDriver`, `rating`, `documents`. Contiene `lastLocation` (snapshot de baja frecuencia).

- **DriverLocation** (nueva, recomendada) — Colección ligera separada: `{ driverId, location, heading, speed, updatedAt, isActive }`. Índice `2dsphere` + TTL de 300s. **Esta es la fuente de verdad para búsquedas geoespaciales en vivo**, descargando a `users` de escrituras de alta frecuencia.

- **Service** — Entidad central. Contiene:
  - `clientId`, `driverId` (opcional hasta asignación)
  - `origin` / `destination` (GeoJSON Point)
  - `status` (12 estados canónicos, incluyendo `NO_DRIVERS_AVAILABLE` y `CANCELED_BY_TIMEOUT`)
  - `inventory` (estructurado, **sin fotos**)
  - `helpers` (`requestedCount`, `assignedCount`)
  - `quote` (desglose completo en COP)
  - `assignment` (sub-documento de cascada: `currentBatch`, `currentRadiusMeters`, `offeredDriverIds`, `rejectedDriverIds`, `expiredDriverIds`, `expiresAt`)
  - `evidence[]` (fotos **solo durante ejecución/disputa**)

**Relaciones:**
- `Service.clientId` → `User` (1:N — un cliente, muchos servicios)
- `Service.driverId` → `User` (1:N — un conductor, muchos servicios)
- `DriverLocation.driverId` → `User` (1:1 — único por conductor)

---

## Infrastructure & Deployment

### Demo / MVP — Costo Cero

| Componente | Servicio | Plan | Notas |
|-----------|----------|------|-------|
| Backend NestJS | **Render** | Free Web Service | Soporta WebSockets. ⚠️ **Se duerme tras 15 min de inactividad** (cold start ~30-50s) |
| Base de datos | **MongoDB Atlas** | M0 (free) | 512MB, suficiente para demo. Índices geoespaciales incluidos |
| Panel admin (futuro) | **Vercel** o **Netlify** | Free | Cuando se retome el panel |
| Push | **Firebase FCM** | Free | Sin límite práctico para demo |

**Recomendación firme:** Render para el demo. Es el que mejor soporta Socket.IO en free tier sin trucos. La alternativa es **Railway** (también gratis con créditos mensuales y sin sleep, pero con límite de horas).

### Advertencias críticas del free tier
1. **Cold start de Render:** El backend se duerme. Para una demo en vivo, haz un "warm-up" llamando un endpoint `/health` 1 minuto antes de presentar. Para producción, esto NO es aceptable — migrar a plan pago ($7/mes) o Railway.
2. **WebSockets + sleep:** Si el server duerme, las conexiones Socket.IO se caen. La app debe tener **reconexión automática** en `socket_service.dart` (socket_io_client ya lo soporta, actívalo explícitamente).
3. **MongoDB M0:** Sin réplicas dedicadas. No usar transacciones multi-documento complejas. La operación atómica `findOneAndUpdate` para aceptación SÍ funciona en M0.

### Escalabilidad
- El Modular Monolith escala vertical (más CPU/RAM) hasta varios miles de servicios/día sin problema.
- El cuello de botella temprano será el **Assignment Engine con timers en memoria**. Si Render reinicia el proceso, los timers de cascada se pierden. **Mitigación documentada abajo.**

---

## Key Risks & Mitigations

### Riesgo 1: Pérdida de timers de asignación en cold start / reinicio
El motor de asignación por lotes usa timers de 15s en memoria. Si Render duerme o reinicia el proceso durante una búsqueda activa, el servicio queda "colgado" en `SEARCHING_DRIVER` sin avanzar.

**Mitigación:**
- Persistir `assignment.expiresAt` y `assignment.lastBatchAt` en MongoDB (ya está en el modelo).
- Implementar un **cron job de reconciliación** (`@Cron` de `@nestjs/schedule`) cada 10s que detecte servicios en `SEARCHING_DRIVER` con `expiresAt` vencido y los transicione a `CANCELED_BY_TIMEOUT` o avance al siguiente lote. Esto hace el sistema resiliente a reinicios sin depender solo de timers en memoria.

### Riesgo 2: Doble asignación de conductor por concurrencia
Dos conductores aceptan la misma oferta en milisegundos.

**Mitigación:**
- Ya está resuelto en el diseño con `findOneAndUpdate` atómico filtrando por `status`, `driverId: {$exists:false}` y `activeOfferBatchId`. **Esto es correcto y debe respetarse rigurosamente.**
- Agregar test de concurrencia que dispare N aceptaciones simultáneas y verifique que solo 1 gana.

### Riesgo 3: Costos descontrolados de Google APIs
Cada keystroke en autocompletado y cada cotización golpea APIs pagas. Sin control, agotas la cuota gratuita y generas cobros.

**Mitigación:**
- **Debouncing de 400ms** en la barra de búsqueda Places (no buscar hasta que el usuario deje de escribir).
- **Cachear cotizaciones** por par origen-destino-vehículo durante X minutos en MongoDB.
- Mover la llamada a **Directions API al backend** (no al cliente) para controlar y cachear desde un punto único, y proteger la API key.
- Configurar **alertas de presupuesto en Google Cloud Console** en $5 USD.

---

## Recommended Next Steps

**Construir primero (cierra brechas críticas de producto):**

1. **Estados de excepción** — Agregar `NO_DRIVERS_AVAILABLE` y `CANCELED_BY_TIMEOUT` al enum compartido, `normalizeServiceStatus`, `validateStatusTransition` y al enum Dart. (Bajo riesgo, alto valor, desbloquea todo lo demás.)
2. **Limpieza de modelo de servicio** — Eliminar `furnitureImages` de creación, agregar `inventory` estructurado, `helpersCount` y modelo `evidence` para ejecución.
3. **Cotización dinámica** — Refactorizar fórmula con distancia + tiempo + ayudantes + hora pico. Integrar Directions API desde el backend.
4. **Motor de asignación por lotes** — Implementar cascada de 3 conductores / 15s con `findOneAndUpdate` atómico + cron de reconciliación.
5. **Eventos WebSocket de oferta** — `driver:offerReceived`, `offerExpired`, `offerTaken`, `service:batchExpanded`, etc.

**Construir después (UX premium):**

6. Integración completa Google Maps en Flutter (autocomplete, polylines, marcador animado).
7. Rediseño Home estilo DiDi (mapa full-screen + tarjeta flotante).
8. Push notifications con FCM.
9. Migración de ubicación viva a colección `driver_locations` con TTL.

**Diferir explícitamente:**

10. **Panel administrativo web** — EN STOP. Web SPA separada (Vercel) consumiendo la API con rol ADMIN. Retomar cuando el flujo cliente-conductor esté validado.

---

## Architecture Decision Records

### ADR-1: Modular Monolith en lugar de Microservicios

**Status**: Accepted

**Context**: TsOs es desarrollado por una sola persona y el dominio (servicios, asignación, geolocalización) está fuertemente acoplado en el flujo crítico.

**Decision**: Mantener un Modular Monolith en NestJS con módulos separados (`Auth`, `Users`, `Services`, `Assignment`, `Quote`).

**Rationale**: Con un solo desarrollador, microservicios introducirían overhead operativo (despliegues múltiples, consistencia distribuida, observabilidad fragmentada) sin beneficio real al volumen actual. El backend ya está modularizado, lo que da límites claros y testabilidad sin el costo de la red. La asignación por lotes requiere baja latencia entre componentes — partirla en servicios añadiría latencia al flujo más sensible.

**Alternatives Considered**:
- **Microservicios**: Rechazado por overhead operativo inasumible para un dev solo y latencia añadida al flujo de asignación.
- **Serverless (Lambda/Functions)**: Rechazado porque los WebSockets persistentes y los timers de asignación en cascada no encajan bien con el modelo stateless de funciones efímeras.

**Consequences**: Se gana velocidad de desarrollo y simplicidad de deploy (un solo servicio). Se pierde escalado independiente por módulo, pero esto no es necesario al volumen actual y se puede extraer un módulo a servicio propio más adelante si un cuello de botella lo justifica.

---

### ADR-2: Panel Administrativo como Web App Separada

**Status**: Accepted

**Context**: El panel administrativo lo operará una sola persona del equipo (el desarrollador) desde un computador, y no debe ser accesible para clientes ni conductores.

**Decision**: El panel administrativo será una SPA web independiente (repo y deploy separados), consumiendo la misma API REST con rol `ADMIN`. Queda en STOP hasta que el flujo cliente-conductor esté validado.

**Rationale**: Es el modelo de Uber y DiDi — la operación administrativa nunca vive en el binario de la app del usuario final, por seguridad y separación de responsabilidades. Empaquetar rutas admin en la app móvil aumentaría la superficie de ataque y el tamaño del bundle. Como lo opera una persona desde escritorio, no necesita ser móvil.

**Alternatives Considered**:
- **Panel dentro de la app Flutter con guard por rol**: Rechazado porque expone código y rutas administrativas en el bundle del cliente/conductor, riesgo de seguridad innecesario.
- **Panel como app móvil separada**: Rechazado porque la operación administrativa (tablas, filtros, auditoría) es inherentemente de escritorio.

**Consequences**: Se gana aislamiento de seguridad y libertad tecnológica en el panel. Se añade un tercer artefacto a mantener, pero al estar en STOP no impacta el roadmap inmediato.

---

### ADR-3: Colección `driver_locations` Separada con TTL

**Status**: Accepted

**Context**: Actualizar `users.lastLocation` en alta frecuencia genera contención de escritura sobre documentos grandes de perfil y arriesga asignar conductores con ubicaciones obsoletas.

**Decision**: Crear una colección ligera `driver_locations` con índice `2dsphere`, TTL de 300s sobre `updatedAt` e índice único por `driverId`, como fuente de verdad para búsquedas geoespaciales en vivo.

**Rationale**: Separar la ubicación viva descarga a `users` de escrituras constantes, mantiene la búsqueda geoespacial rápida sobre documentos pequeños, y el TTL garantiza que nunca se asigne un conductor con ubicación vieja (auto-expira). Crítico para la asignación por lotes, donde la frescura de ubicación determina la calidad del match.

**Alternatives Considered**:
- **Seguir en `users.lastLocation` con throttling**: Aceptable solo para MVP; rechazado para producción por contención y riesgo de ubicaciones stale.
- **Redis para ubicaciones en vivo**: Rechazado para el demo por no estar en el free tier elegido y añadir un componente de infraestructura más a gestionar por un dev solo.

**Consequences**: Se gana rendimiento geoespacial y frescura garantizada. Se añade una colección y la necesidad de sincronizar snapshots de baja frecuencia hacia `users` si se requiere histórico.

---

### ADR-4: Aceptación de Oferta vía Operación Atómica + Cron de Reconciliación

**Status**: Accepted

**Context**: El motor de asignación por lotes usa timers de 15s en memoria, vulnerables a reinicios del proceso (especialmente en free tier con sleep), y la aceptación concurrente puede causar doble asignación.

**Decision**: Resolver la aceptación con `findOneAndUpdate` atómico filtrado por estado y lote activo, y respaldar los timers con un cron job de reconciliación que persiste y verifica `assignment.expiresAt` en MongoDB.

**Rationale**: La operación atómica garantiza que solo un conductor gane la asignación bajo concurrencia, sin locks ni transacciones complejas (compatible con MongoDB M0). El cron de reconciliación hace el sistema resiliente a reinicios de Render — si los timers en memoria se pierden, el cron detecta servicios vencidos y los avanza o cancela. Esto es esencial dado el cold start del free tier.

**Alternatives Considered**:
- **Solo timers en memoria**: Rechazado porque un reinicio dejaría servicios colgados en `SEARCHING_DRIVER` indefinidamente.
- **Transacciones MongoDB multi-documento**: Rechazado por complejidad innecesaria y limitaciones en el tier M0; el `findOneAndUpdate` atómico es suficiente.

**Consequences**: Se gana resiliencia y corrección bajo concurrencia. Se añade complejidad de un cron job y latencia de hasta 10s en la reconciliación de casos borde (aceptable para timeouts).

---

### ADR-5: Directions API en el Backend, no en el Cliente

**Status**: Accepted

**Context**: La cotización requiere distancia y tiempo real con tráfico desde Google Directions API, un servicio pago con cuota limitada.

**Decision**: Las llamadas a Directions API se ejecutan desde el backend NestJS (en el módulo `Quote`), con caché de resultados, no desde la app Flutter.

**Rationale**: Centralizar las llamadas en el backend permite cachear cotizaciones por par origen-destino-vehículo, proteger la API key (nunca expuesta en el bundle móvil) y controlar el gasto desde un único punto. Esto mitiga el riesgo de costos descontrolados, crítico operando en tier gratuito de Google Cloud.

**Alternatives Considered**:
- **Directions API desde Flutter**: Rechazado porque expondría la API key en el cliente y haría imposible cachear/controlar el gasto centralizadamente.
- **Cálculo de distancia con fórmula Haversine local**: Rechazado porque ignora tráfico real — en Bogotá/Medellín el tiempo por congestión es la variable central de la cotización.

**Consequences**: Se gana control de costos, seguridad de la API key y caché. Se añade carga al backend y dependencia de su disponibilidad para cotizar (mitigable con caché y fallback a estimación por distancia si la API falla).

---

## Observability Plan

### Metrics to Collect

| Métrica | Qué mide | Herramienta sugerida | Umbral de alerta |
|---------|----------|---------------------|------------------|
| `assignment_success_rate` | % de servicios que encuentran conductor vs. `NO_DRIVERS_AVAILABLE` | Logs + agregación MongoDB | < 70% en 1h |
| `assignment_time_seconds` | Tiempo desde `SEARCHING_DRIVER` hasta `DRIVER_ACCEP



///////////////////SPRINTS DE CONTINUIDAD ////////////////////////////////////


### Sprint 1: Estabilización de Estados y Modelo de Servicio (1.5 Semanas)
Objetivo: Consolidar el modelo de estados y la estructura básica del servicio para reflejar el negocio real y eliminar deuda técnica inicial.

### Backend (AppTsOs/apps/backend):
Actualizar ServiceStatus Enum:
Agregar NO_DRIVERS_AVAILABLE y CANCELED_BY_TIMEOUT al enum compartido (AppTsOs/packages/shared/src/enums/service-status.enum.ts).
Actualizar normalizeServiceStatus y validateStatusTransition en services.service.ts para incluir los nuevos estados y sus transiciones.
Limpieza y Mejora del Modelo Service:
Eliminar furnitureImages de CreateServiceDto y del service.schema.ts.
Implementar el inventory estructurado en service.schema.ts y CreateServiceDto.
Agregar helpersCount (0, 1, 2) al service.schema.ts y CreateServiceDto.
Agregar el modelo evidence para fotos durante ejecución/disputa en service.schema.ts.
Frontend (trasteos_express_frontend):
Actualizar ServiceStatus Dart Enum:
Ampliar ServiceStatus Dart con noDriversAvailable y canceledByTimeout (lib/core/enums/service_status.dart).
Implementar las propiedades isTerminal y isOperationalStep en el enum Dart.
Adaptación de UI para Nuevos Estados:
Actualizar TrackingMapScreen y otras pantallas relevantes para manejar y mostrar los nuevos estados de excepción (NO_DRIVERS_AVAILABLE, CANCELED_BY_TIMEOUT) sin romper el stepper operativo.
Actualizar labels, iconos y colores de los estados terminales automáticos en la UI.
Actualización de UI de Solicitud de Servicio:
Modificar la pantalla de solicitud de servicio para incluir el selector de ayudantes (0, 1, 2).
Adaptar el formulario para el inventory estructurado (sin fotos iniciales).
Pruebas:
Tests unitarios para las transiciones de estado en el backend.
Tests unitarios para la validación de helpersCount en el backend.
Tests Flutter para el parseo y visualización de los nuevos estados.
Sprint 2: Cotización Dinámica Realista (1.5 Semanas)
Objetivo: Implementar la lógica de cotización que refleje las condiciones del mercado colombiano, integrando APIs de Google de forma segura y eficiente.

Backend (AppTsOs/apps/backend):
Actualizar DTOs de Cotización:
Actualizar QuoteServiceDto para incluir helpersCount, scheduledAt y city.
Actualizar QuoteResponse para incluir el desglose completo de la tarifa (baseFare, pricePerKm, pricePerMinute, helperFare, peakHourSurcharge, estimatedPrice, currency).
Integración Google Directions API:
Mover la lógica de llamada a Google Directions API al backend (módulo Quote).
Implementar la obtención de distanceInKm y estimatedMinutes (con tráfico) desde la API.
Implementar un mecanismo de caché para cotizaciones por par origen-destino-vehículo para reducir costos.
Refactorizar Fórmula de Cotización:
Implementar la fórmula objetivo: Precio = Precio Base + (Distancia KM * Tarifa KM) + (Tiempo Minutos * Tarifa Minuto) + (Cantidad Ayudantes * Tarifa Ayudante) + Recargo Hora Pico.
Definir y aplicar las tablas de tarifas y franjas de hora pico sugeridas.
Seguridad de API Key:
Asegurar que la API Key de Google Directions solo se use en el backend y no se exponga al cliente.
Frontend (trasteos_express_frontend):
Actualizar UI de Cotización:
Mostrar el desglose transparente de la cotización en COP en la pantalla de solicitud de servicio.
Optimización de Google Places API (si se usa en frontend):
Implementar debouncing de 400ms en la barra de búsqueda de direcciones para optimizar las peticiones a Google Places API.
Pruebas:
Tests unitarios para la fórmula de cotización dinámica y cálculo de hora pico.
Tests de integración para la llamada a Google Directions API desde el backend.
Configurar alertas de presupuesto en Google Cloud Console ($5 USD).
Sprint 3: Motor de Asignación por Lotes y Resiliencia (2 Semanas)
Objetivo: Implementar el corazón del sistema de asignación de conductores, garantizando robustez y resiliencia ante fallos del servidor.

Backend (AppTsOs/apps/backend):
Modelo de Asignación:
Agregar la estructura assignment al ServiceSchema con todos los campos sugeridos (strategy, batchSize, batchTimeoutSeconds, maxSearchSeconds, currentBatch, currentRadiusMeters, activeOfferBatchId, offeredDriverIds, rejectedDriverIds, expiredDriverIds, startedAt, lastBatchAt, expiresAt).
Lógica de Asignación por Lotes:
Implementar la cascada de 3 conductores / 15s con expansión de radio.
Asegurar la protección de la aceptación con findOneAndUpdate atómico para evitar doble asignación.
Cron Job de Reconciliación:
Implementar un cron job (@nestjs/schedule) que se ejecute cada 10s para detectar servicios en SEARCHING_DRIVER con expiresAt vencido y los transicione a CANCELED_BY_TIMEOUT o avance al siguiente lote.
Frontend (trasteos_express_frontend):
UI de Oferta para Conductor:
Crear la pantalla o modal de oferta para el conductor con un contador regresivo de 15 segundos.
Mostrar información relevante del servicio en la oferta (origen/destino aproximado, tipo de vehículo, distancia, pago estimado, cantidad de ayudantes).
UI de Búsqueda para Cliente:
Actualizar la UI del cliente para mostrar el estado de búsqueda por lotes (ej. "Buscando en radio de 2km", "Expandiendo búsqueda...").
Pruebas:
Tests de concurrencia para la aceptación de ofertas.
Tests unitarios para la lógica de expansión de lotes y radios.
Tests de integración para el cron job de reconciliación (simulando reinicios o cold starts).
Sprint 4: Geolocalización en Tiempo Real y WebSockets Avanzados (1.5 Semanas)
Objetivo: Optimizar la gestión de ubicaciones en vivo y la comunicación en tiempo real para un seguimiento fluido.

Backend (AppTsOs/apps/backend):
Migración de Ubicación Viva:
Crear la colección DriverLocation con { driverId, location, heading, speed, updatedAt, isActive }.
Agregar índice 2dsphere en location y TTL de 300s en updatedAt.
Agregar índice único en driverId.
Modificar el endpoint de actualización de ubicación del conductor para escribir en DriverLocation en lugar de users.lastLocation.
Ajustar las consultas de búsqueda de conductores para usar la nueva colección DriverLocation.
Eventos WebSocket Específicos:
Emitir eventos WebSocket granulares para el ciclo de ofertas: driver:offerReceived, offerExpired, offerTaken, driver:offerRejected, service:batchExpanded, service:noDriversAvailable, service:canceledByTimeout.
Frontend (trasteos_express_frontend):
Reconexión Automática WebSocket:
Asegurar que socket_io_client en socket_service.dart tenga la reconexión automática explícitamente activada y configurada.
Consumo de Nuevos Eventos WS:
Actualizar SocketCubit y la UI para consumir y reaccionar a los nuevos eventos WebSocket de ofertas y lotes.
Publicación de Ubicación del Conductor:
Implementar la publicación de la ubicación del conductor con throttling hacia el nuevo endpoint de DriverLocation.
Pruebas:
Tests de integración para la colección DriverLocation (TTL, unicidad).
Tests de WebSocket para la emisión y recepción de los nuevos eventos de oferta y lote.
Sprint 5: Experiencia de Mapa Premium (2 Semanas)
Objetivo: Elevar la experiencia del usuario con una integración avanzada y visualmente atractiva de Google Maps.

Frontend (trasteos_express_frontend):
Integración Completa Google Maps:
Asegurar la configuración del SDK de Google Maps en Android e iOS y el manejo de permisos de ubicación con geolocator.
Implementar la búsqueda autocompletada con Google Places API, utilizando debouncing para optimizar peticiones.
Utilizar flutter_polyline_points para dibujar rutas precisas (polilíneas) que sigan el camino real.
Crear un marcador personalizado (tipo vehículo) y animarlo suavemente a lo largo de la polilínea, con rotación dinámica.
Rediseño de Home:
Implementar el rediseño de la HomeScreen estilo DiDi (mapa full-screen + tarjeta flotante).
Información en Tiempo Real:
Mostrar un banner informativo que calcule y actualice constantemente la distancia y el tiempo estimado de llegada (ETA).
Gestión de Estado (Riverpod):
Si se decide migrar de BLoC/Cubit a Riverpod para la lógica del mapa, crear los StateNotifier o Notifier necesarios para gestionar el estado del mapa (ubicación actual, rutas, marcadores, etc.).
Backend (AppTsOs/apps/backend):
Asegurar que la Directions API en el backend pueda proporcionar los datos necesarios para las polilíneas y ETA si el frontend lo solicita.
Pruebas:
Tests de integración para la visualización de mapas, rutas y animación de marcadores.
Pruebas de rendimiento de la UI del mapa.
Sprint 6: Notificaciones Push y Pulido Final (1 Semana)
Objetivo: Añadir una capa crucial de comunicación con el usuario y realizar los ajustes finales antes de la validación.

Backend (AppTsOs/apps/backend):
Integración Firebase Cloud Messaging (FCM):
Configurar la integración con FCM para enviar notificaciones push.
Implementar el envío de notificaciones para eventos clave: driver:offerReceived (al conductor), driverAssigned, driverArrived, serviceCompleted, serviceCanceledByTimeout, serviceNoDriversAvailable (al cliente).
Frontend (trasteos_express_frontend):
Integración FCM en Flutter:
Configurar la recepción y manejo de notificaciones push en Flutter.
Mostrar notificaciones relevantes al cliente y conductor.
Pulido General:
Ajustes finales de UI/UX, corrección de pequeños bugs, optimización de animaciones.
Revisión de la experiencia de usuario completa.
Pruebas:
Pruebas de extremo a extremo con notificaciones push.
Pruebas de regresión completas.
Sprint 7: QA, Ajustes de Despliegue y Documentación (1 Semana)
Objetivo: Asegurar la calidad del producto, preparar el entorno de demo y documentar el proceso.

General:
Pruebas de Aceptación de Usuario (UAT): Realizar pruebas exhaustivas con usuarios simulados para validar el flujo completo cliente-conductor.
Optimización de Rendimiento: Identificar y resolver cuellos de botella de rendimiento en backend y frontend.
Revisión de Seguridad: Revisar la seguridad de la autenticación, autorización y manejo de datos sensibles.
Preparación para Despliegue Demo:
Configurar el "warm-up" del backend en Render para evitar cold starts en demos.
Verificar la configuración de MongoDB Atlas M0.
Generar APK/IPA de prueba para testeo en dispositivos físicos.
Documentación:
Actualizar la documentación técnica y de usuario.
Crear un manual básico de operación para el demo.
