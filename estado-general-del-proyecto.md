# Estado General del Proyecto

## Resumen del Proyecto

Este repositorio contiene una aplicación de mudanzas bajo demanda llamada **Trasteos Express**, orientada al mercado colombiano y diseñada como una plataforma tipo Uber para solicitar, cotizar, asignar, ejecutar y monitorear servicios de trasteo en tiempo real.

La solución está dividida en:

- `AppTsOs/` - backend NestJS con MongoDB/Mongoose, JWT, roles, WebSockets mediante Socket.IO y lógica de servicios.
- `trasteos_express_frontend/` - frontend Flutter con Dart, BLoC/Cubit, GetIt, Dio, go_router, Google Maps, Geolocator y socket_io_client.
- `AppTsOs/packages/shared/` - librería compartida TypeScript con enums, interfaces y contratos de eventos usados por el backend.

El objetivo funcional del producto es permitir que un cliente en Colombia solicite un trasteo indicando origen, destino, tipo de vehículo, inventario estructurado y cantidad de ayudantes de carga o vaciadores requeridos. El sistema debe calcular una cotización dinámica, buscar conductores cercanos por lotes, asignar el primer conductor que acepte, permitir seguimiento en vivo y cerrar el servicio con estados auditables.

El objetivo técnico es consolidar una arquitectura escalable para Flutter + NestJS + MongoDB, con estado consistente entre backend y app móvil, geolocalización eficiente, WebSockets para eventos en tiempo real y un modelo de dominio claro para administración, soporte y operación.

---

## Estado Actual por Módulo

### Backend (`AppTsOs/apps/backend`)

#### Arquitectura

El backend usa NestJS con módulos separados:

- `Auth` - autenticación JWT, registro de clientes, registro de conductores, login, roles, guardias y estrategia Passport.
- `Users` - gestión de usuarios, conductores, documentos, aprobación, vehículo, disponibilidad, rating y última ubicación.
- `Services` - creación de servicios, cotización, búsqueda de conductores, asignación, respuesta del conductor, actualización de estado y actualización de ubicación.
- `ServicesGateway` - gateway WebSocket para salas por servicio y emisión de eventos en vivo.

El stack técnico actual incluye:

- NestJS.
- MongoDB con Mongoose.
- JWT para autenticación.
- Socket.IO para WebSockets.
- DTOs con `class-validator` y `class-transformer`.
- Swagger mediante decoradores `@ApiProperty`.
- Paquete compartido `@trasteos/shared`.

La arquitectura actual ya soporta una base sólida para servicios en tiempo real, pero requiere ajustes de dominio para Colombia, corrección del modelo multimedia, expansión del sistema de asignación y actualización del modelo de estados.

#### Funcionalidades implementadas

El backend ya implementa:

- Registro y login de clientes.
- Registro y login de conductores.
- Roles `USER`, `DRIVER` y `ADMIN` a nivel compartido.
- Modelo de conductor con vehículo, placa, marca, color, capacidad de carga, rating, aprobación y actividad.
- Geolocalización del conductor en `users.lastLocation`.
- Índice geoespacial `2dsphere` en `UserSchema`.
- Creación de servicios con origen y destino GeoJSON.
- Cotización básica por distancia y tipo de vehículo.
- Búsqueda de conductores cercanos mediante `$nearSphere`.
- Asignación manual o directa de conductor.
- Respuesta del conductor a una oferta.
- Actualización de estado con validación de transiciones.
- Actualización de ubicación del conductor y emisión por WebSocket.
- Salas WebSocket por `serviceId`.
- Eventos granulares para el ciclo de vida del servicio.

#### Estados actuales de servicio

El enum compartido `ServiceStatus` actualmente contiene 10 estados canónicos:

```ts
export enum ServiceStatus {
  CREATED = 'CREATED',
  SEARCHING_DRIVER = 'SEARCHING_DRIVER',
  DRIVER_ASSIGNED = 'DRIVER_ASSIGNED',
  DRIVER_ACCEPTED = 'DRIVER_ACCEPTED',
  DRIVER_ARRIVED = 'DRIVER_ARRIVED',
  LOADING = 'LOADING',
  IN_TRANSIT = 'IN_TRANSIT',
  UNLOADING = 'UNLOADING',
  COMPLETED = 'COMPLETED',
  CANCELLED = 'CANCELLED',
}
```

También mantiene estados legacy para normalización:

- `PENDING` -> `CREATED`
- `SEARCHING` -> `SEARCHING_DRIVER`
- `ASSIGNED` -> `DRIVER_ASSIGNED`
- `ON_WAY` -> `DRIVER_ACCEPTED`
- `ARRIVED` -> `DRIVER_ARRIVED`
- `DELIVERED` -> `UNLOADING`

Para el modelo de negocio actualizado se debe conservar el flujo operativo principal y agregar dos estados de excepción:

