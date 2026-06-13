# Especificación de Arquitectura y Plan de Proyecto: MVP Trasteos (Estilo Uber)
**Proyecto:** Plataforma de Mudanzas y Trasteos Cortos Bajo Demanda  
**Ubicación:** Bogotá, Colombia  
**Rol de Desarrollo:** Freelance Solodev (100% Full-Stack)  
**Entorno de Hardware:** 16 GB RAM  
**Fecha:** Mayo, 2026  

---

## 1. Introducción y Propósito del Documento
Este documento constituye el **análisis profundo y especificación de arquitectura** para el desarrollo de un Producto Mínimo Viable (MVP) enfocado en conectar usuarios que necesitan trasteos pequeños/medianos con conductores de furgones y camionetas de carga en el perímetro de Bogotá.

Como **Solodev**, el éxito de este proyecto radica en la mitigación de riesgos de desarrollo, la optimización del tiempo de entrega y el control de costos de infraestructura. Este documento analiza la viabilidad técnica, define el alcance estricto, establece un cronograma realista y evalúa la arquitectura idónea para este escenario.

---

## 2. El Factor Uber: Evaluación de la Arquitectura RIBs

El cliente o la documentación sugiere el uso potencial de **RIBs (Router-Interactor-Builder)**, el framework de arquitectura móvil multiplataforma de Uber. A continuación, se presenta un análisis arquitectónico de su viabilidad para este MVP.

### ¿Qué es RIBs?
RIBs es un patrón estructurado donde la lógica de negocio (y no la jerarquía de vistas) maneja la aplicación. Se basa en tres componentes:
*   **Builder (Constructor):** Instancia los módulos y resuelve dependencias (Dependency Injection).
*   **Interactor (Interactor):** Aloja la lógica de negocio pura, interactúa con servicios de datos y procesa el estado del flujo.
*   **Router (Enrutador):** Controla las transiciones entre diferentes ámbitos (RIBs hijos) basándose en el estado de la aplicación.

### Matriz de Decisión: RIBs vs. Feature-Based Architecture (Solodev)

| Criterio | Arquitectura RIBs (Uber) | Feature-Based Clean Architecture (Recomendada) |
| :--- | :--- | :--- |
| **Curva de Aprendizaje** | Alta. Requiere entender patrones Rx, inyección jerárquica compleja y herramientas de generación de código. | Baja/Media. Se basa en convenciones estándar de React Native y custom hooks. |
| **Tiempo de Desarrollo** | Muy Alto. Elevada cantidad de archivos y *boilerplate* para definir flujos sencillos. | Bajo. Enfoque modular donde cada funcionalidad se implementa de manera directa. |
| **Consumo de Hardware** | Medio. Requiere herramientas de análisis estático adicionales en local. | Bajo. Fluido en laptops de 16 GB de RAM. |
| **Ecosistema React Native** | Pobre. RIBs fue diseñado para Swift y Java/Kotlin nativos. Forzarlo en Expo es complejo. | Nativo. Totalmente compatible con `expo-router` y el ciclo de vida de componentes React. |
| **Mantenibilidad (1 Dev)** | Complejo de depurar para un solo desarrollador debido a la abstracción de flujos. | Excelente. El código se organiza intuitivamente según la funcionalidad visual y lógica. |

### Dictamen Técnico
> [!CAUTION]
> **Veredicto: Desaconsejado para el MVP.**  
> RIBs es una arquitectura excelente para equipos de 50+ ingenieros móviles que trabajan en paralelo sobre la misma app. Para un Solodev, implementar RIBs en un flujo híbrido con Expo resultará en **overengineering masivo**, retrasando el MVP entre un 200% y un 300% debido a la excesiva fricción para crear componentes simples.
>
> **Arquitectura Propuesta:** **Clean Architecture orientada a Features** en la App Móvil, con **Zustand** para la gestión de estados globales muy ligeros (sesión, viaje activo) y **Expo Router** para el enrutamiento declarativo basado en archivos.

---

## 3. Pila Tecnológica (Stack) y Justificación

Para optimizar recursos y velocidad, la arquitectura técnica se estructura de la siguiente manera:

