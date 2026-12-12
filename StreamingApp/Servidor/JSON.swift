import Foundation

/// Valor JSON tolerante. El backend a veces manda números como texto
/// (montos de PostgreSQL) y muchos campos pueden faltar o venir nulos,
/// así que se lee todo con accesos que nunca fallan.
enum J: Equatable {
    case null
    case bool(Bool)
    case num(Double)
    case str(String)
    case arr([J])
    case obj([String: J])

    static func desde(_ datos: Data) throws -> J {
        let valor = try JSONSerialization.jsonObject(with: datos, options: [.fragmentsAllowed])
        return J(cualquiera: valor)
    }

    init(cualquiera: Any) {
        if let n = cualquiera as? NSNumber {
            if CFGetTypeID(n) == CFBooleanGetTypeID() {
                self = .bool(n.boolValue)
            } else {
                self = .num(n.doubleValue)
            }
        } else if let s = cualquiera as? String {
            self = .str(s)
        } else if let a = cualquiera as? [Any] {
            self = .arr(a.map { J(cualquiera: $0) })
        } else if let o = cualquiera as? [String: Any] {
            self = .obj(o.mapValues { J(cualquiera: $0) })
        } else {
            self = .null
        }
    }

    subscript(_ clave: String) -> J {
        if case .obj(let o) = self { return o[clave] ?? .null }
        return .null
    }

    var esNulo: Bool {
        if case .null = self { return true }
        return false
    }

    /// Texto, o nil si no hay valor o es una cadena vacía.
    var texto: String? {
        switch self {
        case .str(let s):
            let limpio = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return limpio.isEmpty ? nil : limpio
        case .num(let d):
            if d == d.rounded() && abs(d) < 1e15 { return String(Int64(d)) }
            return String(d)
        case .bool(let b):
            return b ? "true" : "false"
        default:
            return nil
        }
    }

    var t: String { texto ?? "" }

    var numero: Double? {
        switch self {
        case .num(let d): return d
        case .str(let s): return Double(s.replacingOccurrences(of: ",", with: "."))
        case .bool(let b): return b ? 1 : 0
        default: return nil
        }
    }

    var n: Double { numero ?? 0 }

    var entero: Int? { numero.map { Int($0.rounded()) } }

    var i: Int { entero ?? 0 }

    var verdadero: Bool {
        switch self {
        case .bool(let b): return b
        case .num(let d): return d != 0
        case .str(let s): return ["true", "1", "si", "sí"].contains(s.lowercased())
        default: return false
        }
    }

    var lista: [J] {
        if case .arr(let a) = self { return a }
        return []
    }
}
