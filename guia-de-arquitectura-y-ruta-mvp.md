# Guía de Arquitectura, Flujos y Estabilización del MVP (Trasteos Express)

Esta guía ha sido elaborada tras un análisis exhaustivo del diseño del sistema, el estado actual del repositorio (NestJS + MongoDB + Flutter) y la hoja de ruta para estabilizar un Producto Mínimo Viable (MVP) para pruebas. Su objetivo es explicar de forma clara qué hace cada componente, cómo interactúan y exactamente dónde intervenir cuando se presenten nuevos cambios o ajustes.

---

## 1. Estructura y Mapa del Proyecto (Dónde encontrar cada cosa)

Para realizar cambios de manera segura, debes conocer la ubicación física de la lógica tanto en el Backend (NestJS) como en el Frontend (Flutter):

### A. Backend y Contratos Compartidos (`AppTsOs/`)
El backend está estructurado como un **Modular Monolith** en NestJS, compartiendo tipos con la app mediante un paquete local de TypeScript.

*   **`packages/shared/` (Contratos Compartidos Backend-móvil):**
    *   [`service-status.enum.ts`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/AppTsOs/packages/shared/src/enums/service-status.enum.ts): Contiene el enum `ServiceStatus` con los 12 estados canónicos de un servicio (incluyendo los nuevos estados de excepción `NO_DRIVERS_AVAILABLE` y `CANCELED_BY_TIMEOUT`) y la lógica de normalización de estados legacy.
    *   [`socket-events.ts`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/AppTsOs/packages/shared/src/socket-events.ts): Define todas las interfaces de payloads y nombres de los eventos emitidos o escuchados por WebSockets (ej. `driver:offerReceived`, `driverLocation`, etc.).
*   **`apps/backend/src/` (Módulos de NestJS):**
    *   [`app.module.ts`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/AppTsOs/apps/backend/src/app.module.ts): Módulo principal. Carga la configuración global, conecta con MongoDB Atlas mediante Mongoose de forma asíncrona y registra los submódulos.
    *   `auth/`: Gestión de usuarios, registro diferencial (cliente/conductor), inicio de sesión con JWT y validación de roles (`USER`, `DRIVER`, `ADMIN`).
    *   `users/`: Información de perfiles de usuario, especificaciones de vehículos y disponibilidad del conductor.
    *   `maps/`: Integración con Google Directions API para obtener rutas reales, distancias y tiempos de tráfico.
    *   `services/` (Núcleo del Negocio):
        *   [`schemas/service.schema.ts`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/AppTsOs/apps/backend/src/services/schemas/service.schema.ts): Esquema de base de datos MongoDB para los servicios (contiene el inventario estructurado, cotización en COP, asignación en cascada y evidencias).
        *   [`schemas/driver-location.schema.ts`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/AppTsOs/apps/backend/src/services/schemas/driver-location.schema.ts): Esquema para `driver_locations`. Almacena coordenadas GPS activas con índices de geolocalización (`2dsphere`) y tiempo de vida automática (`TTL` de 300s).
        *   [`services.service.ts`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/AppTsOs/apps/backend/src/services/services.service.ts): Contiene las fórmulas de cotización en COP, lógica de hora pico, transiciones de estado, y la ejecución de la búsqueda asíncrona de conductores en cascada.
        *   [`services.gateway.ts`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/AppTsOs/apps/backend/src/services/services.gateway.ts): Administrador de WebSockets (Socket.IO) encargado de emitir ubicaciones en vivo y notificar estados del trasteo.

---

### B. Frontend Flutter (`trasteos_express_frontend/`)
La aplicación móvil está construida en Flutter siguiendo Clean Architecture orientada a características (*Features*) y utilizando BLoC/Cubit para el manejo de estado reactivo.

*   **`lib/core/` (Estructura Base):**
    *   [`app_router.dart`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/trasteos_express_frontend/lib/core/config/app_router.dart): Define las rutas del sistema con `go_router` (ej. `/login`, `/home`, `/request-service`, `/tracking/:serviceId`, `/driver-offer`).
    *   [`service_status.dart`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/trasteos_express_frontend/lib/core/enums/service_status.dart): Enum Dart equivalente al backend. Define etiquetas amigables en español (ej. `CREATED` -> 'Creado', `IN_TRANSIT` -> 'En tránsito') y evalúa si un estado es terminal (`isTerminal`).
    *   [`injection_container.dart`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/trasteos_express_frontend/lib/core/di/injection_container.dart): Registro de dependencias globales con `GetIt` (clientes HTTP Dio, sockets, repositorios).
