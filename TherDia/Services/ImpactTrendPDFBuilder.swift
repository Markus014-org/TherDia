import Foundation
import SwiftUI
import PDFKit
import UIKit

@MainActor
enum ImpactTrendPDFBuilder {
    enum ExportError: LocalizedError {
        case noData
        case renderingFailed

        var errorDescription: String? {
            switch self {
            case .noData: return "Im gewählten Zeitraum liegen keine passenden Tagebucheinträge vor."
            case .renderingFailed: return "Das Diagramm konnte nicht als Bild für das PDF erstellt werden."
            }
        }
    }

    static func create(
        points: [ImpactPoint],
        selected: Set<ImpactSeries>,
        from start: Date,
        through end: Date,
        patient: String
    ) throws -> URL {
        guard !points.isEmpty else { throw ExportError.noData }
        let chartWidth: CGFloat = 745
        let imageRenderer = ImageRenderer(content:
            ImpactTrendChart(points: points, startDate: start, endDate: end)
                .padding(12)
                .background(Color.white)
                .frame(width: chartWidth, height: 310)
                .environment(\.colorScheme, .light)
        )
        imageRenderer.scale = 2
        guard let image = imageRenderer.uiImage else { throw ExportError.renderingFailed }

        let page = CGRect(x: 0, y: 0, width: 842, height: 595) // A4 landscape at 72 dpi.
        let margin: CGFloat = 38
        let usable = page.width - 2 * margin
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("TherDia-Verlauf-\(UUID().uuidString).pdf")
        let subtitle = start.formatted(date: .numeric, time: .omitted) + " – "
            + end.formatted(date: .numeric, time: .omitted)
        let legend = ImpactSeries.allCases.filter { $0 == .wellbeing || selected.contains($0) }

        let renderer = UIGraphicsPDFRenderer(bounds: page)
        let data = renderer.pdfData { context in
            context.beginPage()
            let ink = UIColor(red: 0.13, green: 0.22, blue: 0.29, alpha: 1)
            let muted = UIColor.darkGray
            func draw(_ string: String, x: CGFloat, y: CGFloat, width: CGFloat,
                      size: CGFloat, bold: Bool = false, color: UIColor = .darkText) -> CGFloat {
                let font: UIFont = bold ? .boldSystemFont(ofSize: size) : .systemFont(ofSize: size)
                let paragraph = NSMutableParagraphStyle()
                paragraph.lineBreakMode = .byWordWrapping
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: font, .foregroundColor: color, .paragraphStyle: paragraph
                ]
                let height = (string as NSString).boundingRect(
                    with: CGSize(width: width, height: 1800),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: attributes, context: nil
                ).height
                (string as NSString).draw(in: CGRect(x: x, y: y, width: width,
                                                     height: max(height + 3, 12)),
                                          withAttributes: attributes)
                return height + 5
            }
            var y: CGFloat = 24
            y += draw("TherDia – Verlauf und Ereignisse", x: margin, y: y,
                      width: usable, size: 19, bold: true, color: ink)
            y += draw("Zeitraum: \(subtitle)   ·   Patient/in: \(patient.isEmpty ? "Nicht angegeben" : patient)",
                      x: margin, y: y, width: usable, size: 10, color: muted)
            image.draw(in: CGRect(x: margin, y: y, width: usable, height: 285))
            y += 293
            y += draw("Legende · Kennwerte der Linien", x: margin, y: y,
                      width: usable, size: 12, bold: true, color: ink)

            let colWidth = (usable - 32) / 3
            let rowStart = y
            var maxY = y
            for (index, series) in legend.enumerated() {
                let column = index % 3
                let row = index / 3
                let x = margin + CGFloat(column) * (colWidth + 16)
                let lineY = rowStart + CGFloat(row) * 40
                if series == .wellbeing {
                    // The wellbeing line is multicolored, so show the five
                    // quality colors instead of a misleading single-color dot.
                    for (step, quality) in Wellbeing.allCases.enumerated() {
                        UIColor(TherDiaTheme.quality(quality)).setFill()
                        UIBezierPath(ovalIn: CGRect(x: x + CGFloat(step) * 7,
                                                   y: lineY + 2, width: 6, height: 9)).fill()
                    }
                } else {
                    UIColor(ImpactTrendPalette.color(for: series)).setFill()
                    UIBezierPath(ovalIn: CGRect(x: x, y: lineY + 2,
                                               width: 9, height: 9)).fill()
                }
                let labelOffset: CGFloat = series == .wellbeing ? 42 : 14
                _ = draw(series.title, x: x + labelOffset, y: lineY,
                         width: colWidth - labelOffset,
                         size: 9, bold: true, color: ink)
                _ = draw(series.explanation, x: x + 14, y: lineY + 12,
                         width: colWidth - 14, size: 7.5, color: muted)
                maxY = max(maxY, lineY + 40)
            }
            _ = draw("Medikamentenkurven sind vereinfachte Rechenmodelle, keine klinisch belegten "
                     + "Wirkprofile. Für nicht vergleichbare Präparate ist 1 nur schematisch. "
                     + "Zeitliche Übereinstimmung beweist keine Ursache. PDF nicht verschlüsselt.",
                     x: margin, y: min(maxY + 2, page.height - 35), width: usable,
                     size: 8, color: muted)
        }
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }
}