```
                  ┌──────────────────────────────────────────────┐
                  │                 CLIENTES APPS                │
                  │  React Native (Expo) - App Móvil Multirrol    │
                  │  Next.js (Tailwind + shadcn/ui) - Web Admin  │
                  └──────────────┬────────────────┬──────────────┘
                                 │                │
                        HTTP REST│                │WebSockets
                        (Axios)  │                │(Socket.io)
                                 ▼                ▼
                  ┌──────────────────────────────────────────────┐
                  │                NESTJS BACKEND                │
                  │        (API REST, Auth, WS Gateways)         │
                  └──────────────────────┬───────────────────────┘
                                         │
                                         ▼
                  ┌──────────────────────────────────────────────┐
                  │                 DATOS & CLOUD                │
                  │   MongoDB Atlas (Índice Geoespacial 2dsphere) │
                  │   Google Maps API (Cotización y Rutas)       │
                  └──────────────────────────────────────────────┘
```

### 1. Backend: NestJS + TypeScript
*   **Modularidad:** NestJS proporciona una estructura basada en módulos, controladores y servicios que facilita la mantenibilidad y la inyección de dependencias nativa.
*   **Velocidad de ejecución:** Basado en Node.js, maneja eficientemente operaciones de E/S asíncronas, crucial para múltiples conexiones concurrentes de geolocalización.
*   **Compatibilidad de código:** Compartir interfaces de TypeScript entre backend y frontend reduce significativamente los errores de integración.

### 2. Base de Datos: MongoDB Atlas
*   **Geolocalización Nativa:** MongoDB posee soporte integrado para objetos GeoJSON y consultas indexadas en `2dsphere`.
*   **Consulta Clave ($near):** Localizar conductores disponibles a la redonda se resuelve con una consulta nativa de base de datos sin lógica compleja de backend:
    ```javascript
    {
      location: {
        $near: {
          $geometry: { type: "Point", coordinates: [ long, lat ] },
          $maxDistance: 3000 // 3 kilómetros a la redonda
        }
      }
    }
    ```
*   **Esquemas Flexibles:** Permite iterar rápidamente en los datos del servicio (imágenes, metadatos del vehículo) sin migraciones SQL complejas en fase MVP.

### 3. Tiempo Real: WebSockets (Socket.io)
*   **Eficiencia:** En lugar de realizar polling constante por HTTP (que saturaría la base de datos y la red), Socket.io permite una conexión dúplex permanente. El servidor "empuja" las coordenadas en vivo del conductor a la sala del cliente (`socket.join(serviceId)`).

### 4. App Móvil: React Native + Expo (Managed Workflow)
*   **App Única Multirrol:** Un solo desarrollo compilable para iOS y Android. Mediante variables de estado global de usuario, se renderiza la UI del Cliente (`app/(user)`) o del Conductor (`app/(driver)`), simplificando la publicación en tiendas y la compartición de lógica (Sockets, HTTP Clients).
*   **Managed Workflow (Expo):** Evita el uso local de Android Studio / Xcode para compilar código nativo. Usando la app de desarrollo **Expo Go** y delegando los builds finales a **EAS Build** (en la nube de Expo), tu RAM de 16 GB se mantendrá optimizada y rápida.

---

## 4. Definición Detallada del Alcance (Scope)

Para garantizar un desarrollo ágil y acotado, el MVP se define de la siguiente manera:

### Módulos y Funcionalidades IN-SCOPE

#### A. Aplicación Móvil (Flujo del Cliente - Usuario)
1.  **Registro/Autenticación:** Creación de cuenta con Email/Contraseña y login seguro por JWT.
2.  **Módulo de Mapa e Ubicación:**
    *   Selección interactiva del punto de Origen en el mapa (`react-native-maps`).
    *   Ingreso manual o geocodificado (`Geocoding API`) del punto de Destino.
3.  **Cotizador de Trasteo:**
    *   Selección del tamaño del furgón/vehículo requerido (Pequeño, Mediano, Grande).
    *   Carga de 1 a 3 fotos de los muebles a transportar (subida a Cloudinary o S3).
    *   Visualización de tarifa calculada dinámicamente y precalculada en el Backend.
4.  **Flujo en Tiempo Real (Seguimiento):**
    *   Pantalla de espera mientras el backend busca conductores a la redonda.
    *   Al ser aceptado, visualización de la tarjeta de conductor asignado (Placa, nombre, celular).
    *   Visualización en el mapa del marcador del furgón moviéndose en vivo.
5.  **Flujo de Finalización:**
    *   Pantalla de confirmación de entrega y calificación ficticia (1-5 estrellas).

#### B. Aplicación Móvil (Flujo del Conductor)
1.  **Registro y Validación:** Registro de datos del conductor + detalles del furgón (Placa, Modelo, Capacidad).
2.  **Módulo de Disponibilidad:** Botón maestro "Conectarse / Desconectarse" (cambia el estado de disponibilidad del conductor en la base de datos).
3.  **Módulo de Ofertas en Vivo:**
    *   Recepción de notificaciones en tiempo real cuando un usuario solicita un servicio a menos de 3 km de distancia.
    *   Visualización de mapa origen-destino, distancia estimada y valor total de la ganancia.
    *   Botón para "Aceptar Servicio".
