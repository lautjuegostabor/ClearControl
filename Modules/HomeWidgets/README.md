# Widgets de Grimoire

Módulo de pantalla de inicio. Los proveedores, configuraciones y vistas se ejecutan en GrimoireWidgetsExtension; la app incorpora únicamente sus paneles de configuración y servicios necesarios. Las acciones de clima y actividad verifican que se ejecuten en esa extensión antes de escribir datos.

Para añadir un widget: crear su vista y proveedor en Widget, reutilizar los servicios existentes, registrar el nuevo tipo en GrimoireWidgetsBundle y ampliar la prueba del catálogo. No crear otra extensión por variante. Mantener la apariencia y los recursos originales, y las pruebas que verifican sus contratos.

Estado: integración de código sin compilar. Falta consolidar los recursos gráficos y adaptar la canalización de compilación, comprobar los atajos en el dispositivo, terminar la identidad de los controles y de la firma, y añadir el control de renovación.
