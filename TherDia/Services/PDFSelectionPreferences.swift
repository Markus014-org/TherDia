import Foundation

/// Only report-section preferences, never names, date ranges or diary contents.
/// Privacy switches intentionally reset to false for each export.
enum PDFSelectionPreferences {
    static let partsKey = "TherDia.pdf.selectedParts.v2"
    static let seriesKey = "TherDia.pdf.selectedImpactSeries.v2"
    static let initial: Set<PDFReportPart> = [.overview, .wellbeingTrend, .wellbeingPie, .emergency, .school, .aggression, .screenTime]

    static func parts(defaults: UserDefaults = .standard, fallback: Set<PDFReportPart> = initial) -> Set<PDFReportPart> {
        guard let raw = defaults.stringArray(forKey: partsKey) else { return fallback }
        return Set(raw.compactMap(PDFReportPart.init(rawValue:)))
    }
    static func series(defaults: UserDefaults = .standard, fallback: Set<ImpactSeries> = [.rescueMedication, .school]) -> Set<ImpactSeries> {
        guard let raw = defaults.stringArray(forKey: seriesKey) else { return fallback }
        return Set(raw.compactMap(ImpactSeries.init(rawValue:)).filter { $0 != .wellbeing })
    }
    static func save(_ parts: Set<PDFReportPart>, defaults: UserDefaults = .standard) {
        defaults.set(parts.map(\.rawValue).sorted(), forKey: partsKey)
    }
    static func saveSeries(_ series: Set<ImpactSeries>, defaults: UserDefaults = .standard) {
        defaults.set(series.filter { $0 != .wellbeing }.map(\.rawValue).sorted(), forKey: seriesKey)
    }
}
