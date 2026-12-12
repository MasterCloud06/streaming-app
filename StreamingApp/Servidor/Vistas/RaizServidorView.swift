import SwiftUI

/// Pestañas cuando la app trabaja con el backend.
struct RaizServidorView: View {
    @Environment(Sesion.self) private var sesion

    var body: some View {
        Group {
            if sesion.conectado {
                TabView {
                    InicioServidorView()
                        .tabItem { Label("Inicio", systemImage: "chart.bar") }
                    VencimientosServidorView()
                        .tabItem { Label("Vencimientos", systemImage: "bell.badge") }
                    CuentasServidorView()
                        .tabItem { Label("Cuentas", systemImage: "rectangle.stack.person.crop") }
                    ClientesServidorView()
                        .tabItem { Label("Clientes", systemImage: "person.2") }
                    MasServidorView()
                        .tabItem { Label("Más", systemImage: "ellipsis.circle") }
                }
                .task { await sesion.comprobar() }
            } else {
                NavigationStack { ConexionView() }
            }
        }
    }
}

/// Dirección del servidor y entrada con el mismo usuario del panel web.
struct ConexionView: View {
    @Environment(Sesion.self) private var sesion
    @AppStorage(Conexion.claveModo) private var modo = ModoApp.local.rawValue
    @AppStorage(Conexion.claveServidor) private var direccionGuardada = ""
    @AppStorage(Conexion.claveUsuario) private var usuarioGuardado = ""

    @State private var direccion = ""
    @State private var usuario = ""
    @State private var contrasena = ""
    @State private var trabajando = false
    @State private var mensaje: String?
    @State private var probado = false

    var body: some View {
        Form {
            Section {
                TextField("192.168.1.10:3000", text: $direccion)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button {
                    Task { await probar() }
                } label: {
                    if trabajando && contrasena.isEmpty { ProgressView() } else { Text("Probar conexión") }
                }
                .disabled(trabajando || direccion.trimmingCharacters(in: .whitespaces).isEmpty)
            } header: {
                Text("Dirección del backend")
            } footer: {
                Text("Mientras lo tengas en tu laptop, usa la IP de la laptop en tu red wifi y el puerto del backend (por ejemplo 192.168.1.10:3000). Cuando lo subas a la nube, cambia esta dirección por la nueva (https://…).")
            }

            Section("Usuario del panel") {
                TextField("Usuario", text: $usuario)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textContentType(.username)
                SecureField("Contraseña", text: $contrasena)
                    .textContentType(.password)
                Button {
                    Task { await entrar() }
                } label: {
                    if trabajando && !contrasena.isEmpty { ProgressView() } else { Text("Entrar").bold() }
                }
                .disabled(trabajando || usuario.isEmpty || contrasena.isEmpty || direccion.isEmpty)
            }

            if let mensaje {
                Section {
                    Label(mensaje, systemImage: probado ? "checkmark.circle" : "exclamationmark.triangle")
                        .foregroundStyle(probado ? .green : .red)
                }
            }

            Section {
                Button("Seguir con los datos guardados en el iPhone") {
                    modo = ModoApp.local.rawValue
                }
            } footer: {
                Text("Tus datos del iPhone no se borran; puedes volver a ellos cuando quieras desde Más.")
            }
        }
        .navigationTitle("Conectar")
        .onAppear {
            if direccion.isEmpty { direccion = direccionGuardada }
            if usuario.isEmpty { usuario = usuarioGuardado }
        }
    }

    private func probar() async {
        trabajando = true
        defer { trabajando = false }
        do {
            let url = try await sesion.probar(direccion)
            probado = true
            mensaje = "El servidor responde en \(url.absoluteString)."
        } catch {
            probado = false
            mensaje = error.localizedDescription
        }
    }

    private func entrar() async {
        trabajando = true
        defer { trabajando = false }
        do {
            try await sesion.entrar(direccion: direccion, usuario: usuario, contrasena: contrasena)
            contrasena = ""
            mensaje = nil
        } catch {
            probado = false
            mensaje = error.localizedDescription
        }
    }
}
