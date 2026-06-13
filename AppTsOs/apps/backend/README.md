# Trasteos Backend

Basic setup and API notes for the backend.

**Environment variables**
- `MONGODB_URI` : MongoDB connection string (e.g. `mongodb://localhost:27017/trasteos`)
- `JWT_SECRET` : JWT signing secret
- `JWT_EXPIRES_IN` : JWT expiry (e.g. `3600s`)
- `GOOGLE_MAPS_API_KEY` : (optional) Google Directions API key for route-based quotes
- `PORT` : server port (default 3000)

**Run seed**
1. Ensure `MONGODB_URI` points to your DB.
2. From workspace root run: `node apps/backend/scripts/seed.js`
   - Seed users have password `seed` (hashed in script).

**Swagger**
- API docs available at `/api-docs` after starting the server.
- Bearer auth supported in Swagger UI.

**API Endpoints**
- `POST /auth/register` - registrar usuario cliente.
- `POST /auth/register-driver` - registrar conductor.
- `POST /auth/login` - iniciar sesión y recibir token JWT.
- `GET /auth/me` - obtener datos del usuario autenticado.
- `GET /auth/admin-check` - verificar permisos de administrador.
- `POST /services/search-drivers` - buscar conductores cercanos.
- `POST /services/quote` - cotizar un servicio por origen, destino y tipo de vehículo.
- `POST /services` - crear un nuevo servicio.
- `GET /services` - listar servicios.
- `GET /services/:id` - obtener servicio por ID.
- `PATCH /services/:id/status` - actualizar estado de servicio.
- `POST /services/:id/assign-driver` - asignar conductor a servicio.
- `POST /services/:id/driver-response` - conductor acepta o rechaza oferta.
- `POST /services/driver/location` - actualizar ubicación del conductor.

**WebSocket events (Socket.io)**
- Client emits: `joinService` with payload `{ serviceId }` to join a service room.
- Server emits: `joinedService` `{ serviceId }` to confirm join.
- Server emits: `serviceUpdated` `{ serviceId, status, driverId? }` on status changes.
- Server emits: `driverAssigned` `{ serviceId, driver }` when a driver is assigned.
- Server emits: `driverLocation` `{ serviceId?, driverId, coordinates, timestamp }` when driver updates location.

**Postman**
- Use the provided `postman/Trasteos.postman_collection.json` collection.
- Set environment variables for base URL and saved JWT tokens.

**Notes**
- Seed creates a user and a driver with email `user1@example.com` / `driver1@example.com` and password `seed`.
- Driver accept/decline endpoint: `POST /services/:id/driver-response` (protected, DRIVER role) with `{ accept: boolean }`.

***
If you want, I can add Swagger decorators to controllers and DTOs next for richer docs.
