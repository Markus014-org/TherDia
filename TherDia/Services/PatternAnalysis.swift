import Foundation

/// Descriptive, local-only evaluation of explicitly saved fields.
/// Never uses chart interpolation, revision timestamps, or default drafts as observations.
enum PatternAnalysis {
    struct Scores {
        let values: [Int]
        var count: Int { values.count }
        var mean: Double? {
            guard !values.isEmpty else { return nil }
            return Double(values.reduce(0, +)) / Double(count)
        }
        var lowCount: Int { values.filter { $0 <= 2 }.count }
    }

    struct Comparison {
        let title: String
        let firstLabel: String
        let secondLabel: String
        let first: Scores
        let second: Scores
    }

    struct Day {
        let date: Date
        let wellbeing: Wellbeing?
        let aggression: AggressiveBehavior?
        let rescue: RescueMedicationList?
        let school: School?
        let therapy: Therapy?
        let outing: Outing?
        let people: [String]?
        let peopleImpact: PeopleImpact?

        init(_ day: PDFReportDay) {
            date = day.date
            func read<T: Decodable>(_ type: T.Type, _ field: DiaryField) -> T? {
                DiaryCodec.decode(type, day.record.field(field)?.value)
            }
            wellbeing = read(Wellbeing.self, .wellbeing)
            aggression = read(AggressiveBehavior.self, .aggression)
            rescue = read(RescueMedicationList.self, .rescueMedication)
            school = read(School.self, .school)
            therapy = read(Therapy.self, .therapy)
            outing = read(Outing.self, .outing)
            people = read([String].self, .people)
            peopleImpact = read(PeopleImpact.self, .peopleImpact)
        }
        var score: Int? { wellbeing?.score }
    }

    struct Changes {
        let values: [Int]
        var count: Int { values.count }
        var improved: Int { values.filter { $0 > 0 }.count }
        var stable: Int { values.filter { $0 == 0 }.count }
        var worsened: Int { values.filter { $0 < 0 }.count }
    }

    struct Result {
        let days: [Day]
        let calendar: Calendar
        var scores: Scores { Scores(values: days.compactMap(\.score)) }
        var rescueEntries: [RescueMedication] {
            days.flatMap { $0.rescue?.items.filter(\.used) ?? [] }
        }
        var tiredness: [Bool] { rescueEntries.compactMap(\.tirednessAfter) }
        var rescueAfter: Scores { Scores(values: rescueEntries.compactMap { $0.wellbeingAfter?.score }) }
        var outings: [Outing] { days.compactMap(\.outing).filter(\.happened) }
        var outingEffects: Scores {
            Scores(values: outings.filter(\.affectedWellbeing).map { $0.effect.score })
        }
        var encounters: [Day] { days.filter { !($0.people ?? []).isEmpty } }
        var encounterEffects: Scores {
            Scores(values: encounters.compactMap(\.peopleImpact).filter(\.affectedWellbeing).map { $0.effect.score })
        }
        var aggressionDays: Int { days.filter { $0.aggression?.happened == true }.count }
        var aggressionRecorded: Int { days.filter { $0.aggression != nil }.count }

        private func compare(_ title: String, _ a: String, _ b: String,
                             classify: (Day) -> Bool?) -> Comparison {
            let yes = days.filter { classify($0) == true }.compactMap(\.score)
            let no = days.filter { classify($0) == false }.compactMap(\.score)
            return Comparison(title: title, firstLabel: a, secondLabel: b,
                              first: Scores(values: yes), second: Scores(values: no))
        }