*   **`lib/features/` (Capas Visuales y Lógicas):**
    *   `auth/`: Pantallas de inicio de sesión y registro de clientes y conductores.
    *   `home/`: Interfaz principal. Muestra opciones diferentes si eres Cliente (solicitar servicio) o Conductor (activar disponibilidad).
    *   `socket/`: Controla la conexión del WebSocket con `SocketService` y `SocketCubit`.
    *   `maps/`:
        *   [`tracking_map_screen.dart`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/trasteos_express_frontend/lib/features/maps/presentation/screens/tracking_map_screen.dart): Pantalla principal de seguimiento en vivo con Google Maps, trazado de rutas, indicador de estado y stepper.
    *   `services/` (Lógica de Trasteo):
        *   [`request_service_screen.dart`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/trasteos_express_frontend/lib/features/services/presentation/screens/request_service_screen.dart): Formulario vertical de creación de trasteo (direcciones, ayudantes, inventario y visualización de cotización).
        *   [`driver_offer_screen.dart`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/trasteos_express_frontend/lib/features/services/presentation/screens/driver_offer_screen.dart): Tarjeta visual del conductor para aceptar/rechazar un servicio con temporizador de 15 segundos.

---

## 2. Explicación Simple de los Flujos de Negocio y Lógica Técnica

### A. Ciclo de Vida Consistente (Estados del Trasteo)
El trasteo se mueve a través de estados controlados en el backend, los cuales se replican de inmediato en la app del cliente y conductor mediante WebSockets.

```
[CREATED] ──► [SEARCHING_DRIVER] ──► [DRIVER_ASSIGNED] ──► [DRIVER_ACCEPTED] ──► [DRIVER_ARRIVED]
                                                                                       │
[COMPLETED] ◄── [UNLOADING] ◄── [IN_TRANSIT] ◄── [LOADING] ◄───────────────────────────┘
```
*   **Estados Terminales Especiales (Automáticos):**
    *   `NO_DRIVERS_AVAILABLE`: Si el motor de búsqueda agota todos los lotes de conductores en la zona sin respuestas de aceptación, el servicio finaliza automáticamente en este estado.
    *   `CANCELED_BY_TIMEOUT`: Si el viaje supera el tiempo límite total permitido para búsqueda (90 segundos), se cancela de forma automática para evitar búsquedas infinitas.

---

### B. Asignación por Lotes en Cascada (*Batching* con Operación Atómica)
Para no saturar a los conductores y asegurar la mejor asignación:
1.  **Cercanía:** Al pasar a `SEARCHING_DRIVER`, el backend consulta a los conductores más cercanos en un radio inicial (ej. 3 km) usando la colección ligera `driver_locations`.
2.  **Lotes:** El backend agrupa a los 3 conductores más cercanos y les envía de forma paralela la oferta por WebSocket (`driver:offerReceived`).
3.  **Temporizador:** Los conductores tienen 15 segundos en su pantalla (`driver_offer_screen.dart`) para aceptar.
4.  **Aceptación Segura (Operación Atómica):** El primer conductor que acepte ejecuta una consulta `findOneAndUpdate` en MongoDB que verifica si el campo `driverId` sigue vacío. Esto previene que dos personas tomen el mismo viaje (la base de datos rechaza la segunda petición de inmediato).
5.  **Expansión:** Si nadie acepta en 15 segundos, se expande el radio (a 6 km, luego 12 km) y se ofrece al siguiente lote de conductores.

---

### C. Ubicaciones en Vivo y Optimización geoespacial
En lugar de escribir la posición en vivo del conductor en la tabla principal de `users` (lo cual es lento y bloquea registros grandes de perfil), el backend utiliza la colección de soporte [`driver_locations`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/AppTsOs/apps/backend/src/services/schemas/driver-location.schema.ts):
*   Tiene un **índice `2dsphere`** para calcular distancias esféricas rápidamente en MongoDB.
*   Tiene un **índice `TTL` (Time To Live) de 300 segundos**. Si la app de un conductor se cierra o pierde señal por más de 5 minutos, su registro de ubicación se borra automáticamente en MongoDB. De este modo, el sistema nunca intentará ofertar viajes a un conductor sin conexión activa.

