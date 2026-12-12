import SwiftUI
import UIKit

/// Cobrar una renovación, con las mismas opciones del panel.
struct RenovarServidorView: View {
    let servicio: ServicioRef

    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var cerrar

    enum Modo: String { case meses, fecha }
    enum Base: String { case auto, hoy, vencimiento }

    @State private var modo = Modo.meses
    @State private var meses = 1
    @State private var base = Base.auto
    @State private var fechaExacta = Date.now
    @State private var monto = ""
    @State private var fechaPago = Date.now
    @State private var metodo = ""
    @State private var observaciones = ""
    @State private var guardando = false
    @State private var error: String?
    @State private var resultado: String?
    @State private var clave = ClaveOperacion()
    @State private var montoSugerido: String?

    private let metodos = ["QR", "Efectivo", "Transferencia"]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Persona", value: servicio.cliente.isEmpty ? servicio.telefono : servicio.cliente)
                    LabeledContent("Servicio", value: "\(servicio.plataforma) · \(servicio.perfil)")
                    LabeledContent("Vence", value: FechaS.larga(servicio.vencimiento))
                }

                Section("Nuevo vencimiento") {
                    Picker("Cómo", selection: $modo) {
                        Text("Por meses").tag(Modo.meses)
                        Text("Fecha exacta").tag(Modo.fecha)
                    }
                    .pickerStyle(.segmented)
                    if modo == .meses {
                        Stepper("\(meses) mes\(meses == 1 ? "" : "es")", value: $meses, in: 1...24)
                        Picker("Contar desde", selection: $base) {
                            Text("Automático").tag(Base.auto)
                            Text("Hoy").tag(Base.hoy)
                            Text("El vencimiento").tag(Base.vencimiento)
                        }
                    } else {
                        DatePicker("Vence el", selection: $fechaExacta, displayedComponents: .date)
                    }
                }

                Section("Pago") {
                    HStack {
                        Text("Bs")
                        TextField("Monto", text: $monto).keyboardType(.decimalPad)
                    }
                    DatePicker("Fecha de pago", selection: $fechaPago, in: ...Date.now, displayedComponents: .date)
                    TextField("Método (QR, efectivo…)", text: $metodo)
                    HStack {
                        ForEach(metodos, id: \.self) { m in
                            Button(m) { metodo = m }.buttonStyle(.bordered).font(.caption)
                        }
                    }
                    TextField("Observaciones", text: $observaciones, axis: .vertical)
                }

                if let error {
                    Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
                }
                if let resultado {
                    Section { Label(resultado, systemImage: "checkmark.circle").foregroundStyle(.green) }
                }
            }
            .navigationTitle("Cobrar renovación")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(resultado == nil ? "Cancelar" : "Cerrar") { cerrar() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if guardando { ProgressView() } else {
                        Button("Guardar") { Task { await guardar() } }
                            .disabled(resultado != nil || numero(monto) == nil)
                    }
                }
            }
            .task(id: meses) { await sugerirMonto() }
            .interactiveDismissDisabled(guardando)
        }
    }

    private func numero(_ s: String) -> Double? {
        let v = Double(s.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
        guard let v, v >= 0 else { return nil }
        return v
    }

    /// Tarifa de referencia del panel, si hay una para este servicio.
    private func sugerirMonto() async {
        // Solo cambia el monto si la persona no escribió otro.
        guard monto.isEmpty || monto == montoSugerido else { return }
        let d = try? await sesion.get("/tarifas/referencia",
                                      ["asignacion_id": String(servicio.id), "meses": String(meses), "fecha": FechaS.hoy()])
        if let m = d?["monto"].numero {
            let texto = m == m.rounded() ? String(Int(m)) : String(m)
            monto = texto
            montoSugerido = texto
        }
    }

    private func guardar() async {
        if let b = servicio.bloqueo { error = b; return }
        guard let valor = numero(monto) else { error = "Escribe el monto."; return }
        var datos: [String: Any] = [
            "monto": valor,
            "fecha_pago": FechaS.texto(fechaPago),
            "metodo_pago": valorONulo(metodo),
            "observaciones": valorONulo(observaciones),
            "vencimiento_esperado": valorONulo(servicio.vencimiento),
        ]
        if modo == .meses {
            datos["meses"] = meses
            if base == .hoy { datos["desde_hoy"] = true }
            if base == .vencimiento { datos["desde_hoy"] = false }
        } else {
            datos["fecha_vencimiento_nueva"] = FechaS.texto(fechaExacta)
        }
        datos["clave_operacion"] = clave.para(datos)

        guardando = true
        defer { guardando = false }
        do {
            let r = try await sesion.post("/asignaciones/\(servicio.id)/renovar", datos)
            error = nil
            resultado = "Renovación registrada. Nuevo vencimiento: \(FechaS.corta(r["asignacion"]["fecha_vencimiento"].texto))"
            sesion.huboCambios()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Registrar el pago de una cuenta de streaming.
struct PagoCuentaServidorView: View {
    let cuenta: CuentaS

    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var cerrar

    @State private var porMeses = true
    @State private var meses = 1
    @State private var fechaExacta = Date.now
    @State private var monto = ""
    @State private var fechaPago = Date.now
    @State private var observaciones = ""
    @State private var guardando = false
    @State private var error: String?
    @State private var resultado: String?
    @State private var clave = ClaveOperacion()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Cuenta", value: cuenta.correo)
                    LabeledContent("Plataforma", value: cuenta.plataforma)
                    LabeledContent("Próximo pago", value: FechaS.larga(cuenta.proximoPago))
                }
                Section("Pago") {
                    HStack {
                        Text("Bs")
                        TextField("Monto", text: $monto).keyboardType(.decimalPad)
                    }
                    DatePicker("Fecha de pago", selection: $fechaPago, in: ...Date.now, displayedComponents: .date)
                    Toggle("Por meses", isOn: $porMeses)
                    if porMeses {
                        Stepper("\(meses) mes\(meses == 1 ? "" : "es")", value: $meses, in: 1...24)
                    } else {
                        DatePicker("Próximo pago el", selection: $fechaExacta, displayedComponents: .date)
                    }
                    TextField("Observaciones", text: $observaciones, axis: .vertical)
                }
                if let error {
                    Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
                }
                if let resultado {
                    Section { Label(resultado, systemImage: "checkmark.circle").foregroundStyle(.green) }
                }
            }
            .navigationTitle("Pago de la cuenta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(resultado == nil ? "Cancelar" : "Cerrar") { cerrar() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if guardando { ProgressView() } else {
                        Button("Guardar") { Task { await guardar() } }
                            .disabled(resultado != nil || Double(monto.replacingOccurrences(of: ",", with: ".")) == nil)
                    }
                }
            }
            .interactiveDismissDisabled(guardando)
        }
    }

    private func guardar() async {
        guard let valor = Double(monto.replacingOccurrences(of: ",", with: ".")), valor >= 0 else {
            error = "Escribe el monto."
            return
        }
        var datos: [String: Any] = [
            "monto": valor,
            "fecha_pago": FechaS.texto(fechaPago),
            "observaciones": valorONulo(observaciones),
            "vencimiento_esperado": valorONulo(cuenta.proximoPago),
        ]
        if porMeses { datos["meses"] = meses } else { datos["fecha_vencimiento_nueva"] = FechaS.texto(fechaExacta) }
        datos["clave_operacion"] = clave.para(datos)

        guardando = true
        defer { guardando = false }
        do {
            let r = try await sesion.post("/cuentas/\(cuenta.id)/pagos", datos)
            error = nil
            let nueva = r["cuenta"]["fecha_proximo_pago"].texto ?? r["pago"]["fecha_vencimiento_nueva"].texto
            resultado = "Pago registrado. Próximo pago: \(FechaS.corta(nueva))"
            sesion.huboCambios()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Anotar que se cerraron las sesiones de una cuenta.
struct CierreSesionServidorView: View {
    let cuentaId: Int

    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var cerrar
    @State private var fecha = Date.now
    @State private var motivo = ""
    @State private var guardando = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Fecha", selection: $fecha, in: ...Date.now, displayedComponents: .date)
                TextField("Motivo (opcional)", text: $motivo, axis: .vertical)
                if let error { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
            }
            .navigationTitle("Cierre de sesión")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { cerrar() } }
                ToolbarItem(placement: .confirmationAction) {
                    if guardando { ProgressView() } else { Button("Guardar") { Task { await guardar() } } }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func guardar() async {
        guardando = true
        defer { guardando = false }
        do {
            _ = try await sesion.post("/cuentas/\(cuentaId)/cierres-sesion",
                                      ["fecha_cierre": FechaS.texto(fecha), "motivo": valorONulo(motivo)])
            sesion.huboCambios()
            cerrar()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Agregar un dispositivo a un servicio.
struct DispositivoServidorView: View {
    let asignacionId: Int
    let persona: String

    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var cerrar
    @State private var tipo = ""
    @State private var marca = ""
    @State private var modelo = ""
    @State private var guardando = false
    @State private var error: String?

    private let tipos = ["Smart TV", "Teléfono Android", "iPhone", "Computadora", "Tablet", "TV Box", "Consola"]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Tipo", text: $tipo)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(tipos, id: \.self) { t in
                                Button(t) { tipo = t }.buttonStyle(.bordered).font(.caption)
                            }
                        }
                    }
                    TextField("Marca (obligatoria)", text: $marca)
                    TextField("Modelo (opcional)", text: $modelo)
                } footer: {
                    Text("Para \(persona). Si no sabes la marca, escribe \"Sin especificar\".")
                }
                if let error { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
            }
            .navigationTitle("Nuevo dispositivo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { cerrar() } }
                ToolbarItem(placement: .confirmationAction) {
                    if guardando { ProgressView() } else {
                        Button("Guardar") { Task { await guardar() } }
                            .disabled(tipo.trimmingCharacters(in: .whitespaces).isEmpty || marca.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
        }
    }

    private func guardar() async {
        guardando = true
        defer { guardando = false }
        do {
            _ = try await sesion.post("/asignaciones/\(asignacionId)/dispositivos", [
                "tipo": tipo.trimmingCharacters(in: .whitespaces),
                "marca": marca.trimmingCharacters(in: .whitespaces),
                "modelo": valorONulo(modelo),
            ])
            sesion.huboCambios()
            cerrar()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Muestra la contraseña de una cuenta tras confirmar la del administrador,
/// como en el panel. No se guarda en el iPhone.
struct VerContrasenaServidorView: View {
    let cuentaId: Int

    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var cerrar
    @State private var clave = ""
    @State private var revelada: String?
    @State private var correo = ""
    @State private var trabajando = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                if let revelada {
                    Section {
                        LabeledContent("Correo") { Text(correo).textSelection(.enabled) }
                        LabeledContent("Contraseña") { Text(revelada).font(.body.monospaced()).textSelection(.enabled) }
                        Button {
                            UIPasteboard.general.setItems([[UIPasteboard.typeAutomatic: revelada]],
                                                          options: [.expirationDate: Date.now.addingTimeInterval(120)])
                        } label: { Label("Copiar (se borra en 2 minutos)", systemImage: "doc.on.doc") }
                    }
                } else {
                    Section {
                        SecureField("Tu contraseña del panel", text: $clave).textContentType(.password)
                        Button {
                            Task { await revelar() }
                        } label: {
                            if trabajando { ProgressView() } else { Text("Mostrar") }
                        }
                        .disabled(clave.isEmpty || trabajando)
                    } footer: {
                        Text("Por seguridad el servidor pide tu contraseña de administrador otra vez, y queda anotado en el historial.")
                    }
                }
                if let error { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
            }
            .navigationTitle("Contraseña de la cuenta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Listo") { cerrar() } } }
        }
        .presentationDetents([.medium])
    }

    private func revelar() async {
        trabajando = true
        defer { trabajando = false }
        do {
            let r = try await sesion.post("/cuentas/\(cuentaId)/credenciales", ["password_admin": clave],
                                          cerrarSiNoAutoriza: false)
            correo = r["correo"].t
            revelada = r["contrasena"].t
            clave = ""
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}