4.  **Navegación y Tracking (Background Location):**
    *   Uso de `expo-location` y `expo-task-manager` para enviar las coordenadas del conductor al backend cada 10 metros o 5 segundos mientras el viaje esté activo, incluso con la pantalla apagada.
5.  **Flujo del Viaje (Stepper de Estados):**
    *   Botones de control de viaje: "Llegué a origen" -> "Iniciar traslado" -> "Finalizar viaje".

#### C. Panel Administrativo Web (Next.js)
1.  **Dashboard de Operaciones:**
    *   Métrica de volumen de ventas totales en COP.
    *   Número de conductores activos/conectados.
    *   Cantidad de trasteos completados y cancelados en el día.
2.  **Gestión de Conductores:**
    *   Tabla con solicitudes de registro de conductores.
    *   Botón administrativo para "Aprobar" o "Rechazar" conductor (cambia su estado para poder recibir viajes).
3.  **Monitoreo en Tiempo Real:**
    *   Mapa general de Bogotá donde se visualizan los servicios activos actuales como marcadores interactivos.

---

### Módulos y Funcionalidades OUT-OF-SCOPE (Post-MVP)
*   **Integración de Pasarelas de Pago:** Toda la lógica del MVP asumirá pago simulado. El cobro en la vida real se manejará en efectivo o transferencia directa (Nequi/Daviplata) por fuera del sistema.
*   **Chat nativo:** Se sustituirá por botones de contacto directo para disparar llamadas de voz nativas o abrir WhatsApp con el número del conductor/cliente preestablecido.
*   **Rutas con múltiples paradas:** El MVP solo admite un origen y un destino fijo.
*   **Sistema de cupones, referidos y descuentos complejos:** Lógica no prioritaria para el lanzamiento técnico.

---

## 5. Máquina de Estados del Servicio (Core Lógico)

Toda la sincronización de la plataforma se basa en la transición secuencial y controlada de un único campo `status` en la colección `services` de la base de datos.

### Transición de Estados y Acciones Asociadas

```
[PENDING] --(User Solicita)--> [SEARCHING] --(Driver Acepta)--> [ASSIGNED] 
                                                                    │
[IN_TRANSIT] <--(Inicia Viaje)-- [ARRIVED] <--(Conductor Llega)-- [ON_WAY]
     │
     └──(Conductor Entrega)--> [DELIVERED] --(Finalizar Trasteo)--> [COMPLETED]
```

| Estado | Origen de Transición | Acción Desencadenante | Evento HTTP / Socket Generado |
| :--- | :--- | :--- | :--- |
| **PENDING** | - | Usuario ingresa origen/destino y cotiza el precio. El registro se crea en base de datos. | `POST /services/quote` |
| **SEARCHING** | `PENDING` | Usuario presiona "Confirmar Servicio". El backend busca conductores activos a la redonda. | HTTP `PATCH /services/:id/request` + Broadcast por Socket a conductores cercanos. |
| **ASSIGNED** | `SEARCHING` | Un conductor presiona "Aceptar Servicio" en su app. | HTTP `PATCH /services/:id/accept` + Sockets unen a cliente y conductor en canal único (`serviceId`). |
| **ON_WAY** | `ASSIGNED` | Conductor presiona "Iniciar camino a origen" en la app. | Emisión WebSocket a la sala: `status_changed` a `ON_WAY`. |
| **ARRIVED** | `ON_WAY` | Conductor llega a la ubicación del cliente y presiona "Llegué a Origen". Comienza proceso de carga. | Emisión WebSocket a la sala: `status_changed` a `ARRIVED`. |
| **IN_TRANSIT** | `ARRIVED` | Muebles cargados de forma segura. El conductor presiona "Iniciar traslado a destino". | Emisión WebSocket a la sala: `status_changed` a `IN_TRANSIT`. |
| **DELIVERED** | `IN_TRANSIT` | Conductor llega al destino final y presiona "Entregado en destino". Inicia proceso de descarga. | Emisión WebSocket a la sala: `status_changed` a `DELIVERED`. |
| **COMPLETED** | `DELIVERED` | Descarga de muebles completada. Conductor presiona "Finalizar Trasteo". Pago simulado registrado. | HTTP `PATCH /services/:id/complete` + WebSocket cierra la sala del servicio. |
| **CANCELLED** | `SEARCHING` o `ASSIGNED` | Usuario o conductor presiona "Cancelar". Solo válido bajo reglas estrictas (ej. antes de que el conductor inicie trayecto). | HTTP `PATCH /services/:id/cancel` + Emisión de cancelación a contraparte. |

