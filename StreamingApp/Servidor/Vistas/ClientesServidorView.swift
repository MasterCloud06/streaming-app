import SwiftUI

/// Personas, con búsqueda por nombre o teléfono en el servidor.
struct ClientesServidorView: View {
    @Environment(Sesion.self) private var sesion
    @State private var clientes: [ClienteS] = []
    @State private var buscar = ""
    @State private var cargando = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List(clientes) { c in
                NavigationLink {
                    ClienteServidorDetalle(clienteId: c.id, titulo: c.nombre.isEmpty ? c.telefono : c.nombre)
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(c.nombre.isEmpty ? c.telefono : c.nombre).lineLimit(1)
                            Spacer()
                            if let v = c.proximoVencimiento, let d = FechaS.fecha(v), let hoy = FechaS.fecha(FechaS.hoy()) {
                                BadgeDias(dias: Calendar(identifier: .gregorian).dateComponents([.day], from: hoy, to: d).day ?? 0)
                            }
                        }
                        HStack(spacing: 8) {
                            if !c.nombre.isEmpty { Text(c.telefono).monospacedDigit() }
                            Text("\(c.activas) servicio\(c.activas == 1 ? "" : "s")")
                            if c.proximoVencimiento != nil { Text("vence \(FechaS.larga(c.proximoVencimiento))") }
                        }
                        .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .overlay {
                if cargando && clientes.isEmpty && error == nil {
                    ProgressView()
                } else {
                    AvisoCarga(error: error, vacio: clientes.isEmpty && !cargando ? "No hay personas que coincidan" : nil) {
                        Task { await cargar() }
                    }
                }
            }
            .searchable(text: $buscar, prompt: "Nombre o teléfono")
            .navigationTitle("Clientes")
            .refreshable { await cargar() }
            .task(id: "\(buscar)-\(sesion.version)") {
                if !buscar.isEmpty { try? await Task.sleep(for: .milliseconds(350)) }
                if Task.isCancelled { return }
                await cargar()
            }
        }
    }

    private func cargar() async {
        cargando = true
        defer { cargando = false }
        do {
            let q = buscar.trimmingCharacters(in: .whitespaces)
            clientes = try await sesion.get("/clientes", ["q": q, "limite": "500"]).lista.map(ClienteS.init)
            error = nil
        } catch let e as ErrorServidor where e.sinSesion {
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }
}

/// Una persona con todos sus servicios, pagos y dispositivos.
struct ClienteServidorDetalle: View {
    let clienteId: Int
    let titulo: String

    @Environment(Sesion.self) private var sesion
    @Environment(\.openURL) private var abrir
    @State private var datos: J?
    @State private var servicios: [ServicioClienteS] = []
    @State private var pagos: [PagoS] = []
    @State private var error: String?
    @State private var aRenovar: ServicioRef?
    @State private var aDispositivo: ServicioClienteS?
    @State private var borrando: DispositivoS?

