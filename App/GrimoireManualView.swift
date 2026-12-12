import SwiftUI

struct GrimoireManualView: View {
    static let sections: [(String,String)] = [
        ("1. Instalación", "Firmá el IPA para tu dispositivo y comprobá que estén presentes las dos extensiones. Esta instalación tiene nuevos identificadores: no reemplaza las anteriores. Conservá las versiones previas hasta verificar Grimoire."),
        ("2. Permisos", "En Ayuda → Permisos, usá Configurar permisos. iOS pide cada autorización; luego gestioná los permisos desde Ajustes de Grimoire. Activá Centro de notificaciones. La red local se solicita durante la configuración de firma."),
        ("3. Controles y Atajos", "Creá los atajos nuevos eligiendo las acciones exclusivamente desde Grimoire en Atajos. Desactivá las automatizaciones anteriores antes de probar las nuevas. En Controles y atajos encontrarás los códigos de cada acción. Conservá la lógica existente; los sufijos _on y _off son explícitos. Finalizá cada solicitud usando su identificador. Usá los filtros de notificaciones de Grimoire. Si iOS pregunta por una app anterior, cancelá y comprobá las acciones del atajo."),
        ("4. Firma", "Configurá tu sesión y emparejamiento en Firma con la VPN de desarrollo conectada. Verificá la renovación de los tres perfiles. Para renovar desde el Centro de control, añadí el control Renovar firma; en la rama renovar_firma de tu automatización, finalizá primero la solicitud con su identificador (recepción, no éxito), conectá LocalDevVPN por nombre y ejecutá Renovar perfiles de Grimoire. Al terminar, Grimoire deja el resultado y, si se verificó la renovación, el nuevo vencimiento en el Centro de notificaciones. No desconectes una VPN cuyo estado anterior no puedas comprobar."),
        ("5. Widgets", "Explorá la colección Small y Medium en Widgets. Añadí el diseño deseado desde la galería de iOS y elegí sus opciones en Editar widget. Clásico tiene cuatro diseños; Álbum permite seleccionar las fotos, el orden, la rotación, la opacidad y los atajos. Hello permite elegir el saludo en inglés o japonés y muestra el próximo evento. Para clima y actividad, configurá las acciones de Grimoire en Atajos y una única fuente de actividad; Open-Meteo es el respaldo de clima. Los permisos se gestionan en Ayuda y los estados en Diagnóstico integral."),
        ("6. Verificación", "En Ayuda, ejecutá Diagnóstico integral para consultar permisos, configuración, perfiles y evidencia de estados. Las observaciones desconocidas no se presentan como estados confirmados. Para actualizar controles utilizá la acción específica de Controles y atajos.")
    ]
    static var guide: String { sections.map { $0.0 + "\n" + $0.1 }.joined(separator: "\n\n") }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                ForEach(Self.sections, id: \.0) { section in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(section.0).font(.headline)
                        Text(section.1).font(.body).textSelection(.enabled)
                    }
                }
                Link("Abrir Atajos", destination: URL(string: "shortcuts://")!)
                ShareLink(item: Self.guide) { Label("Compartir manual", systemImage: "square.and.arrow.up") }
            }.padding(20)
        }.navigationTitle("Manual de configuración").navigationBarTitleDisplayMode(.inline)
    }
}

