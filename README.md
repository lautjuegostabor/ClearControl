# ClearControl 0.2.0 (desarrollo, sin compilar)
Rama independiente de la versión funcional 0.1.0. Los pushes aquí no disparan el workflow existente (solo main).
- Mantiene los identificadores, iconos y filtros wifi/datos.
- Limpieza por UUID tras 3 segundos dentro del intent, barrido de avisos propios antiguos y acción opcional de finalización. Si iOS cancela el intent o la entrega se demora, el aviso puede persistir hasta la limpieza siguiente. No equivale a una notificación invisible desde su origen. La acción opcional requiere editar el atajo, y su ejecución desde Atajos debe probarse.
- Cinco controles adicionales (Bluetooth, modo avión, linterna, orientación, hotspot), inicialmente SF Symbols, cada uno necesita una automatización.
- Ahorro de batería usa ProcessInfo como lectura real en cada actualización y envía una orden explícita on/off. No promete refresco instantáneo ante cambios externos.
- Wi-Fi, datos y otros permanecen botones: conexión activa no equivale a radio habilitada. No se almacena estado ficticio.
- Sin permisos privados, jailbreak, nuevas dependencias o cambio de identificador.
- Pendiente: compilación, prueba en dispositivo de limpieza/latencia, acciones adicionales, estado y arte definitivo.
