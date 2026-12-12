import SwiftUI

/// Lista de vencimientos con los mismos filtros que el panel.
struct VencimientosServidorView: View {
    @Environment(Sesion.self) private var sesion
    @Environment(\.openURL) private var abrir

    enum Vista: String, CaseIterable, Identifiable {
        case clientes = "Clientes"
        case cuentas = "Cuentas"
        var id: String { rawValue }
    }

    struct Filtro: Identifiable {
        let id: String
        let nombre: String
    }

    static let filtros: [Filtro] = [
        Filtro(id: "hoy", nombre: "Hoy"), Filtro(id: "manana", nombre: "Mañana"),
        Filtro(id: "3dias", nombre: "3 días"), Filtro(id: "7dias", nombre: "7 días"),
        Filtro(id: "vencidos", nombre: "Vencidos"), Filtro(id: "vigentes", nombre: "Al día"),
        Filtro(id: "suspendidos", nombre: "Suspendidos"), Filtro(id: "pendientes", nombre: "Sin fecha"),
        Filtro(id: "exentos", nombre: "Exentos"),
    ]

    @State private var vista = Vista.clientes
    @State private var filtro = "7dias"
    @State private var filas: [VencimientoS] = []
    @State private var cuentas: [CuentaS] = []
    @State private var cargando = false
    @State private var error: String?
    @State private var aRenovar: ServicioRef?
    @State private var aPagar: CuentaS?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Ver", selection: $vista) {
                        ForEach(Vista.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    if vista == .clientes {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(Self.filtros) { f in
                                    Button(f.nombre) { filtro = f.id }
                                        .buttonStyle(.bordered)
                                        .tint(filtro == f.id ? Color.accentColor : Color.secondary)
                                }
                            }
                        }
                    }
                }
                .listRowSeparator(.hidden)

                if vista == .clientes {
                    ForEach(filas) { f in
                        NavigationLink {
                            ClienteServidorDetalle(clienteId: f.clienteId, titulo: f.cliente.isEmpty ? f.telefono : f.cliente)
                        } label: {
                            FilaServicioS(nombre: f.cliente, telefono: f.telefono,
                                          detalle: "\(f.plataforma) · \(f.perfil)",
                                          vencimiento: f.vencimiento, dias: f.dias, estado: f.estado)
                        }
                        .swipeActions(edge: .trailing) {
                            if f.ref.bloqueo == nil {
                                Button { aRenovar = f.ref } label: { Label("Cobrar", systemImage: "banknote") }
                                    .tint(.green)
                            }
                        }
                        .swipeActions(edge: .leading) {
                            Button {
                                let m = WhatsAppS.mensaje(nombre: f.cliente, plataforma: f.plataforma, vencimiento: f.vencimiento,
                                                          dias: f.dias, estado: f.estado, exento: f.exento)
                                if let url = WhatsAppS.enlace(telefono: f.telefono, mensaje: m) { abrir(url) }
                            } label: { Label("WhatsApp", systemImage: "message") }
                                .tint(.teal)
                        }
                    }
                } else {
                    ForEach(cuentas) { c in
                        NavigationLink {
                            CuentaServidorDetalle(cuentaId: c.id, titulo: c.correo)
                        } label: {
                            FilaServicioS(nombre: c.correo, telefono: "", detalle: [c.plataforma, c.tarjeta].filter { !$0.isEmpty }.joined(separator: " · "),
                                          vencimiento: c.proximoPago, dias: c.diasPago, estado: c.estado)
                        }
                        .swipeActions(edge: .trailing) {
                            Button { aPagar = c } label: { Label("Pagar", systemImage: "creditcard") }.tint(.blue)
                        }
                    }
                }
            }
            .overlay {
                if cargando && filas.isEmpty && cuentas.isEmpty && error == nil {
                    ProgressView()
                } else {
                    AvisoCarga(error: error,
                               vacio: (vista == .clientes ? filas.isEmpty : cuentas.isEmpty) && !cargando ? "Nada en esta lista" : nil) {
                        Task { await cargar() }
                    }
                }
            }
            .navigationTitle("Vencimientos")
            .refreshable { await cargar() }
            .task(id: "\(vista.rawValue)-\(filtro)-\(sesion.version)") { await cargar() }
            .sheet(item: $aRenovar) { RenovarServidorView(servicio: $0) }
            .sheet(item: $aPagar) { PagoCuentaServidorView(cuenta: $0) }
        }
    }

    private func cargar() async {
        cargando = true
        defer { cargando = false }
        do {
            if vista == .clientes {
                let d = try await sesion.get("/vencimientos/clientes", ["filtro": filtro])
                filas = d["clientes"].lista.map(VencimientoS.init)
            } else {
                let d = try await sesion.get("/vencimientos/cuentas", ["dias": "7", "incluir_vencidas": "true"])
                cuentas = d["cuentas"].lista.map(CuentaS.init)
            }
            error = nil
        } catch let e as ErrorServidor where e.sinSesion {
        } catch {
            self.error = error.localizedDescription
        }
    }
}
