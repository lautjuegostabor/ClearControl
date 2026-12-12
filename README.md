# Grimoire

Aplicación personal de personalización de iOS: controles, widgets, diseño y renovación de perfiles. Una app y dos extensiones WidgetKit.

- `App/`: interfaz y navegación; firma y diagnóstico del host.
- `Shared/`: catálogo de controles, estado y comunicación entre host y extensión.
- `Widget/`: extensión de controles.
- `Modules/HomeWidgets/`: widgets, servicios de clima, actividad y apariencia, paneles del host y pruebas.
- `Signing/`: motor nativo de renovación de perfiles; dependencias fijadas por commit.
- `Tools/`: generación de recursos y comprobaciones de compilación.

La integración 1.0 está en desarrollo. No distribuir ni instalar hasta verificar los recursos originales, los tres perfiles, los metadatos de Atajos y el funcionamiento real en iOS. La versión original permanece en sus ramas independientes.

## Empaquetado privado

El flujo de Xcode produce un ZIP candidato, no un IPA instalable completo. El ensamblador local exige los dos IPA finales aprobados: Grimoire-v0.6.13.ipa y ClearWidget-v0.5.43-build49.ipa. Los artefactos intermedios no contienen todas las tipografías ni las imágenes privadas. No subir estos archivos al repositorio público.

```sh
python3 -m pip install Pillow
python3 Tools/package_grimoire.py --candidate candidato.zip --grimoire-original Grimoire-v0.6.13.ipa --widgets-original ClearWidget-v0.5.43-build49.ipa --output Grimoire.ipa
```

El empaquetador conserva los binarios y metadatos nuevos, transfiere exclusivamente recursos gráficos y comprueba los hashes disponibles. El IPA se firma por separado para el dispositivo. La ejecución real de las dos extensiones y renovación aún exige verificación en iOS.

## Extensión del catálogo

Para un control: actualizar controls.json y su SVG, ControlCatalog.swift, el registro de la extensión y el grupo de presentación. Los validadores rechazan diferencias. Para un widget: registrar su configuración en el bundle de Modules/HomeWidgets/Widget, conservar la configuración independiente y ampliar la auditoría y las pruebas correspondientes.

The final private packager derives the extension notification PNGs from the verified in-app brand image, at 60/120/180 px. The app's original launcher artwork is preserved. iOS controls whether a notification displays the containing app icon rather than the extension's own icon; this is not a guaranteed separate icon for host notifications.
