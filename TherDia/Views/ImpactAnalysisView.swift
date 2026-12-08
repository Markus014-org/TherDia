import SwiftUI
import PDFKit

/// An analysis independent of the normal report filters.
struct ImpactAnalysisView: View {
    let database: DiaryDatabase
    let defaultBase: MedicationList
    let defaultRescue: Medication
    @State private var period: ImpactTrendPeriod = .last30
    @State private var from = Calendar.current.date(byAdding: .day, value: -29, to: .now) ?? .now
    @State private var until = Date()
    @State private var selected: Set<ImpactSeries> = [.rescueMedication, .school]
    @State private var showSharedPDF = false

    private var start: Date { period == .custom ? from : period.start() }
    private var end: Date { period == .custom ? until : .now }
    private var validDates: Bool {
        Calendar.current.startOfDay(for: start) <= Calendar.current.startOfDay(for: end)
    }
    private var points: [ImpactPoint] {
        guard validDates else { return [] }
        return ImpactAnalysisData.points(database: database, from: start, through: end,
            selected: selected, defaultBase: defaultBase, defaultRescue: defaultRescue)
    }
    private var documentedDays: Int {
        guard validDates else { return 0 }
        return ImpactAnalysisData.dayCount(database: database, from: start, through: end)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                SectionCard("Zeitraum", subtitle: "Unabhängig von den anderen Berichtsfiltern") {
                    Picker("Auswertung für", selection: $period) {
                        ForEach(ImpactTrendPeriod.allCases) { choice in
                            Text(choice.rawValue).tag(choice)
                        }
                    }
                    .pickerStyle(.menu)
                    if period == .custom {
                        DatePicker("Von", selection: $from, displayedComponents: .date)
                        DatePicker("Bis", selection: $until, displayedComponents: .date)
                    }
                    if !validDates {
                        Text("Das Anfangsdatum muss vor dem Enddatum liegen.")
                            .foregroundStyle(.red)
                    }
                    Text("\(documentedDays) dokumentierte Tage")
                        .font(.footnote).foregroundStyle(.secondary)
                }

                SectionCard("Ereignisse auswählen", subtitle: "Das Tagesbefinden bleibt immer sichtbar. Mehrfachauswahl ist möglich.") {
                    ForEach(ImpactSeries.selectable) { series in
                        Toggle(isOn: Binding(
                            get: { selected.contains(series) },
                            set: { enabled in
                                if enabled { selected.insert(series) }
                                else { selected.remove(series) }

                            }
                        )) {
                            HStack(spacing: 8) {
                                Circle().fill(ImpactTrendPalette.color(for: series))
                                    .frame(width: 11, height: 11)
                                Text(series.title)
                            }
                        }
                    }
                    HStack {
                        Button("Alle") {
                            selected = Set(ImpactSeries.selectable)

                        }
                        Spacer()
                        Button("Keine") {
                            selected.removeAll()

                        }
                    }
                    .font(.subheadline)
                }

                SectionCard("Verlauf im Vergleich", subtitle: "Zeitachse: Tage · Kennwertachse: siehe Legende") {
                    if points.isEmpty {
                        ContentUnavailableView("Keine passenden Angaben", systemImage: "chart.xyaxis.line",
                            description: Text("Zeitraum oder Auswahl anpassen."))
                    } else {
                        ScrollView(.horizontal) {
                            ImpactTrendChart(points: points, startDate: start, endDate: end)
                                .frame(width: max(340, CGFloat(max(7, documentedDays)) * 12))
                        }
                        ImpactLegend(selected: selected)
                        Text("Medikamentenkurven sind schematische Rechenmodelle, keine medizinisch belegten Wirkverläufe. "
                             + "Ohne Einnahmeuhrzeit kann keine Notmedikationskurve berechnet werden. "
                             + "Für unterschiedliche Medikamente ist keine klinische Wirkstärke vergleichbar. "
                             + "Unternehmungen haben derzeit keine Uhrzeit und werden am Tagesende markiert.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                SectionCard("Diagramm als PDF") {
                    Text("Das Verlaufsdiagramm kann mit weiteren Berichtsteilen und Musteranalysen kombiniert werden. Die zuletzt getroffene PDF-Auswahl wird vorgeschlagen.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button { showSharedPDF = true } label: {
                        Label("PDF zusammenstellen", systemImage: "doc.richtext")
                            .frame(maxWidth: .infinity)
                    }.buttonStyle(.borderedProminent)
                    .disabled(points.isEmpty || !validDates)
                }
            }
            .padding(16)
        }
        .background(TherDiaTheme.canvas)
        .navigationTitle("Ereignisse und Befinden")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showSharedPDF) {
            PDFReportExportView(database: database, defaultBase: defaultBase, defaultRescue: defaultRescue,
                initialStart: start, initialEnd: end, suggestedParts: [.impactTrend], suggestedSeries: selected)
        }
    }
}
