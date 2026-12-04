import SwiftUI
import PDFKit
import UIKit

struct GrimoireManualView: View {
    var body: some View {
        Group {
            if let url = Bundle.main.url(forResource: "Grimoire_Manual_de_configuracion", withExtension: "pdf"),
               let document = PDFDocument(url: url) {
                ManualPDFView(document: document)
            } else {
                ContentUnavailableView("Manual no disponible", systemImage: "doc.text",
                    description: Text("Falta el archivo PDF de esta instalación."))
            }
        }.navigationTitle("Manual de configuración").navigationBarTitleDisplayMode(.inline)
    }
}
private struct ManualPDFView: UIViewRepresentable {
    let document: PDFDocument
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.document = document
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.autoScales = true
        view.delegate = context.coordinator
        return view
    }
    func updateUIView(_ view: PDFView, context: Context) {}
    final class Coordinator: NSObject, PDFViewDelegate {
        func pdfViewWillClick(onLink sender: PDFView, with url: URL) {
            guard let scheme = url.scheme?.lowercased(), ["https", "shortcuts"].contains(scheme) else { return }
            UIApplication.shared.open(url)
        }
    }
}
