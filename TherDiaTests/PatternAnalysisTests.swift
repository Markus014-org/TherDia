import XCTest
@testable import TherDia

final class PatternAnalysisTests: XCTestCase {
    private func field<T: Encodable>(_ value: T) throws -> FieldRevision {
        FieldRevision(value: try DiaryCodec.encode(value), timestamp: Date(), deviceID: "test", changeID: "test")
    }

    func testMissingFieldsAndGapsDoNotBecomeNegativeObservations() throws {
        var yes = AggressiveBehavior()
        yes.happened = true
        let db = DiaryDatabase(days: [
            "2026-11-09": DayRecord(fields: ["wellbeing": try field(Wellbeing.bad), "aggression": try field(yes)]),
            "2026-11-10": DayRecord(fields: ["wellbeing": try field(Wellbeing.veryBad)]),
            "2026-11-12": DayRecord(fields: ["wellbeing": try field(Wellbeing.bad), "aggression": try field(AggressiveBehavior())]),
            "2026-11-13": DayRecord(fields: ["aggression": try field(AggressiveBehavior())])
        ])
        let result = PatternAnalysis.analyze(database: db, from: try XCTUnwrap(DiaryCodec.date(from: "2026-11-09")),
            through: try XCTUnwrap(DiaryCodec.date(from: "2026-11-13")))
        XCTAssertEqual(result.scores.count, 3)
        XCTAssertEqual(result.comparisons[0].first.values, [2])
        XCTAssertEqual(result.comparisons[0].second.values, [2])
        XCTAssertEqual(result.dailyChanges.values, [-1])
        XCTAssertEqual(result.lowRuns, [2, 1])
        XCTAssertEqual(result.aggressionRecorded, 3)
    }

    func testRescueRatingsAndIntervalsUseOnlyActualEntries() throws {
        let one = RescueMedication(used: true, time: "08:00", wellbeingAfter: .good, tirednessAfter: true)
        let two = RescueMedication(used: true, time: "12:00")
        let unknown = RescueMedication(used: true)
        let db = DiaryDatabase(days: [
            "2026-11-09": DayRecord(fields: ["rescueMedication": try field(RescueMedicationList(items: [one, two]))]),
            "2026-11-10": DayRecord(fields: ["rescueMedication": try field(RescueMedicationList(items: [unknown]))]),
            "2026-11-11": DayRecord(fields: ["rescueMedication": try field(RescueMedicationList(items: [one]))])
        ])
        let result = PatternAnalysis.analyze(database: db, from: try XCTUnwrap(DiaryCodec.date(from: "2026-11-09")),
            through: try XCTUnwrap(DiaryCodec.date(from: "2026-11-11")))
        XCTAssertEqual(result.rescueEntries.count, 4)
        XCTAssertEqual(result.rescueAfter.values, [5, 5])
        XCTAssertEqual(result.tiredness, [true, true])
        XCTAssertEqual(result.rescueIntervals, [4])
    }
}
