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
        points.filter { $0.series != .wellbeing && $0.series != .outing }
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
                .foregroundStyle(ImpactTrendPalette.wellbeingGradient)
                .lineStyle(StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round))
            }
            ForEach(events) { point in
                LineMark(
                    x: .value("Zeit", point.date),
                    y: .value("Kennwert", point.value),
                    series: .value("Ereignis", point.series.title)
                )
                .interpolationMethod(.linear)
                .foregroundStyle(by: .value("Ereignis", point.series.title))
                .lineStyle(StrokeStyle(lineWidth: 1.8))
            }
            ForEach(outings) { point in
                PointMark(x: .value("Tag", point.date),
                          y: .value("Unternehmung", point.value))
                    .foregroundStyle(ImpactTrendPalette.color(for: .outing))
                    .symbolSize(135)
            }
        }
        .chartForegroundStyleScale(domain: ImpactSeries.allCases.map(\.title),
                                   range: ImpactSeries.allCases.map { ImpactTrendPalette.color(for: $0) })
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
    // Smooth gradient across the full displayed wellbeing range.
    static var wellbeingGradient: LinearGradient {
        LinearGradient(stops: [
            .init(color: TherDiaTheme.quality(.veryBad), location: 0),
            .init(color: TherDiaTheme.quality(.bad), location: 0.25),
            .init(color: TherDiaTheme.quality(.fairlyBad), location: 0.5),
            .init(color: TherDiaTheme.quality(.fairlyGood), location: 0.75),
            .init(color: TherDiaTheme.quality(.good), location: 1)
        ], startPoint: .bottom, endPoint: .top)
    }

    static func color(for series: ImpactSeries) -> Color {
        switch series {
        case .wellbeing: return TherDiaTheme.quality(.fairlyGood)
        case .baseMedication: return .orange
        case .rescueMedication: return .red
        case .school: return .blue
        case .therapy: return .purple
        case .outing: return .green
        case .encounters: return .indigo
        case .screenTime: return .brown
        case .aggression: return .pink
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
                            .fill(ImpactTrendPalette.wellbeingGradient)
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
