import SwiftUI

/// Historial de cobros a clientes y pagos de cuentas, por fechas.
struct PagosServidorView: View {
    @Environment(Sesion.self) private var sesion

    @State private var deCuentas = false
    @State private var desde: Date = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = FechaS.zona
        return cal.date(from: cal.dateComponents([.year, .month], from: .now)) ?? .now
    }()
    @State private var hasta = Date.now
    @State private var pagos: [PagoS] = []
    @State private var total: Double = 0
    @State private var cargando = false
    @State private var error: String?

    var body: some View {
        List {
            Section {
                Picker("Ver", selection: $deCuentas) {
                    Text("Cobros a clientes").tag(false)
                    Text("Pagos de cuentas").tag(true)
                }
                .pickerStyle(.segmented)
                DatePicker("Desde", selection: $desde, displayedComponents: .date)
                DatePicker("Hasta", selection: $hasta, displayedComponents: .date)
                LabeledContent("Total", value: DineroS.bs(total))
                    .font(.headline)
            }
            Section("\(pagos.count) pago\(pagos.count == 1 ? "" : "s")") {
                ForEach(pagos) { FilaPagoS(pago: $0) }
            }
        }
        .overlay {
            if cargando && pagos.isEmpty && error == nil {
                ProgressView()
            } else {
                AvisoCarga(error: error, vacio: nil) { Task { await cargar() } }
            }
        }
        .navigationTitle("Pagos")
        .refreshable { await cargar() }
        .task(id: "\(deCuentas)-\(FechaS.texto(desde))-\(FechaS.texto(hasta))-\(sesion.version)") { await cargar() }
    }

    private func cargar() async {
        cargando = true
        defer { cargando = false }
        do {
            let ruta = deCuentas ? "/pagos/cuentas" : "/pagos/clientes"
            let d = try await sesion.get(ruta, ["desde": FechaS.texto(desde), "hasta": FechaS.texto(hasta)])
            pagos = d["pagos"].lista.map { PagoS($0, deCuenta: deCuentas) }
            total = d["total"].n
            error = nil
        } catch let e as ErrorServidor where e.sinSesion {
        } catch {
            self.error = error.localizedDescription
        }
    }
}
