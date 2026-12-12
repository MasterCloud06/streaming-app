import SwiftUI
import SwiftData

@main
struct CuentasStreamingApp: App {
    let contenedor: ModelContainer = {
        do {
            return try ModelContainer(for: Cuenta.self, Perfil.self, Cliente.self, Registro.self)
        } catch {
            fatalError("No se pudo abrir la base de datos: \(error)")
        }
    }()

    @State private var sesion = Sesion()

    var body: some Scene {
        WindowGroup {
            RaizView()
                .environment(sesion)
        }
        .modelContainer(contenedor)
    }
}

/// Elige entre los datos del iPhone (modo local, como siempre) y el backend.
struct RaizView: View {
    @AppStorage(Conexion.claveModo) private var modo = ModoApp.local.rawValue

    var body: some View {
        if modo == ModoApp.servidor.rawValue {
            RaizServidorView()
        } else {
            RaizLocalView()
        }
    }
}

struct RaizLocalView: View {
    @Environment(\.modelContext) private var ctx

    var body: some View {
        TabView {
            PendientesView()
                .tabItem { Label("Pendientes", systemImage: "bell.badge") }
            CuentasView()
                .tabItem { Label("Cuentas", systemImage: "rectangle.stack.person.crop") }
            NotasView()
                .tabItem { Label("Notas", systemImage: "note.text") }
            AjustesView()
                .tabItem { Label("Más", systemImage: "ellipsis.circle") }
        }
        .task {
            if Notificaciones.activas { _ = await Notificaciones.pedirPermiso() }
            Bitacora.regenerarEstado(ctx)
            Notificaciones.reprogramar(ctx)
        }
    }
}
