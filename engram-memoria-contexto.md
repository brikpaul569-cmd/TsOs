# Memoria Engram — IntegracionAppTsOs (Trasteos Express)

> **Tipo de Archivo:** Memoria de Contexto (Engram)  
> **Propósito:** Mantener el estado global del proyecto, arquitectura y próximos pasos para la IA o desarrolladores que retomen el trabajo en el futuro.  
> **Inspiración/Estándar:** Flujos de trabajo basados en el repositorio de [Gentleman-Programming](https://github.com/Gentleman-Programming).

---

## 1. Contexto Global del Proyecto
**Nombre del Proyecto:** IntegracionAppTsOs
**Trasteos Express (TsOs)** es una plataforma de mudanzas bajo demanda (tipo Uber/DiDi) en Colombia. Permite conectar clientes con conductores para realizar trasteos, calculando el precio de forma dinámica e integrando seguimiento en tiempo real.

### Stack Tecnológico:
* **Backend:** NestJS, MongoDB (Mongoose), WebSockets (Socket.IO), JWT Auth.
* **Frontend:** Flutter (Mobile App), BLoC/Cubit, GetIt (DI), go_router, Dio, socket_io_client.
* **Shared:** Paquete compartido en TypeScript con enums e interfaces (`AppTsOs/packages/shared`).

---

## 2. Estado Actual (Snapshot)

### Logros Completados (Hasta Sprint 9 - Ponytail Hardening)
* **Autenticación y Roles:** Registro/Login de clientes y conductores con JWT.
* **Motor de Cotización:** Base + km + minutos + ayudantes + hora pico (lógica centralizada en backend).
* **Gestión Geoespacial:** Colección `driver_locations` en MongoDB (2dsphere + TTL).
* **Flujo WebSocket:** Salas activas, reconexión automática en Flutter, emisión de eventos por lote (radios de 3/6/12 km).
* **Frontend (Flutter):** Arquitectura sólida (Cubit + DI). `HomeScreen`, `TrackingMapScreen`, y `DriverOfferScreen` conectadas parcialmente.
* **Gestión de Errores & Resiliencia:** Cron de reconciliación cada 10s en el backend para servicios colgados. Manejo tipado de `DioException` en Flutter.

### Resumen para Sincronización Global (mem_save)
> **Observación:** Proyecto 'IntegracionAppTsOs' inicializado. El desarrollo ha completado exitosamente el Sprint 9 (Ponytail Hardening), estableciendo un motor de cotización robusto (COP), autenticación por roles y un motor de asignación por lotes vía WebSockets. La arquitectura Clean Architecture (Flutter) y Modular Monolith (NestJS) está sincronizada mediante un paquete compartido de TypeScript. El bloqueo principal es la activación de Billing en GCP para la visualización interactiva de Google Maps.

### Bloqueos Actuales
* **Google Maps API:** Configurada en código (Backend y Flutter) pero requiere **activar facturación (Billing) en GCP** para que el mapa deje de mostrarse en gris (Background plano) y funcionen las llamadas sin error.

### Sprint Actual (Sprint 10) - Pendientes Inmediatos
1. Redirigir al conductor automáticamente a `DriverOfferScreen` cuando recibe `driver:offerReceived` por sockets.
2. UI de búsqueda por lotes en el lado del cliente (mostrar eventos `service:batchExpanded`).
3. Activar disponibilidad real del conductor (botón Switch conectado al backend).
4. Endpoint `/health` para mantener el servidor (Render) activo.

---

## 3. Hoja de Ruta (Roadmap Estilo DiDi)
1. **Rediseño del Home Principal:** Mapa a pantalla completa con tarjeta flotante inferior ("¿A dónde vamos?").
2. **Pantalla de Búsqueda de Direcciones:** Origen/Destino con autocompletado (requiere API de Google Places).
3. **Confirmación y Cotización:** Pantalla con la ruta dibujada (Polyline) y desglose de cotización.
4. **Vinculación WebSocket Completa:** Notificación push o modal premium para la oferta del conductor (15 segundos para aceptar).

---

## 4. Gestión de esta Memoria Engram (Instrucciones)

Siguiendo las mejores prácticas de mantenibilidad y contexto (basadas en los estándares promovidos en repositorios como Gentleman-Programming):

### ¿Cómo comprobar la memoria actual?
Simplemente abre o pídele a la IA que lea este archivo:
```bash
cat engram-memoria-contexto.md
# O en el IDE, abre el archivo en la raíz del proyecto.
```

### ¿Cómo actualizar / guardar nuevos cambios en la memoria?
1. Al finalizar un Sprint o resolver un bug importante, edita la sección **"Estado Actual (Snapshot)"**.
2. Mueve los pendientes resueltos de **"Sprint Actual"** a **"Logros Completados"**.
3. Mantén los comandos de Git limpios y atómicos.

```bash
git add engram-memoria-contexto.md
git commit -m "docs: actualizar memoria engram con cierre del sprint 10"
git push
```

### ¿Cómo crear una memoria desde cero para otro microservicio/módulo?
1. Crea un archivo en la raíz del sub-proyecto (ej. `apps/backend/engram-backend.md`).
2. Copia la estructura base (Contexto, Estado Actual, Roadmap, Reglas).
3. Asegúrate de incluir enlaces a referencias de arquitectura o librerías clave utilizadas.

---
**Nota para el Agente (IA):** Siempre que se inicie una nueva sesión de trabajo con este proyecto, lee primero este archivo (`engram-memoria-contexto.md`), seguido de `estado-general-del-proyecto.md` y `roadmap_and_analysis.md` para recuperar todo el contexto operativo.