        var comparisons: [Comparison] {
            [
                compare("Aggressives Verhalten", "Mit Verhalten", "Ohne Verhalten") { $0.aggression?.happened },
                compare("Notmedikation", "Mit Einnahme", "Ohne Einnahme") { $0.rescue.map { $0.items.contains(where: \.used) } },
                compare("Unternehmungen", "Mit Unternehmung", "Ohne Unternehmung") { $0.outing?.happened },
                compare("Begegnungen", "Mit Begegnung", "Ohne Begegnung") { $0.people.map { !$0.isEmpty } },
                compare("Schultage", "Schule vorgesehen", "Schulfrei") { $0.school?.hasSchool },
                compare("Unterrichtsteilnahme", "Teilgenommen", "Nicht teilgenommen") { day in
                    guard let school = day.school, school.hasSchool else { return nil }
                    return school.attended
                },
                compare("Unterrichtsform", "Nur Präsenz", "Nur online") { day in
                    guard let school = day.school, school.hasSchool, school.attended,
                          school.online != school.inPerson else { return nil }
                    return school.inPerson
                },
                compare("Therapie", "Teilgenommen", "Keine Therapie geplant") { day in
                    guard let therapy = day.therapy else { return nil }
                    if !therapy.scheduled { return false }
                    return therapy.participated ? true : nil
                }
            ]
        }

        /// Only truly consecutive calendar days are compared; gaps never bridged.
        var adjacent: [(Day, Day)] {
            Array(zip(days, days.dropFirst())).filter {
                calendar.dateComponents([.day], from: $0.0.date, to: $0.1.date).day == 1
            }
        }

        var dailyChanges: Changes {
            Changes(values: adjacent.compactMap { a, b in
                guard let x = a.score, let y = b.score else { return nil }
                return y - x
            })
        }

        func changesAround(before: Bool, condition: (Day) -> Bool?) -> (Changes, Changes) {
            var yes: [Int] = []
            var no: [Int] = []
            for (a, b) in adjacent {
                guard let x = a.score, let y = b.score,
                      let event = condition(before ? b : a) else { continue }
                if event { yes.append(y - x) } else { no.append(y - x) }
            }
            return (Changes(values: yes), Changes(values: no))
        }

        var lowRuns: [Int] {
            var runs: [Int] = []
            var length = 0
            var previous: Date?
            for day in days {
                let consecutive = previous.map {
                    calendar.dateComponents([.day], from: $0, to: day.date).day == 1
                } ?? false
                if length > 0 && (!consecutive || day.score.map { $0 > 2 } != false) {
                    runs.append(length)
                    length = 0
                }
                if let score = day.score, score <= 2 { length += 1 }
                previous = day.date
            }
            if length > 0 { runs.append(length) }
            return runs
        }

        func weekdayScores(_ weekday: Int) -> Scores {
            Scores(values: days.filter { calendar.component(.weekday, from: $0.date) == weekday }.compactMap(\.score))
        }

        /// Exact recorded times only. Unknown day/untimed dose breaks the chain.
        /// Not medication-free duration: simply intervals between documented intakes.
        var rescueIntervals: [Double] {
            var previousDay: Date?
            var previousIntake: Date?
            var intervals: [Double] = []
            for day in days {
                if let prior = previousDay,
                   calendar.dateComponents([.day], from: prior, to: day.date).day != 1 {
                    previousIntake = nil
                }
                previousDay = day.date
                guard let rescue = day.rescue else { previousIntake = nil; continue }
                let entries = rescue.items.filter(\.used)
                let times = entries.compactMap { item -> Date? in
                    guard let text = item.time else { return nil }
                    let parts = text.split(separator: ":", omittingEmptySubsequences: false)
                    guard parts.count == 2, parts[0].count == 2, parts[1].count == 2,
                          let h = Int(parts[0]), let m = Int(parts[1]),
                          (0...23).contains(h), (0...59).contains(m) else { return nil }
                    let midnight = calendar.startOfDay(for: day.date)
                    guard let time = calendar.date(bySettingHour: h, minute: m, second: 0,
                        of: midnight, matchingPolicy: .strict),
                        calendar.isDate(time, inSameDayAs: midnight) else { return nil }
                    return time
                }.sorted()
                guard times.count == entries.count else { previousIntake = nil; continue }
                for time in times {
                    if let prior = previousIntake { intervals.append(time.timeIntervalSince(prior) / 3600) }
                    previousIntake = time
                }
            }
            return intervals
        }
    }

    static func analyze(database: DiaryDatabase, from start: Date, through end: Date) -> Result {
        let days = PDFReportData.selectedDays(in: database, from: start, through: end).map(Day.init)
        return Result(days: days, calendar: .current)
    }
}