---

## 6. Fases de Desarrollo y Planificación Temporal (Solodev)

Considerando una dedicación a tiempo completo de un desarrollador experimentado (35 a 40 horas semanales), el proyecto se estima en un cronograma de **8 semanas de desarrollo**.

### Cronograma de Gantt Estimado (Semanas)

```
Fase 1: Infraestructura y DB   [W1]      ■
Fase 2: Backend Core (REST)    [W2]      ■■
Fase 3: Mapas e Img Upload     [W3]        ■■
Fase 4: App Móvil UI Base      [W4]          ■■
Fase 5: Geolocalización Bg     [W5]            ■■
Fase 6: WebSockets & Sync      [W6]              ■■
Fase 7: Web Admin Dashboard    [W7]                ■■
Fase 8: QA, Ajustes y Deploy   [W8]                  ■■
```

---

### Desglose de Fases de Desarrollo

#### Fase 1: Inicialización e Infraestructura (Semana 1)
*   **Objetivo:** Crear el entorno físico de trabajo y aprovisionar las cuentas cloud gratuitas.
*   **Entregables:**
    *   Estructura monorepo local con las subcarpetas del proyecto.
    *   Cluster gratuito en MongoDB Atlas con configuración de IP whitelist de desarrollo (`0.0.0.0/0`).
    *   Proyecto en Google Cloud Console con APIs activadas y restricciones de seguridad por API Key.
    *   Servidor base de NestJS y aplicación base en Expo corriendo localmente.

#### Fase 2: Backend Core - API REST y Autenticación (Semana 2)
*   **Objetivo:** Crear la lógica de base de datos y la seguridad de acceso a la plataforma.
*   **Entregables:**
    *   Esquema de base de datos Mongoose para usuarios (discriminando datos de conductor de los datos de cliente).
    *   Esquema de base de datos para servicios (coordenadas en GeoJSON).
    *   Autenticación por JWT (Registro, Login, Recuperación simulada).
    *   Seguridad de rutas basada en roles (`@Roles('DRIVER')`, `@Roles('USER')`).

#### Fase 3: Algoritmo de Cotización y Carga de Archivos (Semana 3)
*   **Objetivo:** Habilitar el core financiero y de volumen de mudanza.
*   **Entregables:**
    *   Integración de Google Directions API en NestJS para calcular distancias exactas (Km) y tiempos.
    *   Fórmula matemática implementada en backend para calcular precios de mudanza según kilómetros y tamaño de furgón.
    *   Servicio de subida de fotos (Cloudinary o AWS S3) para registrar el estado y volumen de los muebles en el backend.
    *   Endpoints HTTP para cotización y creación de viaje.

#### Fase 4: App Móvil - Flujo de Interfaz y Mapas Base (Semana 4)
*   **Objetivo:** Construir la interfaz de usuario en React Native para cliente y conductor.
*   **Entregables:**
    *   Configuración de `expo-router` con navegación protegida por estado de sesión.
    *   Integración visual de `react-native-maps` renderizando la ubicación real del usuario.
    *   Formularios móviles para registro de vehículos para conductores.
    *   Diseño de pantallas de cotización de cliente con selección de tamaño y subida de imágenes locales.

#### Fase 5: Localización en Segundo Plano y Ofertas (Semana 5)
*   **Objetivo:** Controlar el tracking de los conductores activos.
*   **Entregables:**
    *   Integración de `expo-location` y `expo-task-manager` en el rol del conductor.
    *   Configuración del servicio móvil para enviar periódicamente la latitud/longitud en segundo plano al backend.
    *   Desarrollo de consulta geoespacial `$near` en el backend para filtrar solicitudes y enviarlas a los furgones calificados en el área.

#### Fase 6: Tiempo Real y Sincronización WebSocket (Semana 6)
*   **Objetivo:** Enlazar en vivo la ubicación del transportador y las pantallas de los usuarios.
*   **Entregables:**
    *   Creación del Gateway de WebSockets en NestJS.
    *   Lógica móvil para conectarse al Socket al iniciar viaje y desconectarse al finalizar.
    *   Visualización interactiva en el mapa del cliente del marcador del conductor moviéndose fluido en tiempo real.
    *   Sincronización del stepper de estados entre ambas aplicaciones.

