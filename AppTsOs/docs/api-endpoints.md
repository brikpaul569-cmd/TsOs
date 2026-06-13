# Documentación de Endpoints - Backend Trasteos

## Autenticación

### POST /auth/register
Registrar usuario cliente.
- Body:
  - `name` (string)
  - `email` (string)
  - `password` (string)
  - `phone` (string)
  - `role` (opcional, `USER`)
- Response: 201 con mensaje de éxito.

### POST /auth/register-driver
Registrar conductor.
- Body:
  - `name` (string)
  - `email` (string)
  - `password` (string)
  - `phone` (string)
  - `vehicle` (object): `plate`, `brand`, `model`
  - `vehicleType` (opcional): `MOTO`, `CAMIONETA`, `FURGON`, `CAMION`
  - `vehicleColor` (opcional)
  - `cargoCapacity` (opcional)
- Response: `AuthResponse` con `accessToken`, `userId` y `user`.

### POST /auth/login
Login de usuario o conductor.
- Body:
  - `email` (string)
  - `password` (string)
- Response: `AuthResponse`.

---

## Servicios

### POST /services
Crear un nuevo servicio.
- Body:
  - `origin` (GeoJSON Point)
  - `destination` (GeoJSON Point)
  - `originAddress` (string)
  - `destinationAddress` (string)
  - `vehicleType` (enum ServiceType)
  - `totalPrice` (number)
  - `furnitureImages` (opcional, array de strings)
  - `userId` (string)
- Response: servicio creado.

### POST /services/quote
Cotizar un servicio.
- Body:
  - `origin` (GeoJSON Point)
  - `destination` (GeoJSON Point)
  - `vehicleType` (enum ServiceType)
- Response:
  - `distanceInKm`
  - `estimatedPrice`
  - `currency`

### POST /services/search-drivers
Buscar conductores cercanos.
- Body:
  - `origin` (GeoJSON Point)
  - `vehicleType` (opcional)
  - `maxDistanceMeters` (opcional)
- Response: lista de conductores filtrados por tipo de vehículo.

### POST /services/:id/assign-driver
Asignar conductor a un servicio.
- Body:
  - `driverId` (string)
- Response: servicio actualizado.

### PATCH /services/:id/status
Actualizar estado del servicio.
- Body:
  - `status` (enum ServiceStatus avanzado)
  - `driverId` (opcional, para `DRIVER_ASSIGNED`)
- Response: servicio con nuevo estado.

### POST /services/:id/driver-response
Respuesta del conductor a la oferta.
- Body:
  - `accept` (boolean)
- Response: servicio actualizado según aceptación.

### POST /services/driver/location
Actualizar ubicación del conductor.
- Body:
  - `origin` (GeoJSON Point)
  - `serviceId` (opcional)
- Response: servicio con la ubicación actualizada.

---

## WebSocket

### `ServicesGateway`
Eventos emitidos por servicio:
- `serviceUpdated`
- `service:created`
- `driverAssigned`
- `driverAccepted`
- `driverArrived`
- `loadingStarted`
- `inTransit`
- `unloadingStarted`
- `serviceCompleted`
- `driverLocation`

---

## Observaciones

- La documentación oficial está disponible en Swagger en `/api-docs`.
- Este documento se genera como referencia de los contratos actuales sin cambiar ninguna API existente.