- `NO_DRIVERS_AVAILABLE` - no hubo conductores elegibles después de agotar los lotes/radios configurados.
- `CANCELED_BY_TIMEOUT` - el servicio fue cancelado automáticamente porque expiró la ventana total de asignación o confirmación.

Modelo recomendado de estados para producción:

```ts
export enum ServiceStatus {
  CREATED = 'CREATED',
  SEARCHING_DRIVER = 'SEARCHING_DRIVER',
  DRIVER_ASSIGNED = 'DRIVER_ASSIGNED',
  DRIVER_ACCEPTED = 'DRIVER_ACCEPTED',
  DRIVER_ARRIVED = 'DRIVER_ARRIVED',
  LOADING = 'LOADING',
  IN_TRANSIT = 'IN_TRANSIT',
  UNLOADING = 'UNLOADING',
  COMPLETED = 'COMPLETED',
  CANCELLED = 'CANCELLED',
  NO_DRIVERS_AVAILABLE = 'NO_DRIVERS_AVAILABLE',
  CANCELED_BY_TIMEOUT = 'CANCELED_BY_TIMEOUT',
}
```

Estados terminales:

- `COMPLETED`
- `CANCELLED`
- `NO_DRIVERS_AVAILABLE`
- `CANCELED_BY_TIMEOUT`

Transiciones recomendadas:

| Estado actual | Estados permitidos siguientes |
| --- | --- |
| `CREATED` | `SEARCHING_DRIVER`, `CANCELLED` |
| `SEARCHING_DRIVER` | `DRIVER_ASSIGNED`, `NO_DRIVERS_AVAILABLE`, `CANCELED_BY_TIMEOUT`, `CANCELLED` |
| `DRIVER_ASSIGNED` | `DRIVER_ACCEPTED`, `SEARCHING_DRIVER`, `CANCELED_BY_TIMEOUT`, `CANCELLED` |
| `DRIVER_ACCEPTED` | `DRIVER_ARRIVED`, `CANCELLED` |
| `DRIVER_ARRIVED` | `LOADING`, `CANCELLED` |
| `LOADING` | `IN_TRANSIT`, `CANCELLED` |
| `IN_TRANSIT` | `UNLOADING`, `CANCELLED` |
| `UNLOADING` | `COMPLETED`, `CANCELLED` |
| `COMPLETED` | Ninguno |
| `CANCELLED` | Ninguno |
| `NO_DRIVERS_AVAILABLE` | Ninguno |
| `CANCELED_BY_TIMEOUT` | Ninguno |

#### Sistema de oferta con timeout en cascada híbrida

El sistema actual permite buscar conductores cercanos y procesar una respuesta individual, pero todavía no implementa una asignación automática robusta por lotes.

La lógica objetivo debe cambiar a un modelo de **batching por cercanía**:

1. El cliente crea el servicio y confirma la cotización.
2. El servicio pasa a `SEARCHING_DRIVER`.
3. El backend consulta conductores activos, aprobados y compatibles con el tipo de vehículo requerido.
4. Se ordenan por cercanía usando MongoDB geoespacial y filtros operativos.
5. El backend envía la oferta simultáneamente por WebSocket a los 3 conductores más cercanos.
6. Cada lote tiene una ventana de respuesta de 15 segundos.
7. El primer conductor que acepte gana la asignación mediante una operación atómica.
8. Los demás conductores del lote reciben evento de oferta expirada o tomada.
9. Si nadie acepta en 15 segundos, el backend expande el radio y envía la oferta al siguiente lote de 3 conductores.
10. Si se agotan los lotes o el radio máximo, el servicio cambia a `NO_DRIVERS_AVAILABLE`.
11. Si vence el tiempo máximo global de búsqueda configurado, el servicio cambia a `CANCELED_BY_TIMEOUT`.

Parámetros recomendados para Colombia:

| Parámetro | Valor inicial recomendado |
| --- | ---: |
| Tamaño de lote | 3 conductores |
| Timeout por lote | 15 segundos |
| Radio inicial | 2 km |
| Expansión de radio | 2 km, 5 km, 8 km, 12 km, 20 km |
| Tiempo máximo global de asignación | 90 segundos |
| Filtro mínimo | conductor activo, aprobado, con ubicación reciente y vehículo compatible |

Eventos WebSocket recomendados:

- `service:searchingStarted`
- `driver:offerReceived`
- `driver:offerExpired`
- `driver:offerTaken`
- `driver:offerRejected`
- `service:batchExpanded`
- `service:noDriversAvailable`
- `service:canceledByTimeout`
- `driverAssigned`
- `driverAccepted`

Para evitar doble asignación, la aceptación del conductor debe resolverse con una actualización atómica en MongoDB:

```ts
await serviceModel.findOneAndUpdate(
  {
    _id: serviceId,
    status: ServiceStatus.SEARCHING_DRIVER,
    driverId: { $exists: false },
    activeOfferBatchId: batchId,
    offeredDriverIds: driverId,
  },
  {
    $set: {
      driverId,
      status: ServiceStatus.DRIVER_ACCEPTED,
      acceptedAt: new Date(),
    },
  },
  { new: true },
);
```