#### Fase 7: Panel de Administración Web (Semana 7)
*   **Objetivo:** Desarrollar el panel de control del backoffice operativo.
*   **Entregables:**
    *   Estructura web Next.js integrada con Tailwind CSS y componentes listos de `shadcn/ui`.
    *   Gráficas analíticas de ingresos diarios e históricos extraídas de MongoDB.
    *   Módulo para que el administrador pueda aprobar/rechazar documentos de conductores registrados.
    *   Visualizador en vivo de viajes activos sobre el mapa de Bogotá.

#### Fase 8: Pruebas, Ajustes de Costos y Despliegue (Semana 8)
*   **Objetivo:** Asegurar la robustez de la aplicación y publicarla en entornos de prueba estables.
*   **Entregables:**
    *   Despliegue del Backend NestJS en Render o Railway.
    *   Configuración de base de datos MongoDB Atlas en producción con restricciones estrictas de IPs del servidor backend.
    *   Generación de APK de prueba usando EAS Build de Expo para realizar testeo físico en celulares Android.
    *   Entrega de documentación de uso y manual de administración de APIs.

---

## 7. Gestión y Control de Riesgos (Guía Freelance)

### 1. Control de Costos de Google Cloud Platform
*   **Riesgo:** Consultas repetitivas a la API de Maps (Directions y Geocoding) durante el desarrollo local pueden generar cobros inesperados.
*   **Mitigación:** 
    *   **Caché en Backend:** Almacenar en caché consultas de coordenadas comunes utilizando una base de datos local ligera (Redis o incluso colecciones temporales de MongoDB) para evitar llamadas duplicadas a la API por la misma dirección.
    *   **Simulación en Entorno Local (`Mocks`):** Si el servidor NestJS se ejecuta con `NODE_ENV === 'development'`, el servicio de cotización no llamará a Google Maps real. En su lugar, retornará distancias simuladas predefinidas para pruebas de interfaz.
    *   **Alertas de Consumo:** Establecer un límite de facturación estricto de máximo **$5 USD** en la consola de Google Cloud para cortar el servicio si se detecta una fuga de peticiones.

### 2. Optimización del Entorno de Desarrollo (Límite 16 GB RAM)
*   **Riesgo:** Ejecutar de forma simultánea el servidor NestJS, Next.js Web Admin, el simulador de Android Studio y el compilador local de React Native saturará completamente la memoria del sistema.
*   **Mitigación:** 
    *   **Eliminar Emuladores:** Desarrollar única y exclusivamente sobre celulares físicos reales utilizando la app **Expo Go**.
    *   **Optimización del Editor:** Utilizar VS Code minimizando las extensiones activas.
    *   **Cierre de Procesos:** No compilar en modo producción en local; solo ejecutar los scripts en modo dev (`npm run start:dev` o `npx expo start`).

### 3. Permisos de Geolocalización de iOS y Android en Background
*   **Riesgo:** Los sistemas operativos modernos suspenden agresivamente los procesos en segundo plano para ahorrar batería, interrumpiendo el tracking GPS del conductor.
*   **Mitigación:**
    *   Configurar detalladamente en el `app.json` de Expo la sección de `ios.infoPlist` y `android.permissions` requiriendo explicitamente los permisos de geolocalización en background.
    *   Implementar una validación interactiva dentro de la interfaz del conductor que no le permita ponerse en modo "Disponible" hasta que verifique que el permiso de ubicación de su dispositivo esté establecido en **"Permitir siempre"**.

---

## 8. Conclusiones y Próximos Pasos

Este análisis profundo demuestra que el proyecto del MVP de Trasteos es **completamente viable y realizable** por un único desarrollador en un plazo de **8 semanas**, siempre y cuando se implemente una **arquitectura basada en características (hooks y Zustand)** en lugar del complejo framework RIBs de Uber. 

El stack NestJS + MongoDB + Expo proporciona la agilidad y el rendimiento necesarios sin comprometer los límites de hardware ni de presupuesto del MVP.

### Próximos Pasos Sugeridos:
1.  **Revisión del Documento:** Evalúa en profundidad cada sección del análisis, el alcance y las fases de desarrollo planteadas.
2.  **Sintonización de Requerimientos:** Si estás de acuerdo con la estrategia de arquitectura y la exclusión de pasarelas de pago reales para el MVP, daremos por aprobado este documento.
3.  **Configuración del Entorno:** Tras tu visto bueno, procederemos a la **Fase 1 (Inicialización local y configuración de base de datos en la nube)** para que puedas estructurar tu espacio de trabajo.
