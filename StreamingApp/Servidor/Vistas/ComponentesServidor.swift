import SwiftUI
import UIKit

/// Mensaje de error con botón para reintentar, o aviso de lista vacía.
struct AvisoCarga: View {
    let error: String?
    var vacio: String? = nil
    var reintentar: () -> Void

    var body: some View {
        if let error {
            ContentUnavailableView {
                Label("No se pudo cargar", systemImage: "wifi.exclamationmark")
            } description: {
                Text(error)
            } actions: {
                Button("Reintentar", action: reintentar).buttonStyle(.borderedProminent)
            }
        } else if let vacio {
            ContentUnavailableView(vacio, systemImage: "tray")
        }
    }
}

/// Recordatorio y enlace de WhatsApp, igual que en el panel web.
/// Solo abre WhatsApp con el texto; la persona decide si lo envía.
enum WhatsAppS {
    static func mensaje(nombre: String, plataforma: String, vencimiento: String?, dias: Int?,
                        estado: String, exento: Bool) -> String {
        let primero = nombre.split(separator: " ").first.map(String.init) ?? ""
        let saludo = primero.isEmpty ? "Hola" : "Hola \(primero)"
        if exento || estado == "exento" {
            return "\(saludo), nos comunicamos sobre tu acceso a \(plataforma). Tu servicio está exento de cobro."
        }
        guard let vencimiento, estado != "pendiente" else {
            return "\(saludo), queremos confirmar los datos de tu servicio de \(plataforma). ¿Podrías ayudarnos a verificar la fecha de vencimiento?"
        }
        let fecha = FechaS.corta(vencimiento)
        if let dias, dias < 0 {
            return "\(saludo), te recordamos que tu servicio de \(plataforma) venció el \(fecha). Si deseas renovarlo, puedes comunicarte con nosotros. ¡Gracias!"
        }
        return "\(saludo), te recordamos que tu servicio de \(plataforma) vence el \(fecha). Si deseas renovarlo, puedes comunicarte con nosotros. ¡Gracias!"
    }

    static func enlace(telefono: String, mensaje: String) -> URL? {
        let digitos = telefono.filter(\.isNumber)
        guard !digitos.isEmpty else { return nil }
        var c = URLComponents(string: "https://wa.me/\(digitos)")
        c?.queryItems = [URLQueryItem(name: "text", value: mensaje)]
        return c?.url
    }
}

/// Fila de un servicio que vence: persona, plataforma y días.
struct FilaServicioS: View {
    let nombre: String
    let telefono: String
    let detalle: String
    let vencimiento: String?
    let dias: Int?
    let estado: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(nombre.isEmpty ? telefono : nombre).lineLimit(1)
                Spacer()
                if estado == "suspendido" || estado == "exento" || estado == "pendiente" {
                    Text(nombreEstado(estado)).font(.caption.weight(.semibold))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.secondary.opacity(0.15), in: Capsule())
                        .foregroundStyle(.secondary)
                } else if let dias {
                    BadgeDias(dias: dias)
                }
            }
            if !nombre.isEmpty && !telefono.isEmpty {
                Text(telefono).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                Label(FechaS.larga(vencimiento), systemImage: "calendar")
                if !detalle.isEmpty { Text(detalle).lineLimit(1) }
            }
            .font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

/// Dato con etiqueta para las tarjetas del inicio.
struct CifraS: View {
    let titulo: String
    let valor: String
    var color: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(titulo).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            Text(valor).font(.title3.weight(.semibold).monospacedDigit()).foregroundStyle(color)
                .minimumScaleFactor(0.6).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// Clave de operación como la del panel: la misma mientras no cambien los
/// datos, para que tocar "Guardar" dos veces no registre dos cobros.
struct ClaveOperacion {
    private var firma = ""
    private var clave = UUID().uuidString.lowercased()

    mutating func para(_ datos: [String: Any]) -> String {
        let nueva = datos.keys.sorted().map { "\($0)=\(String(describing: datos[$0]!))" }.joined(separator: "&")
        if nueva != firma {
            firma = nueva
            clave = UUID().uuidString.lowercased()
        }
        return clave
    }
}

/// Texto limpio, o null para el JSON si está vacío.
func valorONulo(_ s: String?) -> Any {
    guard let s else { return NSNull() }
    let limpio = s.trimmingCharacters(in: .whitespacesAndNewlines)
    if limpio.isEmpty { return NSNull() }
    return limpio
}