Campos sugeridos en `Service` para soportar la cascada:

```ts
assignment: {
  strategy: 'BATCH_NEAREST',
  batchSize: 3,
  batchTimeoutSeconds: 15,
  maxSearchSeconds: 90,
  currentBatch: number,
  currentRadiusMeters: number,
  activeOfferBatchId?: string,
  offeredDriverIds: string[],
  rejectedDriverIds: string[],
  expiredDriverIds: string[],
  startedAt?: Date,
  lastBatchAt?: Date,
  expiresAt?: Date,
}
```

#### Corrección de multimedia e inventario

El modelo actual de `Service` incluye `furnitureImages: string[]` y `CreateServiceDto` permite `furnitureImages`. Esto debe corregirse.

Decisión de producto:

- La oferta inicial del cliente no debe incluir fotos.
- La solicitud inicial debe usar inventario estructurado sin multimedia.
- Las fotos solo se permiten durante la fase de ejecución del servicio como evidencia para novedades, daños, entrega, descargue o disputas.

Modelo recomendado para la solicitud inicial:

```ts
inventory: {
  rooms: number,
  largeItems: Array<{
    type: string,
    quantity: number,
    requiresDisassembly?: boolean,
  }>,
  boxesEstimated: number,
  hasFragileItems: boolean,
  hasStairsOrigin: boolean,
  hasStairsDestination: boolean,
  floorOrigin?: number,
  floorDestination?: number,
  elevatorOrigin?: boolean,
  elevatorDestination?: boolean,
}
```

Modelo recomendado para evidencia durante ejecución:

```ts
evidence: Array<{
  type: 'LOADING' | 'UNLOADING' | 'DAMAGE' | 'DISPUTE' | 'COMPLETION',
  url: string,
  uploadedBy: string,
  uploadedAt: Date,
  note?: string,
}>
```

#### Cotización dinámica para Colombia

La cotización actual usa:

```text
Precio = Precio Base + (Distancia KM * Tarifa KM * Multiplicador Tipo Vehículo)
```

Esta fórmula es insuficiente para ciudades colombianas con alta congestión como Bogotá, Medellín, Cali, Barranquilla y Bucaramanga. La fórmula objetivo debe incorporar tiempo estimado, ayudantes y recargo por hora pico.

Fórmula objetivo:

```text
Precio =
  Precio Base
  + (Distancia KM * Tarifa KM)
  + (Tiempo Minutos * Tarifa Minuto)
  + (Cantidad Ayudantes * Tarifa Ayudante)
  + Recargo Hora Pico
```

Variables requeridas:

- `distanceInKm` - distancia de ruta, idealmente desde Google Directions API.
- `estimatedMinutes` - tiempo estimado por tráfico, preferiblemente desde Google Directions API con `duration_in_traffic`.
- `helpersCount` - cantidad de ayudantes de carga o vaciadores solicitados por el cliente: `0`, `1` o `2`.
- `peakHourSurcharge` - recargo COP aplicado en franjas de alta demanda.
- `vehicleType` - tipo/tamaño de vehículo, usado para seleccionar tarifa base y tarifa por km.
- `city` - ciudad o zona tarifaria, para futuras reglas locales.

Tabla inicial de tarifas en COP:

| Tipo de vehículo | Precio base | Tarifa KM | Tarifa minuto | Tarifa ayudante | Recargo hora pico |
| --- | ---: | ---: | ---: | ---: | ---: |
| `SMALL` | $18.000 | $3.800 | $350 | $35.000 | $8.000 |
| `MEDIUM` | $25.000 | $4.800 | $450 | $45.000 | $10.000 |
| `LARGE` | $35.000 | $6.200 | $600 | $55.000 | $15.000 |

Franjas iniciales de hora pico sugeridas:

- Lunes a viernes de 6:00 a.m. a 9:00 a.m.
- Lunes a viernes de 5:00 p.m. a 8:00 p.m.
- Sábados de 8:00 a.m. a 12:00 m. como franja configurable por operación.

Ejemplo:

```text
Vehículo: MEDIUM
Distancia: 12 km
Tiempo estimado: 55 minutos
Ayudantes: 2
Hora pico: sí

Precio =
  25.000
  + (12 * 4.800)
  + (55 * 450)
  + (2 * 45.000)
  + 10.000

Precio = 207.350 COP
```

DTO objetivo de cotización:

```ts
export class QuoteServiceDto {
  origin: GeoPointDto;
  destination: GeoPointDto;
  vehicleType: ServiceType;
  helpersCount: 0 | 1 | 2;
  scheduledAt?: string;
  city?: string;
}
```

Respuesta objetivo:

```ts
export interface QuoteResponse {
  distanceInKm: number;
  estimatedMinutes: number;
  baseFare: number;
  pricePerKm: number;
  pricePerMinute: number;
  helpersCount: 0 | 1 | 2;
  helperFare: number;
  peakHourSurcharge: number;
  estimatedPrice: number;
  currency: 'COP';
}
```

#### Ayudantes de carga / Vaciadores

Para Colombia, el producto debe soportar explícitamente la contratación de ayudantes de carga, también llamados vaciadores en varias ciudades y contextos operativos.

Regla de negocio:

- El cliente puede seleccionar `0`, `1` o `2` ayudantes.
- La selección afecta la cotización.
- La selección debe quedar persistida en el servicio.
- El administrador debe poder ver y ajustar la cantidad antes de despacho manual.
- El conductor debe ver la cantidad de ayudantes requerida antes de aceptar.

Campo recomendado:

```ts
helpersCount: {
  type: Number,
  enum: [0, 1, 2],
  default: 0,
  required: true,
}
```

Campos operativos adicionales recomendados:

```ts
helpers: {
  requestedCount: 0 | 1 | 2,
  assignedCount?: number,
  notes?: string,
}
```

#### Geolocalización y MongoDB

El esquema `User` ya contiene `lastLocation` con índice `2dsphere`:

```ts
UserSchema.index({ lastLocation: '2dsphere' });
```

La búsqueda actual usa `$nearSphere`:

```ts
const query = {
  role: UserRole.DRIVER,
  isActiveDriver: true,
  lastLocation: {
    $nearSphere: {
      $geometry: {
        type: 'Point',
        coordinates: origin,
      },
      $maxDistance: maxDistance,
    },
  },
};
```

También es válido expresar la consulta con `$near`:

```ts
await usersCollection.find({
  role: 'DRIVER',
  isActiveDriver: true,
  isApproved: true,
  vehicleType,
  lastLocation: {
    $near: {
      $geometry: {
        type: 'Point',
        coordinates: [longitude, latitude],
      },
      $maxDistance: 5000,
    },
  },
});
```

Nota arquitectónica importante:

Actualizar `lastLocation` directamente dentro de la colección `users` en alta frecuencia puede generar sobreescrituras constantes sobre documentos grandes, aumentar contención de escritura y afectar lecturas de perfil. Para producción se recomienda una de estas dos alternativas:

- Mantener un esquema ligero `driver_locations` con `{ driverId, location, heading, speed, updatedAt, isActive }`, índice `2dsphere` en `location` y TTL sobre `updatedAt`.
- Usar un pipeline eficiente de actualización con throttling, guardando en `users.lastLocation` solo snapshots de baja frecuencia y publicando posiciones en vivo por WebSocket.

Índices recomendados:

```ts
DriverLocationSchema.index({ location: '2dsphere' });
DriverLocationSchema.index({ updatedAt: 1 }, { expireAfterSeconds: 300 });
DriverLocationSchema.index({ driverId: 1 }, { unique: true });
```

Con esto se reducen escrituras sobre `users`, se mantiene la búsqueda geoespacial rápida y se evita asignar conductores con ubicaciones viejas.

#### Código relevante

- `AppTsOs/apps/backend/src/services/services.service.ts`
- `AppTsOs/apps/backend/src/services/services.gateway.ts`
- `AppTsOs/apps/backend/src/services/schemas/service.schema.ts`
- `AppTsOs/apps/backend/src/services/services.controller.ts`
- `AppTsOs/apps/backend/src/services/dto/create-service.dto.ts`
- `AppTsOs/apps/backend/src/services/dto/quote-service.dto.ts`
- `AppTsOs/apps/backend/src/users/schemas/user.schema.ts`
- `AppTsOs/packages/shared/src/enums/service-status.enum.ts`
- `AppTsOs/packages/shared/src/socket-events.ts`

---

### Frontend (`trasteos_express_frontend`)

#### Arquitectura

El frontend real del proyecto es Flutter, no Expo React Native.

Stack actual:

- Flutter SDK con Dart.
- `flutter_bloc` y `bloc` para estado.
- Cubits para autenticación y sockets.
- `go_router` para navegación declarativa.
- `get_it` e `injectable` para inyección de dependencias.
- `dio` para HTTP.
- `socket_io_client` para eventos en tiempo real.
- `google_maps_flutter` para mapas.
- `geolocator` y `permission_handler` para ubicación.
- `flutter_secure_storage` para JWT.
- `equatable` para estados comparables.

La raíz de la app usa `MaterialApp.router`, tema centralizado y observer global de BLoC.

#### Funcionalidades implementadas

Actualmente el frontend tiene:

- Pantallas de login y registro.
- Registro diferenciado de cliente y conductor.
- Modelo de usuario con rol.
- `AuthCubit` para autenticación.
- `SocketService` para conexión WebSocket.
- `SocketCubit` para propagar actualizaciones de servicio y ubicación.
- `HomeScreen` con lógica por rol.
- `TrackingMapScreen` con mapa, panel de estado y stepper del servicio.
- Enum Dart `ServiceStatus` como espejo de estados canónicos del backend.
- Normalización de estados legacy en Flutter.
- Consumo de eventos granulares:
  - `service:created`
  - `driverAssigned`
  - `driverAccepted`
  - `driverArrived`
  - `loadingStarted`
  - `inTransit`
  - `unloadingStarted`
  - `serviceCompleted`
  - `driverLocation`

#### Estados en Flutter y administración

El enum Dart actual contiene 10 estados. Debe ampliarse con los 2 estados de excepción:

```dart
enum ServiceStatus {
  created('CREATED'),
  searchingDriver('SEARCHING_DRIVER'),
  driverAssigned('DRIVER_ASSIGNED'),
  driverAccepted('DRIVER_ACCEPTED'),
  driverArrived('DRIVER_ARRIVED'),
  loading('LOADING'),
  inTransit('IN_TRANSIT'),
  unloading('UNLOADING'),
  completed('COMPLETED'),
  cancelled('CANCELLED'),
  noDriversAvailable('NO_DRIVERS_AVAILABLE'),
  canceledByTimeout('CANCELED_BY_TIMEOUT');

  final String value;
  const ServiceStatus(this.value);
}
```

Propiedades recomendadas:

```dart
bool get isTerminal =>
    this == ServiceStatus.completed ||
    this == ServiceStatus.cancelled ||
    this == ServiceStatus.noDriversAvailable ||
    this == ServiceStatus.canceledByTimeout;

bool get isOperationalStep =>
    this != ServiceStatus.noDriversAvailable &&
    this != ServiceStatus.canceledByTimeout;
```

Labels recomendados para UI:

| Estado | Label cliente | Label administrador |
| --- | --- | --- |
| `CREATED` | Servicio creado | Creado |
| `SEARCHING_DRIVER` | Buscando conductor | Buscando conductor |
| `DRIVER_ASSIGNED` | Conductor asignado | Conductor asignado |
| `DRIVER_ACCEPTED` | Conductor en camino | Aceptado por conductor |
| `DRIVER_ARRIVED` | Conductor llegó | Conductor en origen |
| `LOADING` | Cargando tus pertenencias | Cargando |
| `IN_TRANSIT` | En camino al destino | En tránsito |
| `UNLOADING` | Descargando en destino | Descargando |
| `COMPLETED` | Servicio completado | Completado |
| `CANCELLED` | Servicio cancelado | Cancelado manualmente |
| `NO_DRIVERS_AVAILABLE` | No hay conductores disponibles | Sin conductores disponibles |
| `CANCELED_BY_TIMEOUT` | Búsqueda expirada | Cancelado por timeout |

El administrador debe visualizar los 9 estados operativos principales del flujo de ejecución y los 2 estados de excepción. Para operación se recomienda diferenciar:

- Estados de flujo principal: desde `CREATED` hasta `COMPLETED`.
- Estados terminales manuales: `CANCELLED`.
- Estados terminales automáticos: `NO_DRIVERS_AVAILABLE`, `CANCELED_BY_TIMEOUT`.

#### Flujo del Cliente

El flujo objetivo del cliente debe ser:

1. Iniciar sesión o registrarse.
2. Elegir origen y destino en mapa o dirección.
3. Seleccionar tipo de vehículo.
4. Ingresar inventario estructurado sin fotos.
5. Seleccionar cantidad de ayudantes de carga/vaciadores: `0`, `1` o `2`.
6. Obtener cotización dinámica con distancia, tiempo estimado, ayudantes y hora pico.
7. Confirmar solicitud.
8. Ver búsqueda de conductor por lotes en tiempo real.
9. Recibir conductor asignado o excepción de no disponibilidad/timeout.
10. Seguir ubicación del conductor y avance del servicio.
11. Durante ejecución, permitir evidencia fotográfica solo para novedades o disputa.
12. Finalizar servicio y habilitar calificación.

La UI de cotización debe mostrar desglose transparente:

- Precio base.
- Distancia y tarifa por km.
- Tiempo estimado y tarifa por minuto.
- Ayudantes seleccionados.
- Recargo por hora pico si aplica.
- Total estimado en COP.

#### Flujo del Conductor

El flujo objetivo del conductor debe ser:

1. Iniciar sesión.
2. Activarse como disponible.
3. Publicar ubicación con throttling.
4. Recibir oferta por WebSocket si pertenece al lote activo.
5. Ver información mínima antes de aceptar:
   - Origen aproximado.
   - Destino aproximado.
   - Tipo de vehículo requerido.
   - Distancia estimada.
   - Tiempo estimado.
   - Pago estimado.
   - Cantidad de ayudantes solicitados.
   - Inventario estructurado resumido.
