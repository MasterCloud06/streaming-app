import Foundation

// Datos tal como los manda el backend, leídos con tolerancia.
// Las fechas llegan como texto "AAAA-MM-DD".

struct DispositivoS: Identifiable, Hashable {
    let id: Int
    let tipo: String
    let marca: String
    let modelo: String

    init(_ j: J) {
        id = j["id"].i
        tipo = j["tipo"].t
        marca = j["marca"].t
        modelo = j["modelo"].t
    }

    /// Igual que el panel: oculta los textos de relleno de la importación.
    var texto: String {
        let partes = [marca, tipo].filter { !$0.isEmpty && $0.lowercased() != "sin especificar" }
        var t = partes.joined(separator: " · ")
        if !modelo.isEmpty { t = t.isEmpty ? modelo : "\(t) (\(modelo))" }
        t = t.replacingOccurrences(of: "Según nota (", with: "").replacingOccurrences(of: "según nota (", with: "")
        if t.hasSuffix(")") && !t.contains("(") { t.removeLast() }
        return t.isEmpty ? "Dispositivo" : t
    }
}

/// Lo necesario para cobrar una renovación, venga de donde venga.
struct ServicioRef: Identifiable, Hashable {
    let id: Int              // asignacion_id
    let cliente: String
    let telefono: String
    let plataforma: String
    let perfil: String
    let vencimiento: String?
    let estado: String

    var bloqueo: String? {
        switch estado {
        case "exento": return "Este servicio está exento de cobro. Cambia su condición en el panel antes de cobrar."
        case "suspendido": return "Este servicio está suspendido. Reactívalo en el panel antes de renovar."
        default: return nil
        }
    }
}

/// Fila de /vencimientos/clientes.
struct VencimientoS: Identifiable, Hashable {
    let id: Int
    let clienteId: Int
    let cliente: String
    let telefono: String
    let plataforma: String
    let cuentaId: Int
    let cuentaCorreo: String
    let perfil: String
    let vencimiento: String?
    let dias: Int?
    let estado: String
    let observaciones: String
    let exento: Bool
    let pagoPendiente: Bool

    init(_ j: J) {
        id = j["asignacion_id"].i
        clienteId = j["cliente_id"].i
        cliente = j["cliente_nombre"].t
        telefono = j["telefono"].t
        plataforma = j["plataforma"].t
        cuentaId = j["cuenta_id"].i
        cuentaCorreo = j["cuenta_correo"].t
        perfil = j["perfil"].t
        vencimiento = j["fecha_vencimiento"].texto
        dias = j["dias_restantes"].entero
        estado = j["estado"].t
        observaciones = j["observaciones"].t
        exento = j["exento_cobro"].verdadero
        pagoPendiente = !j["pago_pendiente_id"].esNulo
    }

    var ref: ServicioRef {
        ServicioRef(id: id, cliente: cliente, telefono: telefono, plataforma: plataforma,
                    perfil: perfil, vencimiento: vencimiento, estado: estado)
    }
}

/// Fila de /cuentas.
struct CuentaS: Identifiable, Hashable {
    let id: Int
    let plataforma: String
    let correo: String
    let proximoPago: String?
    let diasPago: Int?
    let banco: String
    let tarjeta4: String
    let ultimoCierre: String?
    let estado: String
    let observaciones: String
    let maxPerfiles: Int
    let totalPerfiles: Int
    let clientesActivos: Int

    init(_ j: J) {
        id = j["id"].i
        plataforma = j["plataforma"].t
        correo = j["correo"].t
        proximoPago = j["fecha_proximo_pago"].texto ?? j["proximo_pago"].texto
        diasPago = j["dias_para_pago"].entero
        banco = j["banco"].t
        tarjeta4 = j["tarjeta_ultimos_4"].t
        ultimoCierre = j["fecha_ultimo_cierre_sesion"].texto ?? j["ultimo_cierre_sesion"].texto
        estado = j["estado"].t
        observaciones = j["observaciones"].t
        maxPerfiles = j["max_perfiles"].i
        totalPerfiles = j["total_perfiles"].i
        clientesActivos = j["clientes_activos"].i
    }

    var tarjeta: String {
        [banco, tarjeta4.isEmpty ? "" : "•\(tarjeta4)"].filter { !$0.isEmpty }.joined(separator: " ")
    }
}

/// Persona dentro de un perfil (en /cuentas/:id/completa).
struct PlazaS: Identifiable, Hashable {
    let id: Int               // asignacion_id
    let clienteId: Int
    let nombre: String
    let telefono: String
    let inicio: String?
    let vencimiento: String?
    let exento: Bool
    let dias: Int?
    let estado: String
    let observaciones: String
    let dispositivos: [DispositivoS]

    init(_ j: J) {
        id = j["asignacion_id"].i
        clienteId = j["cliente_id"].i
        nombre = j["nombre"].t
        telefono = j["telefono"].t
        inicio = j["fecha_inicio"].texto
        vencimiento = j["vencimiento"].texto ?? j["fecha_vencimiento"].texto
        exento = j["exento_cobro"].verdadero
        dias = j["dias_restantes"].entero
        estado = j["estado"].t
        observaciones = j["observaciones"].t
        dispositivos = j["dispositivos"].lista.map(DispositivoS.init)
    }
}

struct PerfilS: Identifiable, Hashable {
    let id: Int
    let nombre: String
    let pin: String
    let estado: String
    let maxClientes: Int
    let ocupados: Int
    let disponibles: Int
    let plazas: [PlazaS]

