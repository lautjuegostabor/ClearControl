import SwiftUI
import UIKit

@main
struct GrimoireLabApp: App {
    var body: some Scene { WindowGroup { LabHome() } }
}

struct LabHome: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var report:LabSnapshot?
    @State private var imported:[LabEnvelope]=[]
    @State private var busy=false
    @State private var importMessage=""
    private var reportText:String {
        var lines=["Grimoire Lab · 0.1.0","Los valores brutos no constituyen estados verificados."]
        if let report=report { lines += text(report) }
        for e in imported.sorted(by:{$0.id<$1.id}) {
            lines += text(e.snapshot)
            lines += e.events.map{"evento #\($0.count) \($0.date.ISO8601Format()) pid=\($0.pid) \($0.phase)"}
        }
        return lines.joined(separator:"\n")
    }
    private func text(_ s:LabSnapshot)->[String] {
        ["\n\(LabStore.title(s.lane)) #\(s.count) · \(s.date.ISO8601Format()) · pid \(s.pid) · \(s.bundle) · \(s.os) · \(s.elapsed) ms"] +
        s.rows.map { "\($0.name): \($0.result) [\($0.ms) ms]" }
    }
    private func load() {
        report=LabStore.read("app")
        if let data=UserDefaults.standard.data(forKey:"lab.imported"),
           let list=try? JSONDecoder().decode([LabEnvelope].self,from:data) { imported=list }
    }
    private func receive(_ url:URL) {
        guard let e=LabEnvelope.decode(url) else { importMessage="Informe no válido o incompleto."; return }
        if let old=imported.first(where:{$0.id==e.id}), old.snapshot.count>e.snapshot.count {
            importMessage="Informe anterior; conservé el más reciente.";return
        }
        imported.removeAll{$0.id==e.id}
        imported.append(e)
        if let data=try? JSONEncoder().encode(imported) { UserDefaults.standard.set(data,forKey:"lab.imported") }
        importMessage="Importado: \(LabStore.title(e.id)) #\(e.snapshot.count)"
    }
    private func run(prompt:Bool) {
        guard !busy else{return}
        busy=true
        Task {
            report=await LabRunner.snapshot("app",promptBluetooth:prompt,style:colorScheme == .dark ? .dark:.light)
            busy=false
        }
    }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment:.leading,spacing:8) {
                        Image(systemName:"flask.fill").font(.system(size:30)).foregroundStyle(.cyan)
                        Text("Grimoire Lab").font(.largeTitle.bold())
                        Text("Diagnóstico de estados nativos · iOS 26+").foregroundStyle(.secondary)
                        Text("Solo lectura. Sin Atajos, sin notificaciones, sin cambios en Grimoire.").font(.footnote)
                        #if LAB_NATIVE_NOCACHE
                        Label("Modificador sin caché: compilado",systemImage:"checkmark.circle")
                        #else
                        Label("Sin caché: interfaz no disponible en SDK",systemImage:"exclamationmark.circle")
                        #endif
                    }.padding(.vertical,8)
                }
                Section("1 · Lectura desde la aplicación") {
                    Button {run(prompt:false)} label:{
                        HStack {
                            Label("Ejecutar diagnóstico integral",systemImage:"stethoscope")
                            Spacer()
                            if busy {ProgressView()}
                        }
                    }.disabled(busy)
                    Button("Solicitar permiso Bluetooth y leer") {run(prompt:true)}.disabled(busy)
                    if let report=report {
                        Text("\(report.summary) · \(report.elapsed) ms").font(.caption).foregroundStyle(.secondary)
                        ForEach(report.rows) {row in LabResultRow(row:row)}
                    }
                }
                Section("2 · Comparación en Centro de Control") {
                    Text("Añadí Estático, Configurable, Conectividad y Sistema. Si existe, añadí también Sin caché.").font(.subheadline)
                    Text("Cerrá el Centro de Control y cambiá varios ajustes originales desde Ajustes o los botones de Apple. Volvé a abrirlo sin pulsar los controles Lab. Compará los contadores y horas. Repetí con la app suspendida.").font(.subheadline)
                    Text("Al terminar, añadí el widget grande Informe Lab a Inicio. Pulsá Actualizar informe una vez y tocá cada fila para importarla aquí. No actualices el informe durante la prueba pasiva.").font(.subheadline)
                }
                Section("3 · Informes de la extensión") {
                    if !importMessage.isEmpty {Text(importMessage).font(.caption).foregroundStyle(.secondary)}
                    if imported.isEmpty {Text("Todavía no hay informes importados.").foregroundStyle(.secondary)}
                    ForEach(imported.sorted(by:{$0.id<$1.id})) {envelope in
                        DisclosureGroup {
                            Text("PID \(envelope.snapshot.pid) · \(envelope.snapshot.elapsed) ms").font(.caption)
                            ForEach(envelope.snapshot.rows) {row in LabResultRow(row:row)}
                            ForEach(Array(envelope.events.enumerated()),id:\.offset) {pair in
                                Text("#\(pair.element.count) \(pair.element.phase) · \(pair.element.date.formatted(.dateTime.hour().minute().second())) · PID \(pair.element.pid)").font(.caption.monospacedDigit())
                            }
                        } label: {
                            VStack(alignment:.leading) {
                                Text(LabStore.title(envelope.id))
                                Text(envelope.snapshot.compact+" · "+envelope.snapshot.summary).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    ShareLink(item:reportText) {Label("Compartir informe completo",systemImage:"square.and.arrow.up")}
                    Button {UIPasteboard.general.string=reportText} label:{Label("Copiar informe completo",systemImage:"doc.on.doc")}
                }
                Section("Interpretación") {
                    Text("ok: respuesta escalar; raw: valor sin interpretación; unknown: no concluyente; unavailable: interfaz ausente o ABI incompatible; blocked: vía no ejecutada por permisos/ABI; error y timeout: fallo real. Comparar con Ajustes antes de afirmar que una lectura funciona.").font(.footnote)
                }
            }.navigationTitle("Laboratorio").navigationBarTitleDisplayMode(.inline)
        }.onAppear(perform:load).onOpenURL(perform:receive)
    }
}
struct LabResultRow:View {
    let row:LabRow
    var body:some View {
        VStack(alignment:.leading,spacing:4) {
            HStack {
                Text(row.name).font(.subheadline.weight(.medium))
                Spacer()
                Text("\(row.ms) ms").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            Text(row.result).font(.caption.monospaced()).foregroundStyle(row.status == "ok" || row.status == "raw" ? Color.primary:Color.secondary).textSelection(.enabled)
        }.padding(.vertical,2)
    }
}
