import SwiftUI
import Charts

struct ImpactTrendChart: View {
    let points: [ImpactPoint]
    let startDate: Date
    let endDate: Date

    private var maximum: Double { ImpactAnalysisData.yMaximum(for: points) }
    private var xDomain: ClosedRange<Date> {
        let start = Calendar.current.startOfDay(for: startDate)
        let end = Calendar.current.date(byAdding: .day, value: 1,
            to: Calendar.current.startOfDay(for: endDate)) ?? endDate
        return start...end
    }

    private var wellbeing: [ImpactPoint] { points.filter { $0.series == .wellbeing } }
    private var events: [ImpactPoint] {
        points.filter { $0.series != .wellbeing && $0.series != .outing && $0.endDate == nil }
    }
    private var bars: [ImpactPoint] {
        points.filter { $0.endDate != nil && $0.value > 0 }
    }
    private var outings: [ImpactPoint] { points.filter { $0.series == .outing } }

    var body: some View {
        Chart {
            ForEach(wellbeing) { point in
                LineMark(
                    x: .value("Zeit", point.date),
                    y: .value("Befinden", point.value),
                    series: .value("Reihe", "Tagesbefinden")
                )
                .interpolationMethod(.linear)
                .foregroundStyle(ImpactTrendPalette.wellbeingGradient(maximum: maximum))
                .lineStyle(StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round))
            }
            ForEach(events) { point in
                LineMark(
                    x: .value("Zeit", point.date),
                    y: .value("Kennwert", point.value),
                    series: .value("Ereignis", point.series.title)
                )
                .interpolationMethod(.linear)
                .foregroundStyle(ImpactTrendPalette.color(for: point.series))
                .lineStyle(StrokeStyle(lineWidth: 1.8))
            }
            ForEach(bars) { point in
                if let end = point.endDate {
                    RectangleMark(
                        xStart: .value("Von", point.date),
                        xEnd: .value("Bis", end),
                        yStart: .value("Basis", 0.0),
                        yEnd: .value("Kennwert", point.value)
                    )
                    .foregroundStyle(ImpactTrendPalette.color(for: point.series))
                    .opacity(0.52)
                }
            }
            ForEach(outings) { point in
                PointMark(x: .value("Tag", point.date),
                          y: .value("Unternehmung", point.value))
                    .foregroundStyle(ImpactTrendPalette.color(for: .outing))
                    .symbolSize(135)
            }
        }
        .chartLegend(.hidden)
        .chartYScale(domain: 0...maximum)
        .chartXScale(domain: xDomain)
        .chartYAxis { AxisMarks(position: .leading) }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 6)) {
                AxisGridLine()
                AxisValueLabel(format: .dateTime.day().month(.twoDigits))
            }
        }
        .frame(height: 285)
        .accessibilityLabel("Verlauf von Tagesbefinden und ausgewählten Ereignissen")
    }
}

enum ImpactTrendPalette {
    // Stops stay aligned with wellbeing scores 1–5 even if screen time or
    // overlapping medication creates a chart maximum above five.
    static func wellbeingGradient(maximum: Double = 5) -> LinearGradient {
        let scale = max(5, maximum)
        return LinearGradient(stops: [
            .init(color: TherDiaTheme.quality(.veryBad), location: 0),
            .init(color: TherDiaTheme.quality(.veryBad), location: 1 / scale),
            .init(color: TherDiaTheme.quality(.bad), location: 2 / scale),
            .init(color: TherDiaTheme.quality(.fairlyBad), location: 3 / scale),
            .init(color: TherDiaTheme.quality(.fairlyGood), location: 4 / scale),
            .init(color: TherDiaTheme.quality(.good), location: 5 / scale),
            .init(color: TherDiaTheme.quality(.good), location: 1)
        ], startPoint: .bottom, endPoint: .top)
    }

    /// One stable, clearly distinct color for each event category. Applied
    /// directly to all line and bar marks, not by Charts' automatic style scale.
    static func color(for series: ImpactSeries) -> Color {
        switch series {
        case .wellbeing: return TherDiaTheme.quality(.fairlyGood) // line uses gradient
        case .baseMedication: return Color(red: 0.94, green: 0.43, blue: 0.05) // burnt orange
        case .rescueMedication: return Color(red: 0.14, green: 0.37, blue: 0.86) // blue
        case .school: return Color(red: 0.02, green: 0.55, blue: 0.33) // dark green
        case .therapy: return Color(red: 0.52, green: 0.22, blue: 0.70) // violet
        case .outing: return Color(red: 0.87, green: 0.12, blue: 0.48) // magenta
        case .encounters: return Color(red: 0.06, green: 0.63, blue: 0.68) // cyan
        case .screenTime: return Color(red: 0.43, green: 0.30, blue: 0.16) // brown
        case .aggression: return Color(red: 0.79, green: 0.12, blue: 0.13) // dark red
        }
    }

}

struct ImpactLegend: View {
    let selected: Set<ImpactSeries>

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(ImpactSeries.allCases.filter { $0 == .wellbeing || selected.contains($0) }) { series in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if series == .wellbeing {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(ImpactTrendPalette.wellbeingGradient())
                            .frame(width: 48, height: 7)
                    } else {
                        Circle().fill(ImpactTrendPalette.color(for: series))
                            .frame(width: 11, height: 11)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(series.title).font(.subheadline.bold())
                        Text(series.explanation).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}
