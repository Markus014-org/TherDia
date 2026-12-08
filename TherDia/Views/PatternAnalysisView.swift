import SwiftUI

struct PatternAnalysisView: View {
    let database: DiaryDatabase
    let defaultBase: MedicationList
    let defaultRescue: Medication
    @State private var showPDFExport = false
    @State private var period: PDFReportRange = .month
    @State private var from = Calendar.current.date(byAdding: .day, value: -29, to: .now) ?? .now
    @State private var until = Date()

    private var start: Date { period == .custom ? from : period.start }
    private var end: Date { period == .custom ? until : .now }
    private var valid: Bool { Calendar.current.startOfDay(for: start) <= Calendar.current.startOfDay(for: end) }
    private func number(_ value: Double?) -> String {
        guard let value else { return "–" }
        return value.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "de_DE")))
    }
    private func scoreLine(_ label: String, _ scores: PatternAnalysis.Scores) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                Spacer(minLength: 8)
                Text(scores.count == 0 ? "Keine Angaben" : "\(number(scores.mean)) / 5")
                    .font(.subheadline.monospacedDigit().bold())
            }
            if scores.count > 0 {
                Text("\(scores.count) Angaben · davon \(scores.lowCount) mit Wert 1–2")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func changesLine(_ label: String, _ changes: PatternAnalysis.Changes) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.subheadline.bold())
            if changes.count == 0 { Text("Keine vollständigen Tagespaare").font(.caption).foregroundStyle(.secondary) }
            else {
                Text("\(changes.count) Tagespaare: \(changes.improved) verbessert · \(changes.stable) gleich · \(changes.worsened) verschlechtert")
                    .font(.subheadline)
            }
        }
    }

    private func comparisonCard(_ item: PatternAnalysis.Comparison) -> some View {
        SectionCard(item.title, subtitle: "Tagesbefinden im Gruppenvergleich") {
            scoreLine(item.firstLabel, item.first)
            Divider()
            scoreLine(item.secondLabel, item.second)
            if let a = item.first.mean, let b = item.second.mean {
                if min(item.first.count, item.second.count) < 5 {
                    Text("Kleine Vergleichsgruppen (unter 5 Angaben): keine Richtungsaussage.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Beobachteter Unterschied: \(number(a - b)) Punkte (erste minus zweite Gruppe).")
                        .font(.footnote)
                }
            } else {
                Text("Für einen Vergleich fehlen Angaben in mindestens einer Gruppe.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                SectionCard("Zeitraum", subtitle: "Unabhängig von den übrigen Berichtsfiltern") {
                    Picker("Auswertung für", selection: $period) {
                        ForEach(PDFReportRange.allCases) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.menu)
                    if period == .custom {
                        DatePicker("Von", selection: $from, displayedComponents: .date)
                        DatePicker("Bis", selection: $until, displayedComponents: .date)
                    }
                    if !valid { Text("Das Anfangsdatum muss vor dem Enddatum liegen.").foregroundStyle(.red) }
                }
                SectionCard("So liest du diese Auswertung") {
                    Text("Nur gespeicherte Tagebuchangaben, keine geglätteten Kurven oder angenommenen Uhrzeiten. Befinden: 1 = extrem schlecht, 5 = gut. Fehlende Angaben zählen nicht als Nein. Mittelwerte sind beschreibende Kennzahlen einer ordinalen Skala.")
                    Text("Zusammenhänge sind keine Ursachen oder Wirkungsnachweise. Auch umgekehrte Zusammenhänge und andere Einflüsse sind möglich. Keine Therapie- oder Dosierungsempfehlung.")
                    Text("Gruppen unter 5 Angaben sind besonders unsicher; auch größere Gruppen sind kein statistischer Nachweis.")
                }.font(.footnote)
                if valid {
                    let result = PatternAnalysis.analyze(database: database, from: start, through: end)
                    if result.days.isEmpty {
                        ContentUnavailableView("Keine Einträge", systemImage: "chart.bar.xaxis",
                            description: Text("Wähle einen Zeitraum mit Tagebucheinträgen."))
                    } else {
                        SectionCard("PDF-Bericht zusammenstellen") {
                            Button { showPDFExport = true } label: {
                                Label("PDF-Export öffnen", systemImage: "doc.richtext")
                            }.buttonStyle(.borderedProminent)
                            Text("Musteranalysen und weitere Berichtsteile einzeln auswählen.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        sections(result)
                    }
                }
            }.padding(16)
        }
        .background(TherDiaTheme.canvas)
        .navigationTitle("Zusammenhänge und Muster")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPDFExport) {
            PDFReportExportView(database: database, defaultBase: defaultBase, defaultRescue: defaultRescue,
                initialStart: start, initialEnd: end, suggestedParts: Set(PDFReportPart.patternParts))
        }
    }

    @ViewBuilder private func sections(_ r: PatternAnalysis.Result) -> some View {
        SectionCard("Überblick", subtitle: "\(r.days.count) dokumentierte Tage") {
            scoreLine("Tagesbefinden", r.scores)
            Text("Aggressives Verhalten: \(r.aggressionDays) von \(r.aggressionRecorded) Tagen mit Angaben")
            Text("Notmedikation: \(r.rescueEntries.count) dokumentierte Einnahmen")
            Text("Phasen mit Befinden 1–2: \(r.lowRuns.count) · längste beobachtete Folge: \(r.lowRuns.max() ?? 0) Tage")
            changesLine("Befindenswechsel zwischen benachbarten Tagen", r.dailyChanges)
            Text("Fehlende Tage unterbrechen eine Phase. Die Dauer innerhalb eines Tages ist unbekannt.")
                .font(.caption).foregroundStyle(.secondary)
        }
        SectionCard("Aggressives Verhalten · Vortag", subtitle: "Änderung vom Vortag zum Ereignistag, keine Aussage zum Ablauf innerhalb des Tages") {
            let pair = r.changesAround(before: true) { $0.aggression?.happened }
            changesLine("Tage mit aggressivem Verhalten", pair.0)
            Divider()
            changesLine("Tage ohne aggressives Verhalten", pair.1)
        }
        SectionCard("Notmedikation · dokumentierte Angaben", subtitle: "Je Einnahme, unabhängig von Präparat und Dosis; keine Aussage über Wirkstärke") {
            scoreLine("Bewertung danach", r.rescueAfter)
            Text("Bewertung fehlt bei \(r.rescueEntries.count - r.rescueAfter.count) Einnahmen.")
                .font(.caption).foregroundStyle(.secondary)
            Text("Müdigkeit: \(r.tiredness.filter { $0 }.count) Ja · \(r.tiredness.filter { !$0 }.count) Nein · \(r.rescueEntries.count - r.tiredness.count) nicht erfasst")
            let intervals = r.rescueIntervals
            let average = intervals.isEmpty ? nil : intervals.reduce(0, +) / Double(intervals.count)
            Text("Abstände zwischen dokumentierten Einnahmen: \(intervals.count) auswertbar · Ø \(number(average)) Std.")
            Text("Nur lückenlos dokumentierte Tage und vollständige Einnahmezeiten. Kein Rückschluss auf tatsächliche Wirkungsdauer.")
                .font(.caption).foregroundStyle(.secondary)
        }
        SectionCard("Unternehmungen und Begegnungen · Einschätzung", subtitle: "Explizit erfasste Einflussbewertungen, nicht Vorher-nachher-Messungen") {
            scoreLine("Unternehmungen mit angegebenem Einfluss", r.outingEffects)
            Text("\(r.outings.count) Unternehmungen insgesamt")
                .font(.caption).foregroundStyle(.secondary)
            Divider()
            scoreLine("Begegnungstage mit angegebenem Einfluss", r.encounterEffects)
            Text("\(r.encounters.count) dokumentierte Begegnungstage insgesamt")
                .font(.caption).foregroundStyle(.secondary)
        }
        ForEach(r.comparisons, id: \.title) { comparisonCard($0) }
        SectionCard("Befinden am Folgetag", subtitle: "Nur benachbarte Tage mit beiden Befindensbewertungen") {
            let school = r.changesAround(before: false) { day in
                day.school.map { $0.hasSchool && $0.attended }
            }
            let rescue = r.changesAround(before: false) { day in day.rescue.map { $0.items.contains(where: \.used) } }
            let outing = r.changesAround(before: false) { $0.outing?.happened }
            let people = r.changesAround(before: false) { $0.people.map { !$0.isEmpty } }
            changesLine("Nach Unterrichtsteilnahme", school.0)
            changesLine("Nach Tagen ohne Unterrichtsteilnahme", school.1)
            Divider()
            changesLine("Nach Notmedikation", rescue.0)
            changesLine("Nach Tagen ohne Notmedikation", rescue.1)
            Divider()
            changesLine("Nach Unternehmung", outing.0)
            changesLine("Nach Tagen ohne Unternehmung", outing.1)
            Divider()
            changesLine("Nach Begegnung", people.0)
            changesLine("Nach Tagen ohne Begegnung", people.1)
        }
        SectionCard("Wochentage", subtitle: "Durchschnittliches Befinden und Anzahl der Angaben") {
            ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { weekday in
                let labels = ["Sonntag", "Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag"]
                scoreLine(labels[weekday - 1], r.weekdayScores(weekday))
            }
        }
        SectionCard("Derzeit nicht auswertbar") {
            Text("Befinden 1, 2, 4 oder 8 Stunden nach Einnahme, Befinden unmittelbar vor und nach Ereignissen, genaue Krisendauer sowie Geschwindigkeit innerhalb eines Tages: Dafür fehlen zeitgestempelte Befindensmessungen bzw. Ereigniszeiten. Die nach einer Einnahme oder Unternehmung erfassten Einschätzungen haben keine dokumentierte Bewertungsuhrzeit.")
                .font(.footnote)
        }
    }
}