6. Aceptar o rechazar en menos de 15 segundos.
7. Si acepta primero, quedar asignado al servicio.
8. Actualizar estados operativos: llegada, cargue, tránsito, descargue y completado.
9. Subir evidencia solo durante ejecución cuando haya novedad, entrega, daño o disputa.

#### Flujo del Administrador

El administrador debe tener una vista operativa para:

- Ver servicios activos, programados, completados y fallidos.
- Filtrar por estado.
- Identificar servicios en `NO_DRIVERS_AVAILABLE` o `CANCELED_BY_TIMEOUT`.
- Reintentar despacho manual o ampliar radio.
- Ver cantidad de ayudantes solicitados.
- Ajustar cantidad de ayudantes antes de asignación si soporte lo requiere.
- Ver desglose de cotización.
- Auditar lotes enviados a conductores.
- Ver quién aceptó, quién rechazó y quién expiró.
- Revisar evidencia fotográfica de ejecución o disputa.
- Aprobar o bloquear conductores.
- Ver frescura de ubicación del conductor.

Modelo de tablero recomendado:

| Columna | Propósito |
| --- | --- |
| Servicio | ID corto, cliente, ciudad, fecha |
| Estado | Enum actual y tiempo en estado |
| Asignación | Lote actual, radio, intentos |
| Conductor | Asignado, rating, vehículo |
| Ayudantes | 0, 1 o 2 solicitados/asignados |
| Cotización | Total COP y desglose |
| Riesgo | Timeout cercano, ubicación vieja, sin conductores |
| Acciones | Reintentar, cancelar, reasignar, ver evidencia |

#### Código relevante

- `trasteos_express_frontend/lib/main.dart`
- `trasteos_express_frontend/lib/core/enums/service_status.dart`
- `trasteos_express_frontend/lib/core/di/injection_container.dart`
- `trasteos_express_frontend/lib/core/network/api_client.dart`
- `trasteos_express_frontend/lib/features/auth/presentation/cubit/auth_cubit.dart`
- `trasteos_express_frontend/lib/features/socket/data/socket_service.dart`
- `trasteos_express_frontend/lib/features/socket/presentation/cubit/socket_cubit.dart`
- `trasteos_express_frontend/lib/features/maps/presentation/screens/tracking_map_screen.dart`
- `trasteos_express_frontend/lib/features/home/presentation/screens/home_screen.dart`

---

## Sprint / Roadmap ya cubierto

### Sprint 1

- Refactor general del backend.
- Integración de módulos NestJS.
- Paquete compartido con enums e interfaces.
- Autenticación JWT.
- Separación de roles.

### Sprint 2

- Ampliación del modelo de conductor.
- Registro de conductor con datos de vehículo.
- Campos de aprobación, actividad, rating y documentos.
- Base para disponibilidad operativa.

### Sprint 3

- Estados avanzados de servicio implementados.
- Normalización de estados legacy.
- Validación de transiciones en `ServicesService`.
- Migración de estados antiguos en base de datos.

### Sprint 4

- WebSockets con `ServicesGateway`.
- Salas por servicio.
- Eventos granulares del ciclo de vida.
- Emisión de ubicación del conductor.

### Sprint 5

- Frontend Flutter estructurado con BLoC/Cubit.
- Inyección de dependencias con GetIt.
- Navegación con go_router.
- Cliente HTTP con Dio.
- Almacenamiento seguro de JWT.

### Sprint 6

- Pantallas de autenticación.
- Home por rol.
- Tracking map con Google Maps.
- Stepper visual de estados de servicio.
- Consumo de eventos WebSocket en Flutter.

### Sprint 7 (evaluado)

- Se propuso Push Notifications para:
  - Conductor encontrado.
  - Conductor llegó.
  - Servicio iniciado.
  - Servicio completado.
  - Oferta entrante al conductor.
- Evaluación: viable con arquitectura actual, pero todavía no implementado.

### Sprint 8 (actual)

- Consolidación del diagnóstico del proyecto real.
- Corrección del documento de estado general para Flutter en lugar de Expo/React Native.
- Definición de cambios de negocio para Colombia.
- Rediseño de cotización dinámica con tiempo, ayudantes y hora pico.
- Rediseño de asignación con timeout en cascada híbrida por lotes.
- Definición de estados `NO_DRIVERS_AVAILABLE` y `CANCELED_BY_TIMEOUT`.
- Corrección de la regla multimedia: inventario inicial sin fotos; evidencia solo en ejecución/disputa.
- **Configuración de Google Maps:** Se habilitó el Maps SDK for Android en Google Cloud.
- **[Bloqueo Actual]:** Error de renderizado del mapa debido a que falta configurar la cuenta de facturación (Billing) en GCP para usar el crédito de $200 USD.

---

## Estado actual de tareas pendientes

### Backend

