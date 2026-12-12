import SwiftUI

/// Resumen del día, con los mismos números que el inicio del panel.
struct InicioServidorView: View {
    @Environment(Sesion.self) private var sesion
    @State private var datos: J?
    @State private var error: String?

    private let columnas = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        NavigationStack {
            ScrollView {
                if let d = datos {
                    contenido(d)
                } else if error == nil {
                    ProgressView().padding(.top, 80)
                }
                AvisoCarga(error: error) { Task { await cargar() } }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Inicio")
            .refreshable { await cargar() }
            .task(id: sesion.version) { await cargar() }
        }
    }

    @ViewBuilder
    private func contenido(_ d: J) -> some View {
        let v = d["vencimientos"]["clientes"]
        let vc = d["vencimientos"]["cuentas"]
        let f = d["finanzas"]
        let t = d["totales"]
        let o = d["ocupacion"]

        VStack(alignment: .leading, spacing: 18) {
            Text("Datos al \(FechaS.larga(d["fecha_referencia"].texto))")
                .font(.footnote).foregroundStyle(.secondary)

            seccion("Cobros de clientes") {
                CifraS(titulo: "Vencen hoy", valor: "\(v["vencen_hoy"].i)", color: v["vencen_hoy"].i > 0 ? .orange : .primary)
                CifraS(titulo: "Vencen mañana", valor: "\(v["vencen_manana"].i)")
                CifraS(titulo: "Próximos 7 días", valor: "\(v["proximos_7_dias"].i)")
                CifraS(titulo: "Vencidos", valor: "\(v["vencidos"].i)", color: v["vencidos"].i > 0 ? .red : .primary)
                CifraS(titulo: "Suspendidos", valor: "\(v["suspendidos"].i)")
                CifraS(titulo: "Sin fecha", valor: "\(v["pendientes"].i)")
            }

            seccion("Pagos de cuentas") {
                CifraS(titulo: "Vencen hoy", valor: "\(vc["vencen_hoy"].i)", color: vc["vencen_hoy"].i > 0 ? .orange : .primary)
                CifraS(titulo: "En 7 días", valor: "\(vc["por_vencer_7_dias"].i)")
                CifraS(titulo: "Vencidas", valor: "\(vc["vencidas"].i)", color: vc["vencidas"].i > 0 ? .red : .primary)
            }

            seccion("Este mes") {
                CifraS(titulo: "Ingresos", valor: DineroS.bs(f["ingresos_mes"].n))
                CifraS(titulo: "Gasto en cuentas", valor: DineroS.bs(f["gastos_cuentas_mes"].n))
                CifraS(titulo: "Ganancia", valor: DineroS.bs(f["ganancia_mes"].n),
                       color: f["ganancia_mes"].n < 0 ? .red : .green)
                CifraS(titulo: "Renovaciones", valor: "\(f["renovaciones_mes"].i)")
            }

            seccion("Ocupación") {
                CifraS(titulo: "Cupos ocupados", valor: "\(o["cupos_ocupados"].i) de \(o["capacidad_total"].i)")
                CifraS(titulo: "Cupos libres", valor: "\(o["cupos_libres"].i)")
                CifraS(titulo: "Cuentas activas", valor: "\(t["cuentas_activas"].i) de \(t["cuentas"].i)")
                CifraS(titulo: "Clientes con servicio", valor: "\(t["clientes_con_servicio_vigente"].i) de \(t["clientes"].i)")
            }

            let plataformas = d["por_plataforma"].lista
            if !plataformas.isEmpty {
                Text("Por plataforma").font(.headline)
                VStack(spacing: 0) {
                    ForEach(Array(plataformas.enumerated()), id: \.offset) { i, p in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(p["plataforma"].t).font(.body.weight(.medium))
                                Text("\(p["cuentas"].i) cuentas · \(p["perfiles"].i) perfiles")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing) {
                                Text("\(p["clientes_vigentes"].i) al día").font(.callout)
                                if p["clientes_vencidos"].i > 0 {
                                    Text("\(p["clientes_vencidos"].i) vencidos").font(.caption).foregroundStyle(.red)
                                }
                            }
                        }
                        .padding(12)
                        if i < plataformas.count - 1 { Divider().padding(.leading, 12) }
                    }
                }
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding()
    }

    private func seccion<C: View>(_ titulo: String, @ViewBuilder _ contenido: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(titulo).font(.headline)
            LazyVGrid(columns: columnas, spacing: 10) { contenido() }
        }
    }

    private func cargar() async {
        do {
            datos = try await sesion.get("/estadisticas")
            error = nil
        } catch let e as ErrorServidor where e.sinSesion {
            // La pantalla de entrada aparece sola.
        } catch {
            self.error = error.localizedDescription
        }
    }
}
