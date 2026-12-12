import SwiftUI
import WebKit

/// El panel web completo (StreamAdmin) dentro de la app, para todo lo que
/// no tiene pantalla propia: finanzas, reportes, tarifas, auditoría, etc.
struct PanelWebView: View {
    @Environment(Sesion.self) private var sesion
    @AppStorage(Conexion.clavePanel) private var direccionPanel = ""
    @State private var recargar = 0
    @State private var error: String?

    private var url: URL? { try? Conexion.normalizar(direccionPanel) }

    var body: some View {
        Group {
            if let url {
                NavegadorPanel(url: url, token: sesion.token, recargar: recargar, error: $error)
                    .ignoresSafeArea(edges: .bottom)
                    .overlay(alignment: .bottom) {
                        if let error {
                            Text(error)
                                .font(.footnote)
                                .padding(10)
                                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10))
                                .padding()
                        }
                    }
            } else {
                ContentUnavailableView {
                    Label("Falta la dirección del panel", systemImage: "globe")
                } description: {
                    Text("Escríbela en Más › Conexión. Es la dirección donde abres el panel en el navegador, por ejemplo 192.168.1.10:5173.")
                }
            }
        }
        .navigationTitle("Panel web")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { recargar += 1 } label: { Image(systemName: "arrow.clockwise") }
            }
        }
    }
}

struct NavegadorPanel: UIViewRepresentable {
    let url: URL
    let token: String?
    let recargar: Int
    @Binding var error: String?

    func makeCoordinator() -> Coordinador { Coordinador(self) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        // Comparte la sesión de la app con el panel (mismo token), solo en
        // la dirección del panel.
        if let token, let origen = origen(url),
           let tokenJS = try? String(data: JSONSerialization.data(withJSONObject: [token]), encoding: .utf8),
           let origenJS = try? String(data: JSONSerialization.data(withJSONObject: [origen]), encoding: .utf8) {
            let js = """
            (function(){ try {
              var t = \(tokenJS)[0], o = \(origenJS)[0];
              if (location.origin === o && !sessionStorage.getItem('streamadmin.token')) {
                sessionStorage.setItem('streamadmin.token', t);
              }
            } catch (e) {} })();
            """
            config.userContentController.addUserScript(
                WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        let vista = WKWebView(frame: .zero, configuration: config)
        vista.navigationDelegate = context.coordinator
        vista.allowsBackForwardNavigationGestures = true
        vista.load(URLRequest(url: url))
        context.coordinator.ultimaRecarga = recargar
        return vista
    }

    func updateUIView(_ vista: WKWebView, context: Context) {
        context.coordinator.padre = self
        if context.coordinator.ultimaRecarga != recargar {
            context.coordinator.ultimaRecarga = recargar
            if vista.url == nil { vista.load(URLRequest(url: url)) } else { vista.reload() }
        }
    }

    private func origen(_ u: URL) -> String? {
        guard let esquema = u.scheme, let host = u.host else { return nil }
        if let puerto = u.port { return "\(esquema)://\(host):\(puerto)" }
        return "\(esquema)://\(host)"
    }

    @MainActor
    final class Coordinador: NSObject, WKNavigationDelegate {
        var padre: NavegadorPanel
        var ultimaRecarga = 0

        init(_ padre: NavegadorPanel) { self.padre = padre }

        func webView(_ webView: WKWebView, decidePolicyFor accion: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let destino = accion.request.url else { return .cancel }
            // Dentro del panel se navega normal; los enlaces externos
            // (por ejemplo WhatsApp) se abren fuera de la app.
            if destino.host == padre.url.host || destino.scheme == "about" || destino.scheme == "blob" {
                return .allow
            }
            if accion.navigationType == .linkActivated || accion.targetFrame == nil {
                _ = await UIApplication.shared.open(destino)
            }
            return .cancel
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            padre.error = nil
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            padre.error = "No se pudo abrir el panel: \(error.localizedDescription)"
        }
    }
}