- Eliminar `furnitureImages` de `CreateServiceDto` y de la solicitud inicial.
- Reemplazar multimedia inicial por `inventory` estructurado.
- Agregar modelo `evidence` solo para ejecución/disputas.
- Agregar `helpersCount` al DTO de cotización, DTO de creación y esquema `Service`.
- Actualizar `QuoteServiceDto` para incluir `helpersCount`, `scheduledAt` y `city`.
- Actualizar `QuoteResponse` para incluir desglose de tarifa.
- Cambiar la fórmula de cotización para usar distancia, tiempo, ayudantes y hora pico.
- Obtener `estimatedMinutes` desde Directions API o servicio equivalente.
- Agregar estados `NO_DRIVERS_AVAILABLE` y `CANCELED_BY_TIMEOUT` al enum compartido.
- Actualizar `normalizeServiceStatus`.
- Actualizar `validateStatusTransition`.
- Implementar asignación por lotes de 3 conductores durante 15 segundos.
- Agregar persistencia de lote activo, conductores ofertados, rechazados y expirados.
- Proteger aceptación con actualización atómica.
- Emitir eventos WebSocket para ofertas, lotes, expiración y excepciones.
- Separar ubicación viva en colección ligera o aplicar throttling/pipeline eficiente.
- Agregar índices TTL para ubicaciones si se crea `driver_locations`.

### Frontend Flutter

- Ampliar `ServiceStatus` Dart con `noDriversAvailable` y `canceledByTimeout`.
- Actualizar labels, iconos y colores de estados terminales automáticos.
- Adaptar `TrackingMapScreen` para manejar excepciones sin romper el stepper operativo.
- Crear o actualizar pantalla de solicitud de servicio.
- Agregar selector de ayudantes `0`, `1`, `2`.
- Agregar formulario de inventario estructurado sin fotos.
- Mostrar desglose de cotización en COP.
- Mostrar estado de búsqueda por lotes.
- Agregar pantalla o modal de oferta para conductor con countdown de 15 segundos.
- Mostrar cantidad de ayudantes al conductor antes de aceptar.
- Permitir evidencia fotográfica solo durante `LOADING`, `UNLOADING`, `COMPLETED` con novedad, o flujo de disputa.

### Administrador

- Crear tablero administrativo si aún no existe en frontend o definirlo como app/panel separado.
- Mostrar los 9 estados operativos principales y los 2 estados de excepción.
- Agregar filtros por estado terminal automático.
- Agregar vista de asignación por lotes.
- Agregar acciones de reintento, cancelación, reasignación y revisión de evidencia.
- Agregar edición controlada de ayudantes antes de despacho.

### Pruebas

- Tests unitarios para cotización dinámica.
- Tests unitarios para hora pico.
- Tests unitarios para validación de `helpersCount`.
- Tests unitarios para transiciones de estado.
- Tests de concurrencia para aceptación simultánea de conductores.
- Tests de integración para búsqueda geoespacial.
- Tests de WebSocket para eventos de lote y timeout.
- Tests Flutter para parseo de estados y UI de estados terminales.

---

## Observaciones técnicas

- La base del backend es adecuada para evolucionar hacia una operación tipo Uber, pero la asignación actual todavía es más simple que el modelo requerido.
- El frontend real ya está en Flutter y usa una arquitectura razonable con BLoC/Cubit e inyección de dependencias.
- La documentación anterior mezclaba nombres y stack obsoletos; debe quedar reemplazada por este estado alineado al repositorio real.
- La cotización debe dejar de depender solo de distancia; en Colombia el tiempo por tráfico es una variable central.
- Los ayudantes de carga/vaciadores son una variable de producto indispensable para trasteos reales y deben estar presentes en cliente, conductor y administrador.
- La persistencia de ubicación en `users.lastLocation` es útil para MVP, pero puede ser costosa en producción si se actualiza en alta frecuencia.
- MongoDB soporta bien la búsqueda geoespacial requerida, siempre que se mantengan índices correctos y ubicaciones frescas.
- Las fotos no deben participar en la oferta inicial; usarlas ahí aumenta fricción, costos de almacenamiento y ambigüedad operativa.
- La evidencia fotográfica sí es valiosa durante ejecución y disputa, donde tiene propósito claro y trazabilidad.

---

## Recomendaciones inmediatas

1. Actualizar enums en backend y Flutter con `NO_DRIVERS_AVAILABLE` y `CANCELED_BY_TIMEOUT`.
2. Corregir `ServiceSchema` y DTOs para eliminar fotos de la creación inicial del servicio.
3. Agregar `helpersCount` y `inventory` estructurado al modelo de servicio.
4. Refactorizar cotización para incluir distancia, tiempo estimado, ayudantes y hora pico.
5. Implementar la asignación por lotes con timeout de 15 segundos y operación atómica de aceptación.
6. Agregar eventos WebSocket específicos para ofertas y lotes.
7. Crear pruebas de transición de estados y aceptación concurrente.
8. Definir si la ubicación en vivo seguirá en `users` con throttling o migrará a `driver_locations` con TTL.
9. Actualizar Flutter para mostrar excepciones de asignación, selector de ayudantes y desglose de cotización.
10. Diseñar el tablero de administración alrededor de estados, asignación, ayudantes, cotización y evidencia.

