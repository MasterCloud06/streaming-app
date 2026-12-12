import Foundation
import Security

/// Cómo trabaja la app: con los datos guardados en el iPhone, o con el backend.
enum ModoApp: String {
    case local
    case servidor
}

/// Direcciones y preferencias de la conexión con el backend.
enum Conexion {
    static let claveModo = "modoApp"
    static let claveServidor = "servidorURL"
    static let clavePanel = "panelURL"
    static let claveUsuario = "servidorUsuario"

    /// Convierte lo que escribió la persona en una dirección válida.
    /// Acepta "192.168.1.10:3000" (agrega http://). Solo permite http sin
    /// cifrar dentro de la red de la casa; en internet exige https.
    static func normalizar(_ texto: String) throws -> URL {
        var limpio = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        while limpio.hasSuffix("/") { limpio.removeLast() }
        if limpio.isEmpty { throw ErrorServidor("Escribe la dirección del servidor.") }
        if !limpio.lowercased().hasPrefix("http://") && !limpio.lowercased().hasPrefix("https://") {
            limpio = "http://" + limpio
        }
        guard let url = URL(string: limpio),
              let esquema = url.scheme?.lowercased(),
              let host = url.host, !host.isEmpty else {
            throw ErrorServidor("La dirección no es válida. Ejemplo: 192.168.1.10:3000")
        }
        if esquema == "http" && !esLocal(host) {
            throw ErrorServidor("Fuera de tu red usa una dirección https://. Con http solo se permite la red de tu casa (por ejemplo 192.168.1.10:3000).")
        }
        if esquema != "http" && esquema != "https" {
            throw ErrorServidor("La dirección debe empezar con http:// o https://")
        }
        return url
    }

    /// Direcciones de la red local: localhost, nombres .local e IP privadas
    /// (incluye 100.64.0.0/10, que usan redes privadas como Tailscale).
    static func esLocal(_ host: String) -> Bool {
        let h = host.lowercased()
        if h == "localhost" || h.hasSuffix(".local") || !h.contains(".") { return true }
        let partes = h.split(separator: ".").compactMap { Int($0) }
        guard partes.count == 4, partes.allSatisfy({ (0...255).contains($0) }) else { return false }
        switch (partes[0], partes[1]) {
        case (10, _), (127, _): return true
        case (192, 168), (169, 254): return true
        case (172, let b) where (16...31).contains(b): return true
        case (100, let b) where (64...127).contains(b): return true
        default: return false
        }
    }
}

/// Guarda la sesión en el llavero del iPhone, no en archivos.
enum Llavero {
    private static let servicio = "com.mastercloud06.cuentasstreaming.sesion"
    private static let cuenta = "token"

    static func guardar(_ valor: String) {
        borrar()
        let datos = Data(valor.utf8)
        let consulta: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: servicio,
            kSecAttrAccount as String: cuenta,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: datos,
        ]
        SecItemAdd(consulta as CFDictionary, nil)
    }

    static func leer() -> String? {
        let consulta: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: servicio,
            kSecAttrAccount as String: cuenta,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var resultado: AnyObject?
        guard SecItemCopyMatching(consulta as CFDictionary, &resultado) == errSecSuccess,
              let datos = resultado as? Data else { return nil }
        return String(data: datos, encoding: .utf8)
    }

    static func borrar() {
        let consulta: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: servicio,
            kSecAttrAccount as String: cuenta,
        ]
        SecItemDelete(consulta as CFDictionary)
    }
}