---

### D. Cotización Transparente para Colombia
La tarifa se calcula dinámicamente en pesos colombianos (COP) considerando el tráfico y características del negocio local:

$$\text{Precio} = \text{Tarifa Base} + (\text{Distancia KM} \times \text{Valor KM}) + (\text{Tiempo Estimado Min} \times \text{Valor Min}) + (\text{Ayudantes} \times \text{Tarifa Ayudante}) + \text{Hora Pico}$$

1.  **Google Directions API:** El backend solicita los kilómetros y la duración del viaje considerando el tráfico actual. Si no hay conexión o no existe una clave de API, realiza una aproximación matemática basada en la distancia lineal (fórmula Haversine) con una velocidad estándar de 25 km/h en Bogotá/Medellín.
2.  **Franja de Hora Pico:** Se calcula de forma interna aplicando recargos en horas de congestión (ej. Lunes a Viernes de 6:00-9:00 AM y 5:00-8:00 PM; Sábados de 8:00-12:00 M).
3.  **Redondeo de COP:** El resultado final se redondea automáticamente al millar superior (ej. $153.250 COP se convierte en $154.000 COP) para simplificar la gestión de pagos.
4.  **Ayudantes / Vaciadores:** El cliente puede elegir 0, 1 o 2 ayudantes, lo cual suma un valor fijo a la cotización y se visualiza tanto en la solicitud del cliente como en la oferta del conductor.

---

### E. Inventario vs. Evidencia Multimedia
Para reducir fricción inicial y optimizar el almacenamiento:
*   **Al solicitar el servicio:** El cliente solo responde un formulario estructurado simple (número de habitaciones, cajas, si hay objetos frágiles, pisos y escaleras/ascensor). **No se piden fotos al inicio.**
*   **Durante la ejecución:** Se habilita la colección de evidencias (`evidence`). El conductor o cliente pueden subir fotos únicamente en la carga (`LOADING`), descarga (`UNLOADING`), reporte de daños (`DAMAGE`) o cierre del servicio como prueba física ante disputas.

---

## 3. Hoja de Ruta para Estabilizar el MVP de Prueba con Cautela

Para validar la aplicación sin generar costos excesivos ni comprometer la funcionalidad, sigue este plan de acción secuencial:

### 🚀 Paso 1: Configurar Entorno Seguro y Simulación de APIs (Mocks)
*   **Acción:** Configura un archivo `.env` en la raíz de `AppTsOs/` con las credenciales locales o de base de datos.
*   **Cautela:** Si no deseas incurrir en cobros de Google Maps durante las fases iniciales de testing, puedes omitir temporalmente la clave de Google Maps en el backend. El backend detectará la falta de key y usará el cálculo de distancia Haversine (geodesia matemática) automáticamente sin interrumpir el flujo. En Flutter, puedes inyectar coordenadas de prueba (hardcoded) para ver el marcador simulando movimiento.

### 🔌 Paso 2: Conectar el Formulario de Solicitud de Flutter con el Backend Real
*   **Acción:** En [`request_service_screen.dart`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/trasteos_express_frontend/lib/features/services/presentation/screens/request_service_screen.dart), sustituye las simulaciones de retardo (`Future.delayed`) por peticiones HTTP reales a la API del backend.
*   **Endpoint de Cotización:** Envía los datos de origen/destino y ayudantes a `POST /services/quote` para recibir y renderizar el desglose de precios real calculado en NestJS.
*   **Endpoint de Creación:** Envía la solicitud finalizada a `POST /services` para registrar el trasteo e iniciar el estado `CREATED`.

### 📡 Paso 3: Acoplar la Recepción de la Oferta por Sockets en el Conductor
*   **Acción:** Asegura que la app del conductor escuche el evento WebSocket `'driver:offerReceived'` mediante el `SocketCubit`.
*   **Pantalla de Oferta:** Al recibir el evento, el conductor debe ser redirigido de inmediato a [`driver_offer_screen.dart`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/trasteos_express_frontend/lib/features/services/presentation/screens/driver_offer_screen.dart) con el contador regresivo de 15 segundos y el desglose de ganancias, origen y destino.
*   **Respuesta del Conductor:** Al presionar "Aceptar", dispara una petición HTTP a `PATCH /services/:id/driver-response` con `{ accept: true }`.

