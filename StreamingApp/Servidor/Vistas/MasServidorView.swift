import SwiftUI

/// Pestaña "Más" en modo conectado.
struct MasServidorView: View {
    @Environment(Sesion.self) private var sesion
    @AppStorage(Conexion.claveModo) private var modo = ModoApp.servidor.rawValue

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        PagosServidorView()
                    } label: {
                        Label("Pagos y cobros", systemImage: "list.bullet.rectangle")
                    }
                    NavigationLink {
                        PanelWebView()
                    } label: {
                        Label("Panel web completo", systemImage: "globe")
                    }
                } footer: {
                    Text("En el panel web están también finanzas, reportes, tarifas, cobranza, auditoría y la carga de datos.")
                }

                Section("Conexión") {
                    LabeledContent("Usuario", value: sesion.nombre.isEmpty ? sesion.usuario : sesion.nombre)
                    LabeledContent("Servidor", value: sesion.direccionTexto)
                    NavigationLink {
                        AjustesConexionView()
                    } label: {
                        Label("Cambiar direcciones", systemImage: "network")
                    }
                    Button(role: .destructive) {
                        Task { await sesion.salir() }
                    } label: {
                        Label("Cerrar sesión", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                }

                Section {
                    Button {
                        modo = ModoApp.local.rawValue
                    } label: {
                        Label("Usar los datos guardados en el iPhone", systemImage: "iphone")
                    }
                } footer: {
                    Text("Vuelve a la versión anterior de la app, que funciona sin internet con sus propios datos. La sesión con el servidor queda guardada.")
                }
            }
            .navigationTitle("Más")
        }
    }
}

/// Direcciones del backend y del panel web.
struct AjustesConexionView: View {
    @Environment(Sesion.self) private var sesion
    @AppStorage(Conexion.clavePanel) private var direccionPanel = ""
    @State private var panel = ""
    @State private var aviso: String?

    var body: some View {
        Form {
            Section {
                LabeledContent("Ahora", value: sesion.direccionTexto)
                Button("Cambiar dirección del backend") {
                    // Al cerrar la sesión aparece la pantalla para conectar,
                    // con la dirección actual ya escrita para editarla.
                    Task { await sesion.salir() }
                }
            } header: {
                Text("Backend")
            } footer: {
                Text("Cuando subas el sistema a la nube, cambia aquí la dirección por la nueva (https://…) y vuelve a entrar con tu usuario.")
            }

            Section {
                TextField("192.168.1.10:5173", text: $panel)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Guardar") {
                    if panel.trimmingCharacters(in: .whitespaces).isEmpty {
                        direccionPanel = ""
                        aviso = "Sin panel web."
                        return
                    }
                    do {
                        direccionPanel = try Conexion.normalizar(panel).absoluteString
                        aviso = "Guardado."
                    } catch {
                        aviso = error.localizedDescription
                    }
                }
                if let aviso { Text(aviso).font(.footnote).foregroundStyle(.secondary) }
            } header: {
                Text("Panel web")
            } footer: {
                Text("Es la dirección donde abres el panel en el navegador. Para verlo desde el celular mientras está en tu laptop, el panel debe abrirse en la red y apuntar a la IP de la laptop: en la carpeta streaming-frontend usa VITE_API_URL=http://IP-DE-TU-LAPTOP:3000 npm run dev -- --host")
            }
        }
        .navigationTitle("Conexión")
        .onAppear { panel = direccionPanel }
    }
}
