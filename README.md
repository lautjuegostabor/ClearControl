# ClearControl 0.4.1

Catálogo nativo de 20 controles y 37 SVG del usuario. La apariencia final depende de WidgetKit y de iOS. No incluye las pruebas gráficas de versiones anteriores.

- Instalación: IPA de GitHub Actions, firma mediante SideStore.
- Configuración: abrir ClearControl y seguir los códigos de automatización de Atajos; los códigos antiguos se conservan para los ajustes ya implementados.
- Batería: el modo de bajo consumo se consulta directamente. Las dos automatizaciones del cargador ejecutan “Establecer carga de batería ClearControl” con Conectado Sí/No. El aviso pasivo del evento se retira al leerlo el control. Sin temporizadores permanentes.
- Grabación de pantalla: iconos incluidos, sin acción nativa verificada; utilizar el control original de iOS. No se finge el estado.
- Los otros toggles muestran la última solicitud enviada cuando no existe lectura directa del ajuste. Las acciones nuevas requieren sus automatizaciones.
- Los SVG se conservan con sus colores sólidos; iOS puede recolorearlos. Se solicita representación multicolor original, pero iOS puede imponer su tinte. El tamaño objetivo baja otro 10 %. Los QR devuelven inmediatamente; la automatización debe finalizar la solicitud antes de abrir el lector. El modo silencio conserva sus códigos explícitos.
