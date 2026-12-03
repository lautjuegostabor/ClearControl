# ClearControl 0.3.0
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

## Estado visual experimental
Wi-Fi, datos y Bluetooth son toggles con símbolos vectoriales independientes y tintes azul, verde y violeta. Estado local de la extensión, inicialmente apagado; las automatizaciones conservan Alternar y los filtros originales. No es una lectura real ni una confirmación de ejecución. El círculo lo renderiza iOS. El puente de notificaciones de 0.2.1 se conserva sin cambios.
