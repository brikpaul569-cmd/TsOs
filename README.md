# Trasteos Express - Integración Total (Backend + Frontend)

![Trasteos Express](https://img.shields.io/badge/Trasteos_Express-MVP-blue?style=for-the-badge)
![NestJS](https://img.shields.io/badge/NestJS-E0234E?style=for-the-badge&logo=nestjs&logoColor=white)
![Flutter](https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white)
![MongoDB](https://img.shields.io/badge/MongoDB-4EA94B?style=for-the-badge&logo=mongodb&logoColor=white)

Trasteos Express es una plataforma integral (estilo Uber/DiDi) especializada en mudanzas y acarreos de carga. Este repositorio contiene el **monorepo** completo, abarcando tanto el **Backend** (NestJS + MongoDB) como el **Frontend Móvil** (Flutter), estructurado bajo principios de Clean Architecture y escalabilidad.

---

## 🏗️ Arquitectura del Sistema

El sistema opera bajo un flujo de ciclo de vida consistente mediante WebSockets para comunicación en tiempo real y MongoDB para almacenamiento robusto.

### Backend (`AppTsOs/`)
Construido como un Modular Monolith en NestJS.
- **`apps/backend`**: Lógica de negocio core.
  - **Auth & Users**: Autenticación con JWT, roles (`USER`, `DRIVER`, `ADMIN`), y perfiles de conductores.
  - **Maps**: Integración con Google Directions API para cotización dinámica de distancias y tráfico.
  - **Services**: Motor principal de mudanzas. Manejo de estados transaccionales, inventarios estructurados, cálculo de precios por hora pico/ayudantes, y orquestador de WebSockets (`ServicesGateway`).
- **`packages/shared`**: Tipos, DTOs y enumeraciones compartidas (`ServiceStatus`, `QuoteResponse`) para mantener estricta consistencia en toda la red.
- **Asignación en Cascada**: Algoritmo que agrupa conductores cercanos en lotes, les ofrece el trasteo por un timeout de 15 segundos mediante WebSockets, y expande el radio progresivamente hasta conseguir un conductor (`DRIVER_ACCEPTED`) o abortar (`NO_DRIVERS_AVAILABLE`).
- **Ubicaciones en vivo**: Se manejan en una colección ligera con índices `2dsphere` y `TTL` (limpieza automática a los 5 minutos) para proteger el rendimiento de la DB principal.

### Frontend (`trasteos_express_frontend/`)
Desarrollado en **Flutter** empleando `flutter_bloc` para reactividad y estado, y `go_router` para enrutamiento.
- **Request Service Flow**: Interfaz amigable para solicitar trasteos, elegir cantidad de ayudantes, definir el tamaño del inventario y revisar la cotización detallada en tiempo real.
- **Tracking Map**: Mapa en vivo (Google Maps Flutter) con renderizado dinámico del conductor, ruta de viaje y un "stepper" intuitivo del estado del servicio.
- **Sockets en BloC**: `SocketCubit` maneja toda la transmisión en tiempo real, desde la recepción de una oferta de viaje para un conductor hasta la notificación de llegada para el cliente.

---

## 📊 Flujo de Estados del Servicio (Lifecycle)

El modelo de datos controla rigurosamente la transición entre estados:

```text
[CREATED] ──► [SEARCHING_DRIVER] ──► [DRIVER_ASSIGNED] ──► [DRIVER_ACCEPTED] ──► [DRIVER_ARRIVED]
                                                                                       │
[COMPLETED] ◄── [UNLOADING] ◄── [IN_TRANSIT] ◄── [LOADING] ◄───────────────────────────┘
```
**Excepciones automáticas**: `NO_DRIVERS_AVAILABLE` (falló la cascada), `CANCELED_BY_TIMEOUT` (superó límite máximo).

---

## 💰 Cotización Dinámica 

La tarifa se calcula en el servidor (COP) considerando el entorno colombiano:
`Precio = Tarifa Base + (Distancia KM × Precio KM) + (Tiempo Minutos × Precio Minuto) + (Ayudantes × Tarifa Ayudante) + Recargo Hora Pico`

*(La API cuenta con un fallback matemático de distancia Haversine si Google Directions falla).*

---

## 🚀 Requisitos e Inicialización

### Prerrequisitos
- Node.js (v18+)
- Flutter SDK (v3.19+)
- MongoDB (Atlas o Local)

### 1. Backend
```bash
cd AppTsOs/apps/backend
# Instalar dependencias
npm install
# Crear archivo .env basado en variables de entorno (MongoDB, JWT_SECRET)
# Iniciar servidor
npm run start:dev
```

### 2. Frontend
```bash
cd trasteos_express_frontend
# Instalar dependencias
flutter pub get
# Correr en emulador o dispositivo físico
flutter run
```

---
*Documentación generada y mantenida automáticamente para el MVP.*
