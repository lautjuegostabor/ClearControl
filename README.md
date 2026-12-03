# ClearControl 0.3.2
## Configuración
Mantener las notificaciones autorizadas; solo Centro de notificaciones seleccionado y sin tiras, pantalla bloqueada ni sonidos. Desactivar avisar al ejecutar en Atajos.
El título es ClearControl, el mensaje es un código de ajuste y el subtítulo es el UUID de cada pulsación. Se mantienen los filtros wifi/datos originales.
Crear una automatización universal con disparador de notificación de ClearControl, título ClearControl, ejecución inmediata. Usar la entrada de la automatización para obtener Mensaje y Subtítulo.
Ejecutar la acción apropiada según el Mensaje: wifi, datos, bluetooth, avion, linterna, orientacion, hotspot (Alternar); ahorro_on (activar ahorro de batería), ahorro_off (desactivar ahorro de batería). Opcionalmente, añadir al final Finalizar solicitud ClearControl con Código del ajuste = Mensaje e Identificador = Subtítulo. No activar simultáneamente la automatización universal y las individuales para el mismo ajuste. También puede añadirse el callback a las individuales existentes.
No se ofrece un archivo de automatización importable firmado: esta configuración debe hacerse en Atajos. No hay instalación automática.
## Diseño
- Envío inmediato antes de cualquier consulta de avisos entregados. Eliminación de la propia notificación por UUID tras 2,5 s, con una segunda comprobación a los 3 s. Callback opcional sin consulta previa. No es una garantía de entrega/ejecución: si iOS suspende el intent o la automatización es lenta, puede quedar un aviso o perderse la ejecución. No se pueden borrar notificaciones de Atajos. Prueba real pendiente.
- Conserva modo de entrega timeSensitive probado en el dispositivo, y los iconos y kind originales de Wi-Fi y datos.
- Cinco controles adicionales con SF Symbols. Se requiere configurar las acciones correspondientes en Atajos.
- Ahorro de batería lee ProcessInfo al actualizar y envía on/off explícito. No garantiza refresco ante cambios externos.
- Los demás controles son botones sin estado ficticio; no se ha encontrado una lectura pública fiable del estado de radio Wi-Fi/datos en todos los escenarios.
- Sin permisos privados, jailbreak ni nuevas dependencias.
- Prueba requerida: callback de Atajos en dispositivo, ausencia de acumulación, latencia, pulsaciones rápidas, controles adicionales.

## Prueba Wi-Fi dinámica
Los controles originales de 0.2.1 se restauran. Wi-Fi dinámico tiene un kind nuevo y un SetValueIntent dedicado con un único Bool, compilado en app y extensión con ejecución predeterminada de WidgetKit, sin abrir la app. No requiere App Groups. El texto del control ancho y OSLog registran inicio, error o finalización. Se conserva exactamente el puente 0.2.1. La apariencia y ejecución requieren prueba real. La versión interna se valida en CI.

## Laboratorio de color
A: toggle sin tint explícito, AccentColor global naranja. B: toggle con imagen SVG original bicolor, círculo dibujado dentro de la imagen (no modifica directamente el fondo nativo). C: botón con tint verde/violeta según estado. Los tres comparten estado experimental y no ejecutan Atajos ni cambian radios. Wi-Fi dinámico y su intent quedan sin cambios como referencia. El acento global puede afectar otros controles sin tint explícito. Las pruebas no demuestran todavía personalización del círculo nativo.
