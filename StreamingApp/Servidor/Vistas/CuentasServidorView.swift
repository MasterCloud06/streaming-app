import SwiftUI

/// Cuentas de streaming agrupadas por plataforma.
struct CuentasServidorView: View {
    @Environment(Sesion.self) private var sesion
    @State private var cuentas: [CuentaS] = []
    @State private var buscar = ""
    @State private var cargando = false
    @State private var error: String?

    private var grupos: [(String, [CuentaS])] {
        let q = buscar.lowercased()
        let filtradas = q.isEmpty ? cuentas : cuentas.filter {
            $0.correo.lowercased().contains(q) || $0.plataforma.lowercased().contains(q)
        }
        let dic = Dictionary(grouping: filtradas, by: \.plataforma)
        return dic.keys.sorted { $0.lowercased() < $1.lowercased() }.map { k in
            (k, (dic[k] ?? []).sorted { ($0.proximoPago ?? "9999") < ($1.proximoPago ?? "9999") })
        }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(grupos, id: \.0) { grupo in
                    Section(grupo.0) {
                        ForEach(grupo.1) { c in
                            NavigationLink {
                                CuentaServidorDetalle(cuentaId: c.id, titulo: c.correo)
                            } label: {
                                CuentaFilaS(cuenta: c)
                            }
                        }
                    }
                }
            }
            .overlay {
                if cargando && cuentas.isEmpty && error == nil {
                    ProgressView()
                } else {
                    AvisoCarga(error: error, vacio: cuentas.isEmpty && !cargando ? "Todavía no hay cuentas" : nil) {
                        Task { await cargar() }
                    }
                }
            }
            .searchable(text: $buscar, prompt: "Correo o plataforma")
            .navigationTitle("Cuentas")
            .refreshable { await cargar() }
            .task(id: sesion.version) { await cargar() }
        }
    }

    private func cargar() async {
        cargando = true
        defer { cargando = false }
        do {
            cuentas = try await sesion.get("/cuentas").lista.map(CuentaS.init)
            error = nil
        } catch let e as ErrorServidor where e.sinSesion {
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct CuentaFilaS: View {
    let cuenta: CuentaS

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(cuenta.correo).lineLimit(1)
                Spacer()
                if cuenta.estado != "activa" && !cuenta.estado.isEmpty {
                    Text(nombreEstado(cuenta.estado)).font(.caption).foregroundStyle(.secondary)
                } else if let d = cuenta.diasPago {
                    BadgeDias(dias: d)
                }
            }
            HStack(spacing: 8) {
                Label("Paga \(FechaS.larga(cuenta.proximoPago))", systemImage: "creditcard")
                Text("\(cuenta.clientesActivos) clientes")
                if !cuenta.tarjeta.isEmpty { Text(cuenta.tarjeta).lineLimit(1) }
            }
            .font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// Detalle de una cuenta: perfiles, personas, pagos y cierres de sesión.
struct CuentaServidorDetalle: View {
    let cuentaId: Int
    let titulo: String

    @Environment(Sesion.self) private var sesion
    @Environment(\.openURL) private var abrir
    @State private var datos: CuentaCompletaS?
    @State private var pagos: [PagoS] = []
    @State private var cierres: [J] = []
    @State private var error: String?
    @State private var aRenovar: ServicioRef?
    @State private var pagar = false
    @State private var cierre = false
    @State private var verClave = false
    @State private var aDispositivo: PlazaS?

    var body: some View {
        List {
            if let d = datos {
                Section {
                    LabeledContent("Plataforma", value: d.cuenta.plataforma)
                    LabeledContent("Correo") {
                        Text(d.cuenta.correo).textSelection(.enabled)
                    }
                    LabeledContent("Próximo pago") {
                        HStack {
                            Text(FechaS.larga(d.cuenta.proximoPago))
                            if let dias = d.cuenta.diasPago { BadgeDias(dias: dias) }
                        }
                    }
                    if !d.cuenta.tarjeta.isEmpty { LabeledContent("Tarjeta", value: d.cuenta.tarjeta) }
                    LabeledContent("Último cierre de sesión", value: FechaS.corta(d.cuenta.ultimoCierre))
                    LabeledContent("Estado", value: nombreEstado(d.cuenta.estado))
                    LabeledContent("Ocupación", value: "\(d.resumen["ocupados"].i) de \(d.resumen["capacidad"].i)")
                    if !d.cuenta.observaciones.isEmpty {
                        Text(d.cuenta.observaciones).font(.callout).foregroundStyle(.secondary)
                    }
                }

                Section {
                    Button { verClave = true } label: { Label("Ver contraseña", systemImage: "key") }
                    Button { pagar = true } label: { Label("Registrar pago de la cuenta", systemImage: "creditcard") }
                    Button { cierre = true } label: { Label("Registrar cierre de sesión", systemImage: "rectangle.portrait.and.arrow.right") }
                }

                ForEach(d.perfiles) { p in
                    Section {
                        if p.plazas.isEmpty {
                            Text("Sin personas").foregroundStyle(.secondary)
                        }
                        ForEach(p.plazas) { pl in
                            plaza(pl, perfil: p, cuenta: d.cuenta)
                        }
                    } header: {
                        HStack {
                            Text(p.nombre)
                            if !p.pin.isEmpty { Text("PIN \(p.pin)") }
                            Spacer()
                            Text("\(p.ocupados)/\(p.maxClientes)")
                        }
                    }
                }

                if !pagos.isEmpty {
                    Section("Pagos de la cuenta") {
                        ForEach(pagos.prefix(12)) { FilaPagoS(pago: $0) }
                    }
                }
                if !cierres.isEmpty {
                    Section("Cierres de sesión") {
                        ForEach(Array(cierres.prefix(12).enumerated()), id: \.offset) { _, c in
                            VStack(alignment: .leading) {
                                Text(FechaS.larga(c["fecha_cierre"].texto ?? c["fecha"].texto))
                                if let m = c["motivo"].texto { Text(m).font(.caption).foregroundStyle(.secondary) }
                            }
                        }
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
        .sheet(isPresented: $pagar) {
            if let c = datos?.cuenta { PagoCuentaServidorView(cuenta: c) }
        }
        .sheet(isPresented: $cierre) { CierreSesionServidorView(cuentaId: cuentaId) }
        .sheet(isPresented: $verClave) { VerContrasenaServidorView(cuentaId: cuentaId) }
        .sheet(item: $aDispositivo) { DispositivoServidorView(asignacionId: $0.id, persona: $0.nombre.isEmpty ? $0.telefono : $0.nombre) }
    }

    @ViewBuilder
    private func plaza(_ pl: PlazaS, perfil: PerfilS, cuenta: CuentaS) -> some View {
        let ref = ServicioRef(id: pl.id, cliente: pl.nombre, telefono: pl.telefono, plataforma: cuenta.plataforma,
                              perfil: perfil.nombre, vencimiento: pl.vencimiento, estado: pl.estado)
        NavigationLink {
            ClienteServidorDetalle(clienteId: pl.clienteId, titulo: pl.nombre.isEmpty ? pl.telefono : pl.nombre)
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                FilaServicioS(nombre: pl.nombre, telefono: pl.telefono, detalle: "",
                              vencimiento: pl.vencimiento, dias: pl.dias, estado: pl.estado)
                if !pl.dispositivos.isEmpty {
                    Label(pl.dispositivos.map(\.texto).joined(separator: ", "), systemImage: "tv")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
        }
        .swipeActions(edge: .trailing) {
            if ref.bloqueo == nil {
                Button { aRenovar = ref } label: { Label("Cobrar", systemImage: "banknote") }.tint(.green)
            }
            Button { aDispositivo = pl } label: { Label("Dispositivo", systemImage: "tv") }.tint(.indigo)
        }
        .swipeActions(edge: .leading) {
            Button {
                let m = WhatsAppS.mensaje(nombre: pl.nombre, plataforma: cuenta.plataforma, vencimiento: pl.vencimiento,
                                          dias: pl.dias, estado: pl.estado, exento: pl.exento)
                if let url = WhatsAppS.enlace(telefono: pl.telefono, mensaje: m) { abrir(url) }
            } label: { Label("WhatsApp", systemImage: "message") }.tint(.teal)
        }
    }

    private func cargar() async {
        do {
            let d = try await sesion.get("/cuentas/\(cuentaId)/completa")
            datos = CuentaCompletaS(d)
            error = nil
        } catch let e as ErrorServidor where e.sinSesion {
            return
        } catch {
            self.error = error.localizedDescription
            return
        }
        // El historial es secundario: si falla, la cuenta se muestra igual.
        if let p = try? await sesion.get("/cuentas/\(cuentaId)/pagos") {
            let lista = p["pagos"].lista.isEmpty ? p.lista : p["pagos"].lista
            pagos = lista.map { PagoS($0, deCuenta: true) }
        }
        if let c = try? await sesion.get("/cuentas/\(cuentaId)/cierres-sesion") {
            cierres = c.lista
        }
    }
}

struct FilaPagoS: View {
    let pago: PagoS

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(DineroS.bs(pago.monto)).font(.body.monospacedDigit()).strikethrough(pago.anulado)
                if let m = pago.meses, m > 0 { Text("· \(m) mes\(m == 1 ? "" : "es")").foregroundStyle(.secondary) }
                Spacer()
                Text(FechaS.corta(pago.fecha)).font(.caption).foregroundStyle(.secondary)
            }
            if !pago.quien.isEmpty || !pago.detalle.isEmpty {
                Text([pago.quien, pago.detalle].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Text("Vence: \(FechaS.corta(pago.venceAntes)) → \(FechaS.corta(pago.venceDespues))\(pago.metodo.isEmpty ? "" : " · \(pago.metodo)")")
                .font(.caption2).foregroundStyle(.secondary)
            if pago.anulado { Text("Anulado").font(.caption2).foregroundStyle(.red) }
        }
    }
}
