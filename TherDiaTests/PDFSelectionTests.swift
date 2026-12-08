import XCTest
import PDFKit
@testable import TherDia

final class PDFSelectionTests: XCTestCase {
    func testRememberSelectionIncludingEmptyAndIgnoreUnknown() throws {
        let suite = "TherDia.test.pdf.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertEqual(PDFSelectionPreferences.parts(defaults: defaults), PDFSelectionPreferences.initial)
        PDFSelectionPreferences.save([.patternTiredness, .impactTrend, .school], defaults: defaults)
        XCTAssertEqual(PDFSelectionPreferences.parts(defaults: defaults), [.patternTiredness, .impactTrend, .school])
        PDFSelectionPreferences.save([], defaults: defaults)
        XCTAssertTrue(PDFSelectionPreferences.parts(defaults: defaults).isEmpty)
        defaults.set(["unknown", PDFReportPart.patternWeekdays.rawValue], forKey: PDFSelectionPreferences.partsKey)
        XCTAssertEqual(PDFSelectionPreferences.parts(defaults: defaults), [.patternWeekdays])
        PDFSelectionPreferences.saveSeries([.school, .rescueMedication, .wellbeing], defaults: defaults)
        XCTAssertEqual(PDFSelectionPreferences.series(defaults: defaults), [.school, .rescueMedication])
    }

    func testSelectedPatternOnly() throws {
        let date = try XCTUnwrap(DiaryCodec.date(from: "2026-01-01"))
        let record = DayRecord(fields: ["wellbeing": FieldRevision(value: try DiaryCodec.encode(Wellbeing.good),
            timestamp: date, deviceID: "test", changeID: "test")])
        let options = PDFReportOptions(patientName: "", startDate: date, endDate: date,
            parts: [.patternWeekdays], showNames: false, showNotes: false)
        let url = try PDFReportBuilder.create(days: [PDFReportDay(date: date, record: record, draft: record.draft())], options: options)
        defer { try? FileManager.default.removeItem(at: url) }
        let pdf = try XCTUnwrap(PDFDocument(url: url))
        let text = (0..<pdf.pageCount).compactMap { pdf.page(at: $0)?.string }.joined(separator: "\n")
        XCTAssertTrue(text.contains("Wochentage"))
        XCTAssertTrue(text.contains("Donnerstag"))
        XCTAssertFalse(text.contains("Muster: Müdigkeit"))
    }

    @MainActor func testCombinedPatternAndChart() throws {
        let date = try XCTUnwrap(DiaryCodec.date(from: "2026-01-01"))
        let record = DayRecord(fields: ["wellbeing": FieldRevision(value: try DiaryCodec.encode(Wellbeing.good),
            timestamp: date, deviceID: "test", changeID: "test")])
        let database = DiaryDatabase(days: ["2026-01-01": record])
        let options = PDFReportOptions(patientName: "", startDate: date, endDate: date,
            parts: [.patternWeekdays, .impactTrend], showNames: false, showNotes: false)
        let url = try CombinedPDFReportBuilder.create(database: database,
            days: PDFReportData.selectedDays(in: database, from: date, through: date), options: options,
            series: [], defaultBase: MedicationList(), defaultRescue: Medication())
        defer { try? FileManager.default.removeItem(at: url) }
        let pdf = try XCTUnwrap(PDFDocument(url: url))
        XCTAssertGreaterThanOrEqual(pdf.pageCount, 2)
        let text = (0..<pdf.pageCount).compactMap { pdf.page(at: $0)?.string }.joined(separator: "\n")
        XCTAssertTrue(text.contains("Wochentage"))
        XCTAssertTrue(text.contains("Verlauf und Ereignisse"))
    }
}
