import Foundation

enum ImpactSeries: String, CaseIterable, Identifiable, Hashable {
    case wellbeing, baseMedication, rescueMedication, school, therapy
    case outing, encounters, screenTime, aggression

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
        case .encounters: return "Begegnungen"
        case .screenTime: return "Bildschirmzeit"
        case .aggression: return "Aggressives Verhalten"
        }
    }

    var explanation: String {
        switch self {
        case .wellbeing:
            return "Sinusähnlich geglättet mit kurzen Plateaus: Tageswert um 12 Uhr, bei Änderungen mittig zwischen 08 Uhr und erster Änderung; ohne Unternehmungsuhrzeit 14 Uhr"
        case .baseMedication:
            return "Referenzmenge = 2; Dosisänderung und ausdrücklich fehlende Einnahme: Übergang über 24 Std."
        case .rescueMedication:
            return "Schematische Verlaufseinheiten: 0–90 Min. Anstieg, bis Std. 20 konstant, danach 90 Min. Abfall; Einnahmen summiert"
        case .school:
            return "Balken 08–14 Uhr: 0 = keine Schule, 0,5 = Schule ohne Teilnahme, 1/1,5 = online Neben-/Hauptfach, 2/2,5 = Präsenz Neben-/Hauptfach"
        case .therapy:
            return "Balken: KJP 12–15 Uhr (0,5 geplant / 1 besucht); ASS 08–11 Uhr (1,5 geplant / 2 besucht)"
        case .outing:
            return "Einzelpunkt zur erfassten Uhrzeit; ohne Uhrzeit um 14 Uhr markiert"
        case .encounters:
            return "Balken über 3 Stunden ab eingetragener Uhrzeit; 1 Person = 1, jede weitere +0,25; ohne Uhrzeit 12–15 Uhr (Platzhalter)"
        case .screenTime:
            return "Tagesbalken 00–24 Uhr; Höhe entspricht dem Tagesgesamtwert in Stunden (1 Stunde = 1), keine tatsächliche Nutzungsuhrzeit"
        case .aggression:
            return "0 = nein, 1 = aggressives Verhalten"
        }
    }
}

enum ImpactTrendPeriod: String, CaseIterable, Identifiable {
    case last7 = "Letzte 7 Tage", last14 = "Letzte 14 Tage"
    case last30 = "Letzte 30 Tage", last90 = "Letzte 90 Tage", custom = "Datum wählen"
    var id: String { rawValue }

    func start(reference: Date = .now) -> Date {
        let start = Calendar.current.startOfDay(for: reference)
        let count: Int
        switch self {
        case .last7: count = 7
        case .last14: count = 14
        case .last30: count = 30
        case .last90: count = 90
        case .custom: return start
        }
        return Calendar.current.date(byAdding: .day, value: 1 - count, to: start) ?? start
    }
}

struct ImpactPoint: Identifiable {
    let date: Date
    let series: ImpactSeries
    let value: Double
    // Time interval means a rectangular event bar rather than a line point.
    var endDate: Date? = nil
    var id: String { "\(series.rawValue)-\(date.timeIntervalSince1970)" }
}

enum ImpactAnalysisData {
    private static let calendar = Calendar.current
    private static let daySeconds: TimeInterval = 24 * 3600

