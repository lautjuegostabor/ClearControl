import SwiftUI
import WidgetKit
import AppIntents

struct LabProvider:ControlValueProvider {
    let lane:String
    var previewValue:LabSnapshot { .preview(lane) }
    func currentValue() async throws -> LabSnapshot {
        await LabRunner.snapshot(lane)
    }
}

struct LabConfig:ControlConfigurationIntent {
    static let title:LocalizedStringResource="Prueba configurable"
    @Parameter(title:"Etiqueta",default:"Comparación") var label:String
}
struct LabConfiguredProvider:AppIntentControlValueProvider {
    func previewValue(configuration:LabConfig)->LabSnapshot { .preview("configured") }
    func currentValue(configuration:LabConfig) async throws -> LabSnapshot {
        await LabRunner.snapshot("configured",extra:configuration.label)
    }
}

private func probeIcon(_ lane:String)->String {
    switch lane {
    case "connect":return "antenna.radiowaves.left.and.right"
    case "system":return "gearshape"
    case "nocache":return "bolt.horizontal.circle"
    case "configured":return "slider.horizontal.3"
    default:return "clock.arrow.circlepath"
    }
}

struct LabStaticControl:ControlWidget {
    var body:some ControlWidgetConfiguration {
        StaticControlConfiguration(kind:"com.clearcontrol.lab.static",provider:LabProvider(lane:"static")) { s in
            ControlWidgetButton(action:LabDiagnosticIntent("static")) {
                Label {Text(s.compact)} icon:{Image(systemName:probeIcon("static"))}
            }
        }.displayName("Lab · Estático").description("Contador y hora de currentValue sin caché adicional de nuestra app.")
    }
}
struct LabConfigControl:ControlWidget {
    var body:some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind:"com.clearcontrol.lab.configured",provider:LabConfiguredProvider()) { s in
            ControlWidgetButton(action:LabDiagnosticIntent("configured")) {
                Label {Text(s.compact)} icon:{Image(systemName:probeIcon("configured"))}
            }
        }.displayName("Lab · Configurable").description("Compara el proveedor configurable contra el estático.")
    }
}
#if LAB_NATIVE_NOCACHE
struct LabNoCacheControl:ControlWidget {
    var body:some ControlWidgetConfiguration {
        StaticControlConfiguration(kind:"com.clearcontrol.lab.nocache",provider:LabProvider(lane:"nocache")) { s in
            ControlWidgetButton(action:LabDiagnosticIntent("nocache")) {
                Label {Text(s.compact)} icon:{Image(systemName:probeIcon("nocache"))}
            }
        }.disablesControlStateCaching().displayName("Lab · Sin caché").description("Solo compilado si el SDK expone una interfaz Swift utilizable.")
    }
}
#endif
private extension ControlWidgetConfiguration {
    @MainActor func labLive() -> some ControlWidgetConfiguration {
        #if LAB_NATIVE_NOCACHE
        self.disablesControlStateCaching()
        #else
        self
        #endif
    }
}
struct LabConnectControl:ControlWidget {
    var body:some ControlWidgetConfiguration {
        StaticControlConfiguration(kind:"com.clearcontrol.lab.connect",provider:LabProvider(lane:"connect")) { s in
            ControlWidgetButton(action:LabDiagnosticIntent("connect")) {
                Label {Text(s.compact+" · "+s.summary)} icon:{Image(systemName:probeIcon("connect"))}
            }
        }.labLive().displayName("Lab · Conectividad").description("Consulta real de lectores de conectividad y permisos, sin cambiar ajustes.")
    }
}
struct LabSystemControl:ControlWidget {
    var body:some ControlWidgetConfiguration {
        StaticControlConfiguration(kind:"com.clearcontrol.lab.system",provider:LabProvider(lane:"system")) { s in
            ControlWidgetButton(action:LabDiagnosticIntent("system")) {
                Label {Text(s.compact+" · "+s.summary)} icon:{Image(systemName:probeIcon("system"))}
            }
        }.labLive().displayName("Lab · Sistema").description("Consulta batería, pantalla, foco, silencio y demás lectores.")
    }
}

struct LabReportEntry:TimelineEntry {
    let date:Date
    let envelopes:[LabEnvelope]
}
struct LabReportProvider:TimelineProvider {
    func placeholder(in context:Context)->LabReportEntry {.init(date:Date(),envelopes:[])}
    func getSnapshot(in context:Context,completion:@escaping (LabReportEntry)->Void) {
        Task { @MainActor in completion(.init(date:Date(),envelopes:LabStore.envelopes())) }
    }
    func getTimeline(in context:Context,completion:@escaping (Timeline<LabReportEntry>)->Void) {
        Task { @MainActor in
            let entry=LabReportEntry(date:Date(),envelopes:LabStore.envelopes())
            completion(Timeline(entries:[entry],policy:.never))
        }
    }
}

struct LabReportView:View {
    let entry:LabReportEntry
    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            HStack {
                Label("Informe Lab",systemImage:"flask.fill").font(.headline)
                Spacer()
                Button(intent:LabReportRefreshIntent()) {Image(systemName:"arrow.clockwise").padding(6)}.buttonStyle(.plain)
            }
            Text("Tocá una fila para importar a Grimoire Lab.").font(.caption2).foregroundStyle(.secondary)
            if entry.envelopes.isEmpty {
                Text("Sin registros. Agregá los controles y abrí el Centro de Control.").font(.caption)
            }
            ForEach(entry.envelopes) {e in
                if let url=e.exportURL {
                    Link(destination:url) {
                        HStack {
                            VStack(alignment:.leading,spacing:2) {
                                Text(LabStore.title(e.id)).font(.caption.weight(.semibold))
                                Text(e.snapshot.compact+" · "+e.snapshot.summary).font(.caption2.monospacedDigit())
                            }
                            Spacer()
                            Image(systemName:"chevron.right").font(.caption2)
                        }
                    }.foregroundStyle(.primary)
                } else {
                    Text(LabStore.title(e.id)+" · informe demasiado grande").font(.caption)
                }
            }
            Spacer(minLength:0)
            Text("Generado "+entry.date.formatted(.dateTime.hour().minute().second())).font(.caption2).foregroundStyle(.secondary)
        }.containerBackground(.background,for:.widget)
    }
}
struct LabReportWidget:Widget {
    var body:some WidgetConfiguration {
        StaticConfiguration(kind:"com.clearcontrol.lab.report",provider:LabReportProvider()) {entry in
            LabReportView(entry:entry)
        }.configurationDisplayName("Informe Lab").description("Exporta lecturas locales de la extensión, sin usar un App Group.").supportedFamilies([.systemLarge])
    }
}

@main struct LabBundle:WidgetBundle {
    var body:some Widget {
        LabReportWidget()
        LabStaticControl()
        LabConfigControl()
        LabConnectControl()
        LabSystemControl()
        #if LAB_NATIVE_NOCACHE
        LabNoCacheControl()
        #endif
    }
}
