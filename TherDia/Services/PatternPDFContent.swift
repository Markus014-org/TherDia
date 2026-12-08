import Foundation

/// Shared analysis results, rendered without assumptions about clinical causation.
enum PatternPDFContent {
    static let caveat = "Nur gespeicherte Angaben; fehlende Werte zählen nicht als Nein. Befinden: 1 = extrem schlecht, 5 = gut. Mittelwerte beschreiben eine ordinale Skala. Kleine Gruppen (unter 5 Angaben) sind besonders unsicher; keine Kausalitäts-, Wirkungs- oder Therapieaussage. Keine stundenweisen Vergleiche ohne tatsächlich erfasste Bewertungszeiten."
    static func lines(for part: PDFReportPart, result r: PatternAnalysis.Result) -> [String] {
        func number(_ value: Double?) -> String {
            value?.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "de_DE"))) ?? "–"
        }
        func score(_ label: String, _ s: PatternAnalysis.Scores) -> String {
            guard s.count > 0 else { return label + ": Keine Angaben" }
            return "\(label): \(number(s.mean)) / 5 · \(s.count) Angaben · davon \(s.lowCount) mit Wert 1–2"
        }
        func changes(_ label: String, _ c: PatternAnalysis.Changes) -> String {
            guard c.count > 0 else { return label + ": Keine vollständigen Tagespaare" }
            return "\(label): \(c.count) Tagespaare · \(c.improved) verbessert · \(c.stable) gleich · \(c.worsened) verschlechtert"
        }
        func comparison(_ c: PatternAnalysis.Comparison) -> [String] {
            var rows = [score(c.firstLabel, c.first), score(c.secondLabel, c.second)]
            if let a = c.first.mean, let b = c.second.mean {
                if min(c.first.count, c.second.count) < 5 {
                    rows.append("Kleine Vergleichsgruppen: keine Richtungsaussage.")
                } else {
                    rows.append("Beobachteter Unterschied: \(number(a - b)) Punkte (erste minus zweite Gruppe).")
                }
            } else { rows.append("Für einen Vergleich fehlen Angaben in mindestens einer Gruppe.") }
            return rows
        }
        func byTitle(_ title: String) -> [String] {
            guard let item = r.comparisons.first(where: { $0.title == title }) else { return ["Keine Angaben"] }
            return comparison(item)
        }
        func following(_ yes: String, _ no: String, condition: (PatternAnalysis.Day) -> Bool?) -> [String] {
            let pair = r.changesAround(before: false, condition: condition)
            return [changes(yes, pair.0), changes(no, pair.1), "Nur benachbarte Tage mit beiden Bewertungen."]
        }
        switch part {
        case .patternOverview:
            return [score("Tagesbefinden", r.scores),
                    "Aggressives Verhalten: \(r.aggressionDays) von \(r.aggressionRecorded) Tagen mit Angaben",
                    "Notmedikation: \(r.rescueEntries.count) dokumentierte Einnahmen",
                    "Phasen mit Befinden 1–2: \(r.lowRuns.count) · längste beobachtete Folge: \(r.lowRuns.max() ?? 0) Tage",
                    changes("Befindenswechsel zwischen benachbarten Tagen", r.dailyChanges),
                    "Fehlende Tage unterbrechen eine Phase. Die Dauer innerhalb eines Tages ist unbekannt."]
        case .patternAggression: return byTitle("Aggressives Verhalten")
        case .patternAggressionBefore:
            let p = r.changesAround(before: true) { $0.aggression?.happened }
            return [changes("Tage mit aggressivem Verhalten", p.0), changes("Tage ohne aggressives Verhalten", p.1),
                    "Änderung vom Vortag zum Ereignistag; keine Aussage über den Ablauf innerhalb des Tages."]
        case .patternRescue: return byTitle("Notmedikation")
        case .patternRescueAfter:
            return [score("Bewertung danach", r.rescueAfter),
                    "Bewertung fehlt bei \(r.rescueEntries.count - r.rescueAfter.count) Einnahmen.",
                    "Je Einnahme; ohne dokumentierte Bewertungsuhrzeit, keine Aussage über Wirkstärke."]
        case .patternTiredness:
            return ["Müdigkeit: \(r.tiredness.filter { $0 }.count) Ja · \(r.tiredness.filter { !$0 }.count) Nein · \(r.rescueEntries.count - r.tiredness.count) nicht erfasst"]
        case .patternIntervals:
            let intervals = r.rescueIntervals
            let average = intervals.isEmpty ? nil : intervals.reduce(0, +) / Double(intervals.count)
            return ["Abstände zwischen dokumentierten Einnahmen: \(intervals.count) auswertbar · Ø \(number(average)) Std.",
                    "Nur lückenlos dokumentierte Tage und vollständige Einnahmezeiten. Keine Aussage zur Wirkungsdauer."]
        case .patternOutings: return byTitle("Unternehmungen")
        case .patternOutingEffect:
            return [score("Unternehmungen mit angegebenem Einfluss", r.outingEffects),
                    "\(r.outings.count) Unternehmungen insgesamt", "Erfasste Einschätzung, keine Vorher-nachher-Messung."]
        case .patternEncounters: return byTitle("Begegnungen")
        case .patternEncounterEffect:
            return [score("Begegnungstage mit angegebenem Einfluss", r.encounterEffects),
                    "\(r.encounters.count) dokumentierte Begegnungstage insgesamt", "Erfasste Einschätzung, keine Vorher-nachher-Messung."]
        case .patternSchool: return byTitle("Schultage")
        case .patternAttendance: return byTitle("Unterrichtsteilnahme")
        case .patternSchoolForm: return byTitle("Unterrichtsform")
        case .patternTherapy: return byTitle("Therapie")
        case .patternNextSchool:
            return following("Nach Unterrichtsteilnahme", "Nach Tagen ohne Unterrichtsteilnahme") { day in
                day.school.map { $0.hasSchool && $0.attended }
            }
        case .patternNextRescue:
            return following("Nach Notmedikation", "Nach Tagen ohne Notmedikation") { day in
                day.rescue.map { $0.items.contains(where: \.used) }
            }
        case .patternNextOuting:
            return following("Nach Unternehmung", "Nach Tagen ohne Unternehmung") { $0.outing?.happened }
        case .patternNextEncounter:
            return following("Nach Begegnung", "Nach Tagen ohne Begegnung") { $0.people.map { !$0.isEmpty } }
        case .patternWeekdays:
            let labels = ["Sonntag", "Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag"]
            return [2,3,4,5,6,7,1].map { score(labels[$0 - 1], r.weekdayScores($0)) }
        default: return []
        }
    }
}
