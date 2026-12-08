import Foundation
import PDFKit

@MainActor
enum CombinedPDFReportBuilder {
    static func create(database: DiaryDatabase, days: [PDFReportDay], options: PDFReportOptions,
                       series: Set<ImpactSeries>, defaultBase: MedicationList, defaultRescue: Medication) throws -> URL {
        let regular = options.parts.subtracting([.impactTrend])
        guard !days.isEmpty, !options.parts.isEmpty else {
            throw NSError(domain: "TherDiaPDF", code: 3, userInfo: [NSLocalizedDescriptionKey: "Keine passenden Daten oder Berichtsteile."])
        }
        if !options.parts.contains(.impactTrend) {
            return try PDFReportBuilder.create(days: days, options: options)
        }
        var temporary: [URL] = []
        defer { for url in temporary { try? FileManager.default.removeItem(at: url) } }
        let document = PDFDocument()
        func append(_ url: URL) throws {
            guard let source = PDFDocument(url: url), source.pageCount > 0 else {
                throw NSError(domain: "TherDiaPDF", code: 4, userInfo: [NSLocalizedDescriptionKey: "Ein PDF-Teil konnte nicht gelesen werden."])
            }
            for index in 0..<source.pageCount {
                guard let page = source.page(at: index), let copy = page.copy() as? PDFPage else {
                    throw NSError(domain: "TherDiaPDF", code: 5, userInfo: [NSLocalizedDescriptionKey: "Eine PDF-Seite konnte nicht übernommen werden."])
                }
                document.insert(copy, at: document.pageCount)
            }
        }
        if !regular.isEmpty {
            let regularOptions = PDFReportOptions(patientName: options.patientName, startDate: options.startDate,
                endDate: options.endDate, parts: regular, showNames: options.showNames, showNotes: options.showNotes)
            let url = try PDFReportBuilder.create(days: days, options: regularOptions)
            temporary.append(url)
            try append(url)
        }
        let points = ImpactAnalysisData.points(database: database, from: options.startDate, through: options.endDate,
            selected: series, defaultBase: defaultBase, defaultRescue: defaultRescue)
        let chart = try ImpactTrendPDFBuilder.create(points: points, selected: series, from: options.startDate,
            through: options.endDate, patient: options.patientName.trimmingCharacters(in: .whitespacesAndNewlines))
        temporary.append(chart)
        try append(chart)
        guard let bytes = document.dataRepresentation() else {
            throw NSError(domain: "TherDiaPDF", code: 6, userInfo: [NSLocalizedDescriptionKey: "Der gemeinsame Bericht konnte nicht erstellt werden."])
        }
        let target = FileManager.default.temporaryDirectory.appendingPathComponent("TherDia-Bericht-\(UUID().uuidString).pdf")
        try bytes.write(to: target, options: [.atomic, .completeFileProtection])
        return target
    }
}