---

## Conclusión

Trasteos Express tiene una base técnica sólida para convertirse en una plataforma de mudanzas bajo demanda en Colombia. El backend ya cuenta con NestJS, MongoDB, JWT, roles, estados y WebSockets; el frontend Flutter ya tiene navegación, autenticación, sockets, mapas y gestión de estado con BLoC/Cubit.

La siguiente etapa debe concentrarse en cerrar las brechas de producto y arquitectura: cotización dinámica realista para ciudades colombianas, ayudantes de carga/vaciadores, inventario estructurado sin multimedia inicial, evidencia fotográfica solo durante ejecución/disputa, asignación por lotes con timeout y estados de excepción explícitos.

Con estos ajustes, el sistema quedará mejor alineado con una operación real de trasteos, tendrá reglas más claras para soporte y administración, y reducirá riesgos técnicos en concurrencia, geolocalización y consistencia de estado.


///////////Maps///////////////7

"Actúa como un experto en desarrollo Flutter. Necesito implementar una integración avanzada de Google Maps en mi aplicación móvil. El objetivo es lograr una experiencia de navegación profesional que incluya las siguientes características:

Configuración de Google Maps: Integración del SDK en Android e iOS, incluyendo el manejo de permisos de ubicación con geolocator.
Búsqueda Autocompletada: Implementar una barra de búsqueda que utilice la Google Places API con una lógica de debouncing para optimizar las peticiones a la API.
Trazado de Rutas: Utilizar la Directions API para dibujar rutas precisas (polilíneas) que sigan el camino real, no líneas rectas.
Animación de Marcadores: Crear un marcador personalizado (tipo vehículo) que se mueva suavemente a lo largo de la polilínea calculada, con rotación dinámica según la dirección del trayecto.
Gestión de Estado: Utilizar Riverpod para mantener la arquitectura limpia y reactiva.
Información en Tiempo Real: Mostrar un banner informativo que calcule y actualice constantemente la distancia y el tiempo estimado de llegada.
Por favor, bríndame:

La estructura de carpetas recomendada (siguiendo Clean Architecture).
Los modelos de datos necesarios (ej. PlaceResult, RouteInfo).
Un ejemplo del StateNotifier o Notifier con Riverpod para gestionar la lógica del mapa.
Una explicación breve de cómo manejar la animación fluida del marcador usando Timer o AnimationController."
Consejos adicionales para tu desarrollo:
Prioriza la seguridad: Recuerda que el autor del video menciona no exponer la API_KEY directamente en el código. Investiga el uso de variables de entorno (.env) o archivos de configuración locales (flutter_dotenv).
Optimización de costos: El video hace énfasis en el uso de debouncing (esperar a que el usuario deje de escribir antes de buscar). Esto es crucial para no exceder tu cuota gratuita de Google Cloud y mantener los costos bajos.
Documentación: Mantén a mano la documentación oficial de google_maps_flutter y flutter_polyline_points, ya que son las librerías base que el autor utilizó.




Actúa como Arquitecto Senior de Software especializado en Uber, DiDi, Rappi y plataformas de logística.

Contexto:

Estoy desarrollando Trasteos Express (TsOs), una plataforma colombiana de mudanzas bajo demanda.

Stack:

- Flutter
- NestJS
- MongoDB
- Socket.IO
- JWT
- Google Maps
- Google Directions API

Arquitectura:

- Modular Monolith
- Backend NestJS
- Frontend Flutter
- MongoDB Atlas
- Render

Objetivo actual:

Implementar Sprint 1 completamente.

Requisitos:

1. Actualizar enum ServiceStatus

Agregar:

- NO_DRIVERS_AVAILABLE
- CANCELED_BY_TIMEOUT

Actualizar:

- normalizeServiceStatus
- validateStatusTransition

2. Actualizar ServiceSchema

Eliminar:

- furnitureImages

Agregar:

- inventory
- helpersCount
- evidence

3. Actualizar CreateServiceDto

Agregar:

- inventory
- helpersCount

4. Actualizar frontend Flutter

Agregar:

- noDriversAvailable
- canceledByTimeout

Actualizar:

- labels
- colores
- iconos

5. Crear pruebas unitarias

- estados
- helpersCount
- validaciones

Restricciones:

- No romper funcionalidad existente.
- Mantener Clean Architecture.
- Mantener compatibilidad con MongoDB actual.
- Mantener compatibilidad con Flutter actual.
- Entregar archivos completos.
- Explicar cada cambio.
- Mostrar impacto en backend y frontend.
- Mostrar migraciones necesarias.

Antes de generar código:

1. Analiza la arquitectura actual.
2. Identifica riesgos.
3. Propón mejoras.
4. Luego genera el código.