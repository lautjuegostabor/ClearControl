# ClearControl 0.2.0
## Configuración
Mantener las notificaciones autorizadas; solo Centro de notificaciones seleccionado y sin tiras, pantalla bloqueada ni sonidos. Desactivar avisar al ejecutar en Atajos.
El título es ClearControl, el mensaje es un código de ajuste y el subtítulo es el UUID de cada pulsación. Se mantienen los filtros wifi/datos originales.
Crear una automatización universal con disparador de notificación de ClearControl, título ClearControl, ejecución inmediata. Usar la entrada de la automatización para obtener Mensaje y Subtítulo.
Ejecutar la acción apropiada según el Mensaje: wifi, datos, bluetooth, avion, linterna, orientacion, hotspot (Alternar); ahorro_on (activar ahorro de batería), ahorro_off (desactivar ahorro de batería). Añadir al final Finalizar solicitud ClearControl con Código del ajuste = Mensaje e Identificador = Subtítulo. No activar simultáneamente la automatización universal y las individuales para el mismo ajuste. También puede añadirse el callback a las individuales existentes.
No se ofrece un archivo de automatización importable firmado: esta configuración debe hacerse en Atajos. No hay instalación automática.
## Diseño
- Eliminación por UUID exacto tras la acción de Atajos, sin espera fija ni borrado por orden de llegada. Si la automatización no llama al callback o iOS lo impide, el aviso puede permanecer. Se recuperan avisos antiguos en la siguiente solicitud; también hay limpieza manual.
- Conserva modo de entrega timeSensitive probado en el dispositivo, y los iconos y kind originales de Wi-Fi y datos.
- Cinco controles adicionales con SF Symbols. Se requiere configurar las acciones correspondientes en Atajos.
- Ahorro de batería lee ProcessInfo al actualizar y envía on/off explícito. No garantiza refresco ante cambios externos.
- Los demás controles son botones sin estado ficticio; no se ha encontrado una lectura pública fiable del estado de radio Wi-Fi/datos en todos los escenarios.
- Sin permisos privados, jailbreak ni nuevas dependencias.
- Prueba requerida: callback de Atajos en dispositivo, ausencia de acumulación, latencia, pulsaciones rápidas, controles adicionales.