### 🛡️ Paso 4: Pruebas de Estrés y Excepciones de Concurrencia
*   **Acción:** Levanta un cliente y dos conductores de prueba simultáneamente en la misma zona.
*   **Validación:** Pide el viaje. Comprueba que ambos conductores reciban la oferta al mismo tiempo. Haz que ambos intenten aceptar. Verifica que solo el primero que presionó el botón quede asignado, y que el segundo reciba una alerta de que la oferta expiró o fue tomada (`'driver:offerTaken'`), previniendo la doble asignación.

### ⏸️ Paso 5: Diferir el Panel Administrativo
*   **Acción:** Deja en pausa (*STOP*) el desarrollo del dashboard web. Para validar el MVP de prueba, puedes realizar la supervisión de los viajes y la aprobación de conductores conectándote a tu base de datos directamente usando MongoDB Compass.

---

## 4. Matriz de Intervención Rápida (Dónde editar ante cambios futuros)

Si necesitas hacer modificaciones al sistema, consulta esta tabla para saber exactamente qué archivos cambiar:

| Si quieres cambiar o agregar... | ...en el Backend NestJS | ...en el Frontend Flutter |
| :--- | :--- | :--- |
| **Las tarifas del trasteo en Colombia** (Base, por KM o minuto) | Modifica la función `getColombiaRate` en [`services.service.ts`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/AppTsOs/apps/backend/src/services/services.service.ts). | *No requiere cambios* (el desglose y costo final se calculan en backend). |
| **Los horarios o reglas de la Hora Pico** | Edita la lógica en `isColombiaPeakHour` en [`services.service.ts`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/AppTsOs/apps/backend/src/services/services.service.ts). | *No requiere cambios* (se gestiona de forma centralizada en el servidor). |
| **El tamaño del lote (ej. ofrecer a 5 conductores en vez de 3)** | Modifica la variable `assignmentBatchSize` en [`services.service.ts`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/AppTsOs/apps/backend/src/services/services.service.ts). | *No requiere cambios* (el backend calcula y segmenta los lotes). |
| **La duración de la oferta del conductor** (ej. de 15s a 20s) | Modifica `batchTimeoutMs` en [`services.service.ts`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/AppTsOs/apps/backend/src/services/services.service.ts). | Modifica la variable `_secondsLeft` en [`driver_offer_screen.dart`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/trasteos_express_frontend/lib/features/services/presentation/screens/driver_offer_screen.dart). |
| **Un nuevo estado operativo del trasteo** | 1. Agrégalo en [`service-status.enum.ts`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/AppTsOs/packages/shared/src/enums/service-status.enum.ts).<br>2. Define las transiciones permitidas en `validateStatusTransition` en [`services.service.ts`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/AppTsOs/apps/backend/src/services/services.service.ts). | 1. Agrégalo en el enum de [`service_status.dart`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/trasteos_express_frontend/lib/core/enums/service_status.dart).<br>2. Agrega su etiqueta en `displayLabel` y adáptalo en el stepper de [`tracking_map_screen.dart`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/trasteos_express_frontend/lib/features/maps/presentation/screens/tracking_map_screen.dart). |
| **Los campos solicitados en el Inventario** | 1. Actualiza el DTO `CreateServiceDto`.<br>2. Modifica el esquema en [`service.schema.ts`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/AppTsOs/apps/backend/src/services/schemas/service.schema.ts). | 1. Actualiza el formulario en `_buildStep2()` de [`request_service_screen.dart`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/trasteos_express_frontend/lib/features/services/presentation/screens/request_service_screen.dart).<br>2. Envía los nuevos campos en la petición del API. |
| **Un nuevo evento de comunicación en tiempo real (WebSocket)** | 1. Registra el evento en [`socket-events.ts`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/AppTsOs/packages/shared/src/socket-events.ts).<br>2. Emite el payload desde [`services.gateway.ts`](file:///c:/Users/brik3/Desktop/IntegraciónAppTsOs/AppTsOs/packages/shared/src/services/services.gateway.ts). | 1. Registra el listener en `SocketService`.<br>2. Agrega el handler correspondiente en `SocketCubit`. |
| **La dirección IP o puerto del servidor de desarrollo** | Modifica `MONGODB_URI` o variables de red en `AppTsOs/.env`. | Modifica la URL de conexión en `lib/core/network/api_client.dart` y en la inicialización del socket. |