    static func points(
        database: DiaryDatabase,
        from start: Date,
        through end: Date,
        selected: Set<ImpactSeries>,
        defaultBase: MedicationList = MedicationList(),
        defaultRescue: Medication = Medication()
    ) -> [ImpactPoint] {
        let days = PDFReportData.selectedDays(in: database, from: start, through: end)
        let upper = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: end)) ?? end
        let lower = calendar.startOfDay(for: start)
        let allDays = PDFReportData.selectedDays(in: database,
            from: Date(timeIntervalSince1970: 0), through: end)
        var points: [ImpactPoint] = []
        points += wellbeingPoints(days: days, from: lower, before: upper)
        for day in days {
            for series in ImpactSeries.selectable where selected.contains(series) {
                guard ![.wellbeing, .baseMedication, .rescueMedication].contains(series),
                      let value = metric(for: series, day: day) else { continue }
                // Categories with known or requested daily windows are displayed
                // as bars; the outing remains an isolated point.
                let noon = calendar.date(byAdding: .hour, value: 12, to: day.date) ?? day.date
                if series == .outing {
                    let fallback = calendar.date(byAdding: .hour, value: 14, to: day.date) ?? day.date
                    points.append(ImpactPoint(
                        date: intakeDate(day.draft.outing.time, on: day.date) ?? fallback,
                        series: series, value: value))
                } else if let window = eventWindow(for: series, day: day) {
                    points.append(ImpactPoint(date: window.start, series: series,
                                              value: value, endDate: window.end))
                } else {
                    points.append(ImpactPoint(date: noon, series: series, value: value))
                }
            }
        }
        if selected.contains(.baseMedication) {
            points += basePoints(days: allDays, reference: defaultBase, from: lower, before: upper)
        }
        if selected.contains(.rescueMedication) {
            points += rescuePoints(days: allDays, reference: defaultRescue, from: lower, before: upper)
        }
        return points.sorted {
            if $0.date != $1.date { return $0.date < $1.date }
            return $0.series.rawValue < $1.series.rawValue
        }
    }

    /// A smoothed, sine-like curve. Wellbeing assessments remain exact anchors;
    /// half-cosine transitions between short horizontal plateaus do not overshoot.
    /// The initial assessment peaks at 12:00 on unchanged days, otherwise midway
    /// between 08:00 and the day's first recorded change.
    static func wellbeingPoints(days: [PDFReportDay], from lower: Date, before upper: Date) -> [ImpactPoint] {
        let plateau: TimeInterval = 20 * 60
        // Limit the number of Chart marks for 90-day PDF exports while
        // retaining exact event and peak timestamps independently of sampling.
        let sampleInterval: TimeInterval =
            upper.timeIntervalSince(lower) > 30 * daySeconds ? 30 * 60 : 10 * 60
        struct Anchor {
            let time: Date
            let value: Double
        }
        var anchors: [Anchor] = []
        var boundaries: [Date] = []

        for day in days {
            guard day.record.field(.wellbeing) != nil else { continue }
            let start = calendar.startOfDay(for: day.date)
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: start)
                ?? start.addingTimeInterval(daySeconds)
            let baseline = Double(day.draft.wellbeing.score)
            var changes: [Anchor] = []
            let entries = day.draft.wellbeingEntries
            // Extra wellbeing observations carry their own HH:mm timestamps.
            // Legacy single-value days keep the original historical anchor.
            for entry in entries.dropFirst() {
                if let at = intakeDate(entry.time, on: start) {
                    changes.append(Anchor(time: at, value: Double(entry.value.score)))
                }
            }
            for medication in day.draft.rescueMedication.items {
                guard let after = medication.wellbeingAfter,
                      let taken = intakeDate(medication.time, on: start),
                      let changedAt = calendar.date(byAdding: .hour, value: 2, to: taken),
                      changedAt >= start, changedAt < tomorrow else { continue }
                changes.append(Anchor(time: changedAt, value: Double(after.score)))
            }
            if day.draft.outing.happened && day.draft.outing.affectedWellbeing {
                let fallback = calendar.date(byAdding: .hour, value: 14, to: start) ?? start
                let time = intakeDate(day.draft.outing.time, on: start) ?? fallback
                changes.append(Anchor(time: time, value: Double(day.draft.outing.effect.score)))
            }
            // If two changes coincide, preserve the last explicitly entered one.
            var changedByTime: [Date: Anchor] = [:]
            for change in changes { changedByTime[change.time] = change }
            let ordered = changedByTime.values.sorted { $0.time < $1.time }
            let initialTime: Date
            if let first = ordered.first {
                let eight = calendar.date(byAdding: .hour, value: 8, to: start) ?? start
                let left = first.time > eight ? eight : start
                initialTime = left.addingTimeInterval(first.time.timeIntervalSince(left) / 2)
            } else {
                initialTime = calendar.date(byAdding: .hour, value: 12, to: start) ?? start
            }
            if let recorded = intakeDate(entries.first?.time, on: start) {
                anchors.append(Anchor(time: recorded, value: baseline))
            } else {
                anchors.append(Anchor(time: initialTime, value: baseline))
            }
            anchors += ordered
            boundaries.append(start)
            boundaries.append(tomorrow)
        }

        guard !anchors.isEmpty else { return [] }
        var distinct: [Date: Anchor] = [:]
        for anchor in anchors { distinct[anchor.time] = anchor }
        let sorted = distinct.values.sorted { $0.time < $1.time }

        // Hold each anchor flat briefly. Between consecutive anchors, use
        // y(t) = a + (b-a) * (1-cos(pi*t))/2, t from 0 to 1.
        // This reaches each anchor with zero slope and no artificial oscillation.
        func sample(at time: Date) -> Double {
            guard let first = sorted.first else { return 0 }
            if time <= first.time { return first.value }
            guard let last = sorted.last else { return first.value }
            if time >= last.time { return last.value }
            for i in 1..<sorted.count {
                let a = sorted[i - 1], b = sorted[i]
                if time > b.time { continue }
                if a.value == b.value { return a.value }
                let span = b.time.timeIntervalSince(a.time)
                let halfHold = min(plateau / 2, span / 4)
                let from = a.time.addingTimeInterval(halfHold)
                let to = b.time.addingTimeInterval(-halfHold)
                if time <= from { return a.value }
                if time >= to { return b.value }
                let fraction = time.timeIntervalSince(from) / to.timeIntervalSince(from)
                let ease = (1 - cos(.pi * fraction)) / 2
                return a.value + (b.value - a.value) * ease
            }
            return last.value
        }

        var timestamps: Set<Date> = Set(boundaries.filter { $0 >= lower && $0 < upper })
        timestamps.insert(lower)
        timestamps.insert(upper.addingTimeInterval(-1))
        for anchor in sorted {
            for time in [anchor.time.addingTimeInterval(-plateau / 2),
                         anchor.time,
                         anchor.time.addingTimeInterval(plateau / 2)]
                where time >= lower && time < upper {
                timestamps.insert(time)
            }
        }
        var tick = lower
        while tick < upper {
            timestamps.insert(tick)
            tick = tick.addingTimeInterval(sampleInterval)
        }

        return timestamps.sorted().map {
            ImpactPoint(date: $0, series: .wellbeing, value: sample(at: $0))
        }
    }

    /// The time range is a plotted interval; it does not assert that screen
    /// activity occurred at a particular hour (only a daily total is known).
    static func eventWindow(for series: ImpactSeries, day: PDFReportDay) -> (start: Date, end: Date)? {
        let start = calendar.startOfDay(for: day.date)
        func at(_ hour: Int) -> Date {
            calendar.date(byAdding: .hour, value: hour, to: start) ?? start
        }
        switch series {
        case .school:
            return (at(8), at(14))
        case .therapy:
            return day.draft.therapy.kind == .kjp ? (at(12), at(15)) : (at(8), at(11))
        case .encounters:
            let when = intakeDate(day.draft.peopleImpact.time, on: start) ?? at(12)
            return (when, when.addingTimeInterval(3 * 3600))
        case .screenTime:
            return (start, at(24))
        default: return nil
        }
    }

    static func metric(for series: ImpactSeries, day: PDFReportDay) -> Double? {
        let draft = day.draft, record = day.record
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
            guard record.field(.school) != nil else { return nil }
            if !draft.school.hasSchool { return 0 }
            if !draft.school.attended { return 0.5 }
            let main = draft.school.subjects != .others
            if draft.school.inPerson { return main ? 2.5 : 2 }
            if draft.school.online { return main ? 1.5 : 1 }
            return 0.5
        case .therapy:
            guard record.field(.therapy) != nil, draft.therapy.scheduled else { return nil }
            if draft.therapy.kind == .kjp { return draft.therapy.participated ? 1 : 0.5 }
            return draft.therapy.participated ? 2 : 1.5
        case .outing:
            guard record.field(.outing) != nil, draft.outing.happened else { return nil }
            return 1
        case .encounters:
            guard record.field(.people) != nil else { return nil }
            return draft.people.isEmpty ? 0 : 1 + Double(draft.people.count - 1) * 0.25
        case .screenTime:
            guard record.field(.screenTime) != nil,
                  let halfHours = draft.screenTime.halfHours else { return nil }
            return Double(halfHours) / 2
        case .aggression:
            guard record.field(.aggression) != nil else { return nil }
            return draft.aggression.happened ? 1 : 0
        }
    }

    /// Parse only an unambiguous number and unit. Medication names and units must agree.
    static func amount(_ quantity: String) -> (Double, String)? {
        let trimmed = quantity.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let regex = try? NSRegularExpression(pattern: #"^([0-9]+(?:[.,][0-9]+)?)\s*([a-zµμ%]+)$"#)
        let range = NSRange(trimmed.startIndex..., in: trimmed)
        guard let match = regex?.firstMatch(in: trimmed, range: range), match.numberOfRanges == 3,
              let nr = Range(match.range(at: 1), in: trimmed),
              let ur = Range(match.range(at: 2), in: trimmed),
              let value = Double(trimmed[nr].replacingOccurrences(of: ",", with: ".")),
              value > 0 else { return nil }
        return (value, String(trimmed[ur]).replacingOccurrences(of: "μ", with: "µ"))
    }

    static func relativeAmount(_ items: [Medication], reference: [Medication]) -> Double? {
        let actual = items.filter { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let base = reference.filter { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !base.isEmpty else { return actual.isEmpty ? 0 : nil }
        if actual.isEmpty { return 0 }
        // Different medications are not interchangeable. Do not equate mg and tablets.
        var total = 0.0
        for baseline in base {
            let expected = amount(baseline.quantity)
            let matching = actual.filter {
                $0.name.compare(baseline.name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
            }
            guard !matching.isEmpty else { return nil }
            if let expected {
                var sum = 0.0
                for item in matching {
                    guard let parsed = amount(item.quantity), parsed.1 == expected.1 else {
                        // A literal match is still a valid reference when units
                        // cannot be parsed (e.g. "1/2 Tablette").
                        guard matching.count == 1,
                              item.quantity.trimmingCharacters(in: .whitespacesAndNewlines)
                                == baseline.quantity.trimmingCharacters(in: .whitespacesAndNewlines)
                        else { return nil }
                        sum = expected.0
                        break
                    }
                    sum += parsed.0
                }
                total += sum / expected.0
            } else {
                guard matching.count == 1,
                      matching[0].quantity.trimmingCharacters(in: .whitespacesAndNewlines)
                        == baseline.quantity.trimmingCharacters(in: .whitespacesAndNewlines)
                else { return nil }
                total += 1
            }
        }
        for item in actual where !base.contains(where: {
            $0.name.compare(item.name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }) { return nil }
        return total / Double(base.count) * 2
    }

    private struct BaseTransition {
        let date: Date
        let value: Double
    }

    static func basePoints(days: [PDFReportDay], reference: MedicationList,
                           from lower: Date, before upper: Date) -> [ImpactPoint] {
        // A documented day with no base-medication field is explicitly treated
        // as no registered dose, but completely absent days are not filled in.
        let data = days
        guard let first = data.first else { return [] }
        let earliestDose = data.first {
            $0.record.field(.baseMedication) != nil &&
            $0.draft.baseMedication.items.contains { !$0.name.isEmpty }
        }
        let configured = reference.items.filter { !$0.name.isEmpty }
        let firstRecorded = earliestDose?.draft.baseMedication.items ?? []
        let baseline: [Medication]
        if !configured.isEmpty && data.contains(where: {
            relativeAmount($0.draft.baseMedication.items, reference: configured) != nil &&
            !$0.draft.baseMedication.items.isEmpty
        }) {
            baseline = configured
        } else {
            // If settings are missing or no longer comparable, use the first
            // actual documented medication as the value-2 reference.
            baseline = firstRecorded
        }
        let events: [BaseTransition] = data.compactMap { day in
            let value: Double?
            if day.record.field(.baseMedication) == nil {
                value = 0 // This specific diary day does not contain base medication.
            } else {
                value = relativeAmount(day.draft.baseMedication.items, reference: baseline)
            }
            guard let value else { return nil } // Incomparable medication: leave a gap.
            let afterDay = calendar.date(byAdding: .day, value: 1, to: day.date) ?? day.date
            return BaseTransition(date: afterDay, value: value)
        }
        guard let initial = events.first else { return [] }
        let initialValue = first.record.field(.baseMedication) == nil ? 0 :
            (relativeAmount(first.draft.baseMedication.items, reference: baseline) ?? initial.value)
        let initialDate = first.date
        var output: [ImpactPoint] = []
        var current = initialValue
        var last = initialDate
        for event in events where event.date < upper {
            guard event.date >= initialDate else { continue }
            if event.date > last {
                output.append(ImpactPoint(date: last, series: .baseMedication, value: current))
                output.append(ImpactPoint(date: event.date, series: .baseMedication, value: current))
            }
            let finish = event.date.addingTimeInterval(daySeconds)
            output.append(ImpactPoint(date: event.date, series: .baseMedication, value: current))
            output.append(ImpactPoint(date: finish, series: .baseMedication, value: event.value))
            current = event.value
            last = finish
        }
        if last < upper {
            output.append(ImpactPoint(date: last, series: .baseMedication, value: current))
            output.append(ImpactPoint(date: upper.addingTimeInterval(-1), series: .baseMedication,
                                      value: current))
        }
        // Include previous values at the visible time boundaries, so dose changes
        // before the selected period remain reflected in its first points.
        var byDate: [Date: ImpactPoint] = [:]
        for point in output { byDate[point.date] = point }
        let sorted = byDate.values.sorted { $0.date < $1.date }
        func interpolated(at date: Date) -> Double? {
            guard let first = sorted.first, date >= first.date else { return nil }
            guard let last = sorted.last else { return nil }
            if date >= last.date { return last.value }
            for i in 1..<sorted.count where sorted[i].date >= date {
                let prior = sorted[i - 1], next = sorted[i]
                let span = next.date.timeIntervalSince(prior.date)
                guard span > 0 else { return next.value }
                let proportion = date.timeIntervalSince(prior.date) / span
                return prior.value + proportion * (next.value - prior.value)
            }
            return nil
        }
        if let value = interpolated(at: lower) {
            byDate[lower] = ImpactPoint(date: lower, series: .baseMedication, value: value)
        }
        let final = upper.addingTimeInterval(-1)
        if let value = interpolated(at: final) {
            byDate[final] = ImpactPoint(date: final, series: .baseMedication, value: value)
        }
        return byDate.values.filter { $0.date >= lower && $0.date < upper }
            .sorted { $0.date < $1.date }
    }

    static func intakeDate(_ text: String?, on date: Date) -> Date? {
        guard let text else { return nil }
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: date)
    }

    static func rescueEffect(elapsedHours: Double) -> Double {
        if elapsedHours < 0 || elapsedHours >= 21.5 { return 0 }
        if elapsedHours < 1.5 { return elapsedHours / 1.5 }
        if elapsedHours < 20 { return 1 }
        return max(0, (21.5 - elapsedHours) / 1.5)
    }

    static func rescuePoints(days: [PDFReportDay], reference: Medication,
                             from lower: Date, before upper: Date) -> [ImpactPoint] {
        let entries = days.flatMap { day in
            day.draft.rescueMedication.items.compactMap { item -> (Date, Double)? in
                guard let time = intakeDate(item.time, on: day.date) else { return nil }
                // Only same medication with comparable units may be dose-scaled.
                // Other medications get a unit-height illustrative profile, NOT an
                // inferred equivalence of strength or pharmacological effectiveness.
                var factor = 1.0
                if item.medication.name.compare(reference.name,
                    options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame,
                   let recorded = amount(item.medication.quantity),
                   let standard = amount(reference.quantity),
                   recorded.1 == standard.1 {
                    factor = recorded.0 / standard.0
                }
                return (time, factor)
            }
        }
        guard !entries.isEmpty else { return [] }
        var dates: Set<Date> = [lower, upper.addingTimeInterval(-1)]
        for (time, _) in entries {
            for elapsed in [0.0, 1.5, 20.0, 21.5] {
                let t = time.addingTimeInterval(elapsed * 3600)
                if t >= lower && t < upper { dates.insert(t) }
            }
        }
        return dates.sorted().map { at in
            let sum = entries.reduce(0.0) { partial, entry in
                partial + entry.1 * rescueEffect(elapsedHours: at.timeIntervalSince(entry.0) / 3600)
            }
            return ImpactPoint(date: at, series: .rescueMedication, value: sum)
        }
    }

    static func yMaximum(for points: [ImpactPoint]) -> Double {
        max(5, ceil(points.map(\.value).max() ?? 5))
    }

    static func dayCount(database: DiaryDatabase, from start: Date, through end: Date) -> Int {
        PDFReportData.selectedDays(in: database, from: start, through: end).count
    }
}
