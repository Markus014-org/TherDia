import Foundation

/// Selectable observations placed beside the daily wellbeing trend.
enum ImpactSeries: String, CaseIterable, Identifiable, Hashable {
    case wellbeing
    case baseMedication
    case rescueMedication
    case school
    case therapy
    case outing
    case encounters
    case screenTime
    case aggression

    var id: String { rawValue }

    static var selectable: [ImpactSeries] { allCases.filter { $0 != .wellbeing } }

    var title: String {
        switch self {
        case .wellbeing: return "Tagesbefinden"
        case .baseMedication: return "Basismedikation"
        case .rescueMedication: return "Notmedikation"
        case .school: return "Schulteilnahme"
        case .therapy: return "Therapieteilnahme"
        case .outing: return "Unternehmung"
        case .encounters: return "Begegnung"
        case .screenTime: return "Bildschirmzeit"
        case .aggression: return "Aggressives Verhalten"
        }
    }

    var explanation: String {
        switch self {
        case .wellbeing: return "1 = extrem schlecht, 5 = gut"
        case .baseMedication: return "Anzahl erfasster Basis-Medikamente pro Tag; keine Dosierungsbewertung"
        case .rescueMedication: return "Anzahl erfasster Notmedikationen pro Tag"
        case .school: return "0 = nicht teilgenommen, 1 = online, 2 = Präsenz (auch bei gemischter Teilnahme)"
        case .therapy: return "0 = nicht teilgenommen, 1 = KJP, 2 = ASS"
        case .outing: return "0 = keine Unternehmung, 1 = Unternehmung"
        case .encounters: return "Anzahl erfasster Personen außerhalb der Familie"
        case .screenTime: return "0 bis 24 Stunden werden für die gemeinsame Darstellung auf 0 bis 5 skaliert"
        case .aggression: return "0 = kein aggressives Verhalten, 1 = aggressives Verhalten"
        }
    }
}

enum ImpactTrendPeriod: String, CaseIterable, Identifiable {
    case last7 = "Letzte 7 Tage"
    case last14 = "Letzte 14 Tage"
    case last30 = "Letzte 30 Tage"
    case last90 = "Letzte 90 Tage"
    case custom = "Datum wählen"

    var id: String { rawValue }

    func start(reference: Date = .now) -> Date {
        let start = Calendar.current.startOfDay(for: reference)
        let days: Int
        switch self {
        case .last7: days = 7
        case .last14: days = 14
        case .last30: days = 30
        case .last90: days = 90
        case .custom: return start
        }
        return Calendar.current.date(byAdding: .day, value: 1 - days, to: start) ?? start
    }
}

struct ImpactPoint: Identifiable {
    let date: Date
    let series: ImpactSeries
    let value: Double

    var id: String { DiaryCodec.dateKey(date) + "|" + series.rawValue }
}

enum ImpactAnalysisData {
    static func points(
        database: DiaryDatabase,
        from start: Date,
        through end: Date,
        selected: Set<ImpactSeries>
    ) -> [ImpactPoint] {
        let days = PDFReportData.selectedDays(in: database, from: start, through: end)
        let chosen = ImpactSeries.selectable.filter { selected.contains($0) }
        var result: [ImpactPoint] = []
        for day in days {
            if let raw = day.record.field(.wellbeing)?.value,
               let wellbeing = DiaryCodec.decode(Wellbeing.self, raw) {
                result.append(ImpactPoint(date: day.date, series: .wellbeing,
                                          value: Double(wellbeing.score)))
            }
            for series in chosen {
                if let value = metric(for: series, day: day) {
                    result.append(ImpactPoint(date: day.date, series: series, value: value))
                }
            }
        }
        return result.sorted {
            if $0.date != $1.date { return $0.date < $1.date }
            return $0.series.rawValue < $1.series.rawValue
        }
    }

    /// Missing answers yield nil, not zero. Event scores are *encodings*,
    /// not a second wellbeing assessment. Missing diary days are never invented.
    static func metric(for series: ImpactSeries, day: PDFReportDay) -> Double? {
        let draft = day.draft
        let record = day.record
        switch series {
        case .wellbeing:
            guard record.field(.wellbeing) != nil else { return nil }
            return Double(draft.wellbeing.score)
        case .baseMedication:
            guard record.field(.baseMedication) != nil else { return nil }
            return Double(draft.baseMedication.items.filter { !$0.name.isEmpty }.count)
        case .rescueMedication:
            guard record.field(.rescueMedication) != nil else { return nil }
            return Double(draft.rescueMedication.items.count)
        case .school:
            guard record.field(.school) != nil, draft.school.hasSchool else { return nil }
            if !draft.school.attended { return 0 }
            if draft.school.inPerson { return 2 }
            return draft.school.online ? 1 : 0
        case .therapy:
            guard record.field(.therapy) != nil, draft.therapy.scheduled else { return nil }
            if !draft.therapy.participated { return 0 }
            return draft.therapy.kind == .kjp ? 1 : 2
        case .outing:
            guard record.field(.outing) != nil else { return nil }
            return draft.outing.happened ? 1 : 0
        case .encounters:
            guard record.field(.people) != nil else { return nil }
            return Double(draft.people.count)
        case .screenTime:
            guard record.field(.screenTime) != nil,
                  let halfHours = draft.screenTime.halfHours else { return nil }
            return Double(halfHours) / 48.0 * 5.0
        case .aggression:
            guard record.field(.aggression) != nil else { return nil }
            return draft.aggression.happened ? 1 : 0
        }
    }

    static func yMaximum(for points: [ImpactPoint]) -> Double {
        max(5, ceil(points.map(\.value).max() ?? 5))
    }

    static func dayCount(database: DiaryDatabase, from start: Date, through end: Date) -> Int {
        PDFReportData.selectedDays(in: database, from: start, through: end).count
    }
}