    var body: some View {
        List {
            if let d = datos {
                Section {
                    LabeledContent("Nombre", value: d["nombre"].texto ?? "—")
                    LabeledContent("Teléfono") { Text(d["telefono"].t).monospacedDigit().textSelection(.enabled) }
                    if let o = d["observaciones"].texto { Text(o).font(.callout).foregroundStyle(.secondary) }
                }

                ForEach(servicios) { s in
                    servicio(s, nombre: d["nombre"].t, telefono: d["telefono"].t)
                }
                if servicios.isEmpty {
                    Section { Text("Sin servicios").foregroundStyle(.secondary) }
                }

                if !pagos.isEmpty {
                    Section("Pagos") {
                        ForEach(pagos.prefix(20)) { FilaPagoS(pago: $0) }
                    }
                }
            } else if error == nil {
                ProgressView()
            }
        }
        .overlay { AvisoCarga(error: datos == nil ? error : nil) { Task { await cargar() } } }
        .navigationTitle(titulo)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await cargar() }
        .task(id: sesion.version) { await cargar() }
        .sheet(item: $aRenovar) { RenovarServidorView(servicio: $0) }
        .sheet(item: $aDispositivo) { s in
            DispositivoServidorView(asignacionId: s.id, persona: titulo)
        }
        .confirmationDialog("¿Quitar este dispositivo?", isPresented: Binding(get: { borrando != nil }, set: { if !$0 { borrando = nil } }),
                            titleVisibility: .visible, presenting: borrando) { disp in
            Button("Quitar \(disp.texto)", role: .destructive) {
                Task { await quitar(disp) }
            }
        }
    }

    @ViewBuilder
    private func servicio(_ s: ServicioClienteS, nombre: String, telefono: String) -> some View {
        let ref = ServicioRef(id: s.id, cliente: nombre, telefono: telefono, plataforma: s.plataforma,
                              perfil: s.perfil, vencimiento: s.vencimiento, estado: s.estado)
        Section {
            HStack {
                Text("Vence \(FechaS.larga(s.vencimiento))")
                Spacer()
                if s.estado == "activo" || s.estado == "vencido", let dias = s.dias {
                    BadgeDias(dias: dias)
                } else {
                    Text(nombreEstado(s.estado)).foregroundStyle(.secondary)
                }
            }
            NavigationLink {
                CuentaServidorDetalle(cuentaId: s.cuentaId, titulo: s.cuentaCorreo)
            } label: {
                LabeledContent("Cuenta", value: s.cuentaCorreo)
            }
            LabeledContent("Perfil", value: s.pin.isEmpty ? s.perfil : "\(s.perfil) · PIN \(s.pin)")
            if let f = s.ultimoPagoFecha {
                LabeledContent("Último pago", value: "\(DineroS.bs(s.ultimoPagoMonto ?? 0)) el \(FechaS.corta(f))")
            }
            ForEach(s.dispositivos) { disp in
                Label(disp.texto, systemImage: "tv")
                    .swipeActions {
                        Button(role: .destructive) { borrando = disp } label: { Label("Quitar", systemImage: "trash") }
                    }
            }
            if !s.observaciones.isEmpty { Text(s.observaciones).font(.callout).foregroundStyle(.secondary) }

            HStack {
                if let b = ref.bloqueo {
                    Text(b).font(.caption).foregroundStyle(.secondary)
                } else {
                    Button { aRenovar = ref } label: { Label("Cobrar", systemImage: "banknote") }
                        .buttonStyle(.borderedProminent).tint(.green)
                }
                Spacer()
                Button {
                    let m = WhatsAppS.mensaje(nombre: nombre, plataforma: s.plataforma, vencimiento: s.vencimiento,
                                              dias: s.dias, estado: s.estado, exento: s.exento)
                    if let url = WhatsAppS.enlace(telefono: telefono, mensaje: m) { abrir(url) }
                } label: { Image(systemName: "message") }
                    .buttonStyle(.bordered)
                Button { aDispositivo = s } label: { Image(systemName: "plus.rectangle.on.rectangle") }
                    .buttonStyle(.bordered)
            }
        } header: {
            Text("\(s.plataforma) · \(s.perfil)")
        }
    }

    private func cargar() async {
        do {
            let d = try await sesion.get("/clientes/\(clienteId)")
            datos = d
            servicios = d["servicios"].lista.map(ServicioClienteS.init)
            error = nil
        } catch let e as ErrorServidor where e.sinSesion {
            return
        } catch {
            self.error = error.localizedDescription
            return
        }
        if let p = try? await sesion.get("/pagos/clientes", ["cliente_id": String(clienteId)]) {
            pagos = p["pagos"].lista.map { PagoS($0, deCuenta: false) }
        }
    }

    private func quitar(_ d: DispositivoS) async {
        do {
            _ = try await sesion.delete("/dispositivos/\(d.id)")
            sesion.huboCambios()
        } catch {
            self.error = error.localizedDescription
        }
        borrando = nil
    }
}