    init(_ j: J) {
        id = j["id"].i
        nombre = j["nombre"].t
        pin = j["pin"].t
        estado = j["estado"].t
        maxClientes = j["max_clientes"].i
        ocupados = j["ocupados"].i
        disponibles = j["disponibles"].i
        plazas = j["clientes"].lista.map(PlazaS.init)
    }
}

struct CuentaCompletaS {
    let cuenta: CuentaS
    let perfiles: [PerfilS]
    let resumen: J

    init(_ j: J) {
        cuenta = CuentaS(j)
        perfiles = j["perfiles"].lista.map(PerfilS.init)
        resumen = j["resumen"]
    }
}

/// Fila de /clientes.
struct ClienteS: Identifiable, Hashable {
    let id: Int
    let nombre: String
    let telefono: String
    let observaciones: String
    let activas: Int
    let pendientes: Int
    let proximoVencimiento: String?

    init(_ j: J) {
        id = j["id"].i
        nombre = j["nombre"].t
        telefono = j["telefono"].t
        observaciones = j["observaciones"].t
        activas = j["asignaciones_activas"].i
        pendientes = j["asignaciones_pendientes"].i
        proximoVencimiento = j["proximo_vencimiento"].texto
    }
}

/// Servicio de una persona (en /clientes/:id).
struct ServicioClienteS: Identifiable, Hashable {
    let id: Int               // asignacion_id
    let plataforma: String
    let cuentaId: Int
    let cuentaCorreo: String
    let perfil: String
    let pin: String
    let exento: Bool
    let inicio: String?
    let vencimiento: String?
    let dias: Int?
    let estado: String
    let observaciones: String
    let dispositivos: [DispositivoS]
    let ultimoPagoFecha: String?
    let ultimoPagoMonto: Double?

    init(_ j: J) {
        id = j["asignacion_id"].i
        plataforma = j["plataforma"].t
        cuentaId = j["cuenta_id"].i
        cuentaCorreo = j["cuenta_correo"].t
        perfil = j["perfil"].t
        pin = j["pin"].t
        exento = j["exento_cobro"].verdadero
        inicio = j["fecha_inicio"].texto
        vencimiento = j["fecha_vencimiento"].texto
        dias = j["dias_restantes"].entero
        estado = j["estado"].t
        observaciones = j["observaciones"].t
        dispositivos = j["dispositivos"].lista.map(DispositivoS.init)
        ultimoPagoFecha = j["ultimo_pago"]["fecha_pago"].texto
        ultimoPagoMonto = j["ultimo_pago"]["monto"].numero
    }
}

struct PagoS: Identifiable, Hashable {
    let id: Int
    let fecha: String?
    let monto: Double
    let meses: Int?
    let venceAntes: String?
    let venceDespues: String?
    let metodo: String
    let observaciones: String
    let quien: String
    let detalle: String
    let anulado: Bool

    init(_ j: J, deCuenta: Bool) {
        id = j["id"].i
        fecha = j["fecha_pago"].texto
        monto = j["monto"].n
        meses = j["meses"].entero
        venceAntes = j["fecha_vencimiento_anterior"].texto
        venceDespues = j["fecha_vencimiento_nueva"].texto
        metodo = j["metodo_pago"].t
        observaciones = j["observaciones"].t
        if deCuenta {
            quien = j["cuenta_correo"].texto ?? j["correo"].t
            detalle = j["plataforma"].t
        } else {
            quien = j["cliente_nombre"].texto ?? j["telefono"].t
            detalle = [j["plataforma"].t, j["perfil"].t].filter { !$0.isEmpty }.joined(separator: " · ")
        }
        anulado = j["anulado"].verdadero || j["devuelto"].verdadero
    }
}

// MARK: Formatos

enum FechaS {
    static let zona = TimeZone(identifier: "America/La_Paz") ?? .current

    private static let lector: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = zona
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func fecha(_ s: String?) -> Date? {
        guard let s, s.count >= 10 else { return nil }
        return lector.date(from: String(s.prefix(10)))
    }

    static func texto(_ d: Date) -> String { lector.string(from: d) }

    static func hoy() -> String { texto(.now) }

    /// "12/12/2026", como en el panel.
    static func corta(_ s: String?) -> String {
        guard let s, s.count >= 10 else { return "—" }
        let p = s.prefix(10).split(separator: "-")
        guard p.count == 3 else { return s }
        return "\(p[2])/\(p[1])/\(p[0])"
    }

    /// "12 de diciembre" (con año si no es este año).
    static func larga(_ s: String?) -> String {
        guard let d = fecha(s) else { return "—" }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zona
        let c = cal.dateComponents([.year, .month, .day], from: d)
        let meses = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio",
                     "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
        let mes = meses[max(0, min(11, (c.month ?? 1) - 1))]
        let anioActual = cal.component(.year, from: .now)
        let base = "\(c.day ?? 0) de \(mes)"
        return c.year == anioActual ? base : "\(base) de \(c.year ?? 0)"
    }
}

enum DineroS {
    private static let f: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "es_BO")
        f.numberStyle = .decimal
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = 2
        return f
    }()

    static func bs(_ v: Double) -> String {
        "Bs " + (f.string(from: NSNumber(value: v)) ?? String(format: "%.2f", v))
    }
}

/// Textos del estado de un servicio.
func nombreEstado(_ e: String) -> String {
    switch e {
    case "activo": return "Activo"
    case "vencido": return "Vencido"
    case "suspendido": return "Suspendido"
    case "pendiente": return "Sin fecha"
    case "exento": return "Exento"
    case "activa": return "Activa"
    case "inactiva": return "Inactiva"
    default: return e.capitalized
    }
}
