import Foundation
import Observation

struct ErrorServidor: LocalizedError {
    let mensaje: String
    var sinSesion = false

    init(_ mensaje: String, sinSesion: Bool = false) {
        self.mensaje = mensaje
        self.sinSesion = sinSesion
    }

    var errorDescription: String? { mensaje }
}

/// Conexión con el backend (Express + PostgreSQL), con la misma sesión
/// que usa el panel web: usuario y contraseña, y luego un token.
@MainActor
@Observable
final class Sesion {
    private(set) var base: URL?
    private(set) var token: String?
    private(set) var usuario: String = ""
    private(set) var nombre: String = ""
    /// Sube cada vez que se guarda algo, para que las pantallas recarguen.
    private(set) var version = 0

    var conectado: Bool { token != nil && base != nil }

    private let red: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 15
        c.waitsForConnectivity = false
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: c)
    }()

    init() {
        let d = UserDefaults.standard
        if let texto = d.string(forKey: Conexion.claveServidor), let url = try? Conexion.normalizar(texto) {
            base = url
        }
        usuario = d.string(forKey: Conexion.claveUsuario) ?? ""
        token = Llavero.leer()
    }

    var direccionTexto: String { base?.absoluteString ?? "" }

    /// Prueba la dirección sin iniciar sesión.
    func probar(_ direccion: String) async throws -> URL {
        let url = try Conexion.normalizar(direccion)
        _ = try await pedir(url, "GET", "/health", cuerpo: nil, conToken: false)
        return url
    }

    func entrar(direccion: String, usuario: String, contrasena: String) async throws {
        let url = try Conexion.normalizar(direccion)
        let r = try await pedir(url, "POST", "/auth/login",
                                cuerpo: ["usuario": usuario, "password": contrasena], conToken: false)
        guard let nuevo = r["token"].texto else {
            throw ErrorServidor("El servidor no devolvió una sesión.")
        }
        base = url
        token = nuevo
        self.usuario = usuario
        nombre = r["administrador"]["nombre"].texto ?? r["usuario"]["nombre"].texto ?? usuario
        Llavero.guardar(nuevo)
        UserDefaults.standard.set(url.absoluteString, forKey: Conexion.claveServidor)
        UserDefaults.standard.set(usuario, forKey: Conexion.claveUsuario)
        version += 1
    }

    /// Lee quién está conectado; si el token venció, cierra la sesión.
    func comprobar() async {
        guard conectado else { return }
        do {
            let yo = try await get("/auth/yo")
            nombre = yo["nombre"].texto ?? yo["usuario"].texto ?? usuario
        } catch {
            // Sin red no se cierra la sesión; solo si el servidor la rechaza.
        }
    }

    func salir() async {
        if conectado {
            _ = try? await post("/auth/logout", [:])
        }
        olvidarToken()
    }

    func olvidarToken() {
        token = nil
        nombre = ""
        Llavero.borrar()
    }

    func huboCambios() { version += 1 }

    // MARK: Peticiones

    func get(_ ruta: String, _ query: [String: String?] = [:]) async throws -> J {
        guard let base else { throw ErrorServidor("Falta la dirección del servidor.", sinSesion: true) }
        var completa = ruta
        let pares = query.compactMap { k, v -> String? in
            guard let v, !v.isEmpty else { return nil }
            let valor = v.addingPercentEncoding(withAllowedCharacters: .urlQueryValorPermitido) ?? v
            return "\(k)=\(valor)"
        }.sorted()
        if !pares.isEmpty { completa += "?" + pares.joined(separator: "&") }
        return try await pedir(base, "GET", completa, cuerpo: nil, conToken: true)
    }

    func post(_ ruta: String, _ cuerpo: [String: Any], cerrarSiNoAutoriza: Bool = true) async throws -> J {
        guard let base else { throw ErrorServidor("Falta la dirección del servidor.", sinSesion: true) }
        return try await pedir(base, "POST", ruta, cuerpo: cuerpo, conToken: true, cerrarSiNoAutoriza: cerrarSiNoAutoriza)
    }

    func delete(_ ruta: String) async throws -> J {
        guard let base else { throw ErrorServidor("Falta la dirección del servidor.", sinSesion: true) }
        return try await pedir(base, "DELETE", ruta, cuerpo: nil, conToken: true)
    }

    private func pedir(_ base: URL, _ metodo: String, _ ruta: String, cuerpo: [String: Any]?,
                       conToken: Bool, cerrarSiNoAutoriza: Bool = true) async throws -> J {
        guard let url = URL(string: base.absoluteString + "/api" + ruta) else {
            throw ErrorServidor("Dirección no válida.")
        }
        var req = URLRequest(url: url)
        req.httpMethod = metodo
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if conToken, let token { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let cuerpo {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: cuerpo)
        }

        let resultado: (Data, URLResponse)
        do {
            resultado = try await red.data(for: req)
        } catch {
            throw ErrorServidor("No se pudo conectar con el servidor. Revisa que el backend esté encendido y que el iPhone esté en la misma red.")
        }
        let (datos, respuesta) = resultado
        let codigo = (respuesta as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? J.desde(datos)) ?? .null

        if codigo == 401 && conToken {
            if cerrarSiNoAutoriza { olvidarToken() }
            throw ErrorServidor(json["error"].texto ?? "Tu sesión terminó. Vuelve a entrar.", sinSesion: cerrarSiNoAutoriza)
        }
        if !(200..<300).contains(codigo) || json["ok"] == .bool(false) {
            throw ErrorServidor(json["error"].texto ?? "El servidor respondió con un error (\(codigo)).")
        }
        if case .obj(let o) = json, o["data"] != nil { return json["data"] }
        return json
    }
}

extension CharacterSet {
    static let urlQueryValorPermitido: CharacterSet = {
        var c = CharacterSet.urlQueryAllowed
        c.remove(charactersIn: "&=+?#")
        return c
    }()
}
