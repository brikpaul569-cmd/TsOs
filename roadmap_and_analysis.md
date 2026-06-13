# Análisis de Pruebas, Integración de Mapas y Roadmap de Flujo (Estilo DiDi)

¡Felicidades por los avances! Es un gran hito que ya tengas el flujo de autenticación completamente funcional y el registro detallado tanto para clientes como para conductores (con especificaciones de vehículo, modelo y peso). 

A continuación, encontrarás un análisis detallado de las capturas de pantalla de tus pruebas, la explicación de los elementos marcados como "próximamente", los requerimientos exactos para la integración de la API de Google Maps y una propuesta de ruta paso a paso para adoptar una interfaz premium similar a DiDi sin romper lo que ya tienes construido.

---

## 1. Análisis de las Capturas de Pantalla Actuales

### Pantallas de Flujo de Servicio (Layout Inspector)
* **Estado de Servicio Organizado:** En la vista de seguimiento, el *BottomSheet* con el Stepper vertical (`Servicio creado`, `Buscando conductor`, `Conductor asignado`, etc.) está excelentemente estructurado. Es el estándar ideal para mantener informado al usuario.
* **Mapa de Fondo:** Actualmente se observa un contenedor beige o gris plano que representa el visor de mapas (`FlutterSurfaceView`). Esto confirma que la interfaz está lista para recibir la capa de renderizado interactivo de mapas.

### Pantalla de Perfil del Conductor y el aviso *"Próximamente"*
* **¿Qué significa el aviso *"Cambio de disponibilidad — próximamente"*?**
  En la parte inferior de la pantalla del conductor (Hola, José!), se observa un *Snackbar* o banner flotante permanente con un ícono de construcción que dice *"Cambio de disponibilidad — próximamente"*.
  * **Significado Técnico:** Esto indica que el interruptor (Switch) de **"No disponible / Actívate para recibir servicios"** actualmente es solo un elemento visual en la interfaz de usuario (UI) o su lógica en el `Cubit`/`Bloc` aún no está conectada con el estado del backend en tiempo real. 
  * **Impacto en el flujo:** Hasta que esta funcionalidad no se complete, el backend asumirá de forma estática que el conductor está activo o inactivo, impidiendo que el conductor decida apagar su sesión para dejar de recibir ofertas vía WebSockets.
* **Alerta de Overflow:** En el Layout Inspector de esta pantalla se aprecia una franja amarilla y negra de error con el texto **`RIGHT OVERFLOWED BY 15 PIXELS`** al lado de la tarjeta del vehículo (CAMIONETA). Esto ocurre porque el texto o el layout de esa fila excede el ancho físico de la pantalla en el emulador. *(Solución rápida: Envolver la fila o el texto en un widget `Expanded` o usar un `Wrap`).*

---

## 2. Requerimientos e Integración de Google Maps API

Para pasar del mapa plano que tienes actualmente a la experiencia interactiva de las imágenes de referencia (donde el cliente escribe una dirección, se autocompleta y se dibuja la ruta), **sí es mandatorio empezar a consumir los servicios de Google Maps**.

Para operar el flujo completo estilo DiDi, requieres activar **cuatro (4) APIs específicas** dentro de una misma cuenta de Google Cloud Console:

### 📑 APIs Necesarias y su Función
1. **Maps SDK for Android / iOS:** Permite renderizar el mapa nativo en los dispositivos, mover la cámara, cambiar el estilo visual y colocar marcadores (pines de origen/destino y autos moviéndose).
2. **Places API:** Es la encargada de la barra de búsqueda. Proporciona el *Autocompletar* (mientras el usuario escribe "Calle 70...", la API le sugiere direcciones reales) y el *Geocoding* (convertir un texto de dirección a coordenadas `latitud, longitud`).
3. **Directions API:** Es un servicio del lado del backend (NestJS) o del frontend que recibe el punto A y el punto B, y retorna una lista de coordenadas codificadas (Polylines) para **dibujar la línea azul de la ruta en el mapa**, calculando la distancia exacta en kilómetros y el tiempo estimado de llegada.

### 🛠️ ¿Cómo continuar con la integración sin romper nada?
Para no afectar el backend ni las cotizaciones actuales limpiadas en el Sprint 9, sigue esta estrategia de desacoplamiento:

1. **Simulación de Coordenadas (Mocking):** Si no deseas generar gastos de API durante el desarrollo inicial, puedes hardcodear un arreglo de coordenadas de prueba (por ejemplo, puntos reales de Bogotá/Soacha) en tu `socket_service.dart` para simular que el conductor se está moviendo, antes de conectar el GPS del teléfono real.
2. **Instalación del SDK en Flutter:** Utiliza el paquete oficial `google_maps_flutter`. Configura las credenciales (`API_KEY`) de forma segura en el `AndroidManifest.xml` de Android y el `AppDelegate.swift` de iOS.
3. **Migración del Formulario actual al Mapa:** Tu componente `request_service_screen.dart` (el Stepper de direcciones) debe alimentar sus campos de texto con las direcciones seleccionadas desde la nueva pantalla de mapa.

---

## 3. Hoja de Ruta para el Flujo Estilo DiDi (Paso a Paso)

Para lograr la estética limpia, con tarjetas redondeadas y mapas de pantalla completa que enviaste en las referencias de DiDi, te sugiero estructurar los siguientes pasos en tus próximos Sprints:

### Paso 1: Rediseño del Home Principal (Vista Cliente)
* **Pantalla Completa de Mapa:** El mapa debe ser el fondo infinito de la pantalla principal (Home). No una vista secundaria.
* **Tarjeta de Entrada Flotante:** Coloca un contenedor flotante en la parte inferior con esquinas redondeadas (`BorderRadius.circular(24)`) y una elevación sutil que invite al usuario a interactuar mediante la pregunta: **"¿A dónde vamos?"**, exactamente igual a tu imagen de referencia.
* **Categorías Rápidas:** En la parte superior de la tarjeta flotante, mantén los accesos directos con íconos 3D limpios para los tipos de servicio (ej. Trasteo Express, Camioneta Mediana, Mudanza Grande).

### Paso 2: Pantalla de Selección de Direcciones (Búsqueda)
* Al presionar "¿A dónde vamos?", abre una vista limpia a pantalla completa.
* Dos campos de texto bien diferenciados:
  * 🟠 Ícono circular naranja: Punto de origen (por defecto el GPS actual del usuario).
  * 🏁 Ícono de bandera negra: Punto de destino.
* **Historial y Favoritos:** Abajo de los campos, renderiza una lista de ubicaciones recientes guardadas en la base de datos local o de NestJS, permitiendo también la opción de "Señalar ubicación en el mapa" mediante un pin arrastrable.

### Paso 3: Confirmación de Ruta y Cotización
* Una vez seleccionados ambos puntos, la app regresa al mapa principal.
* La cámara del mapa se ajusta automáticamente (usando un `LatLngBounds`) para encuadrar tanto el origen como el destino.
* Se traza la ruta con la línea azul (`Polyline`).
* En la parte inferior se despliega la cotización final desglosada en COP calculada por tu backend de NestJS, junto con el botón naranja prominente de **"Confirmar"** o **"Solicitar Trasteo"**.

### Paso 4: Vinculación con los WebSockets del Conductor
* Al presionar "Confirmar", la app del cliente pasa al estado `Buscando conductor` (el BottomSheet con el contador que ya tienes diseñado).
* Tu backend en NestJS toma las coordenadas de origen, busca los conductores que estén en estado **"Disponible"** dentro del radio de cercanía, y les emite el evento a su sala de WebSocket.
* El conductor ve el modal premium de 15 segundos con el mapa mini y la ruta, si acepta, el cliente transiciona automáticamente al estado `Conductor asignado` y comienza el seguimiento en tiempo real.

---

## 💡 Recomendación de Arquitectura de Código

Para **no dañar nada de lo que ya funciona**, mantén una separación estricta de responsabilidades:
* **Capas de Estado (`Cubits`/`Blocs`):** No mezcles la lógica de geolocalización con la lógica de autenticación. Crea un `MapCubit` exclusivo para escuchar la posición del GPS, actualizar la cámara del mapa y pintar las rutas.
* **Controladores de Mapas:** Asegúrate de liberar la memoria del `GoogleMapController` en el método `dispose()` de tus pantallas para evitar fugas de memoria (*memory leaks*) que ralenticen la aplicación durante las pruebas de trasteos prolongados.
