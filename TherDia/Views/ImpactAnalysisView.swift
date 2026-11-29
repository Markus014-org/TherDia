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
    @State private var patientName = ""
    @State private var pdfURL: URL?
    @State private var showingPreview = false
    @State private var exportError: String?
    @State private var generated = false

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
                                generated = false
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
                            generated = false
                        }
                        Spacer()
                        Button("Keine") {
                            selected.removeAll()
                            generated = false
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
                    TextField("Patient/in (optional)", text: $patientName)
                        .textFieldStyle(.roundedBorder)
                    Text("Zeitraum, Patientenangabe und Legende werden im PDF ergänzt. "
                         + "Das PDF ist nicht verschlüsselt.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button {
                        createPDF()
                    } label: {
                        Label("Graph als PDF erstellen", systemImage: "doc.richtext")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(points.isEmpty || !validDates)
                    if let pdfURL, generated {
                        Button("PDF ansehen") { showingPreview = true }
                        ShareLink(item: pdfURL) {
                            Label("PDF speichern, versenden oder drucken", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(TherDiaTheme.canvas)
        .navigationTitle("Ereignisse und Befinden")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: period) { _, _ in generated = false }
        .onChange(of: from) { _, _ in generated = false }
        .onChange(of: until) { _, _ in generated = false }
        .onChange(of: patientName) { _, _ in generated = false }
        .sheet(isPresented: $showingPreview) {
            if let pdfURL {
                NavigationStack {
                    ImpactPDFPreview(url: pdfURL)
                        .navigationTitle("Verlaufsdiagramm")
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Fertig") { showingPreview = false }
                            }
                        }
                }
            }
        }
        .alert("PDF-Export", isPresented: Binding(
            get: { exportError != nil },
            set: { if !$0 { exportError = nil } }
        )) {
            Button("OK") { exportError = nil }
        } message: {
            Text(exportError ?? "")
        }
    }

    @MainActor private func createPDF() {
        do {
            let created = try ImpactTrendPDFBuilder.create(
                points: points, selected: selected, from: start, through: end,
                patient: patientName.trimmingCharacters(in: .whitespacesAndNewlines))
            pdfURL = created
            generated = true
        } catch {
            generated = false
            exportError = error.localizedDescription
        }
    }
}

private struct ImpactPDFPreview: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.document = PDFDocument(url: url)
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        if uiView.document?.documentURL != url {
            uiView.document = PDFDocument(url: url)
        }
    }
}
