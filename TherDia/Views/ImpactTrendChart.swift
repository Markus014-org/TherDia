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

    var body: some View {
        Chart(points) { point in
            LineMark(
                x: .value("Datum", point.date),
                y: .value("Kennwert", point.value),
                series: .value("Ereignis", point.series.title)
            )
            .interpolationMethod(.linear)
            .foregroundStyle(by: .value("Ereignis", point.series.title))
            .lineStyle(StrokeStyle(lineWidth: point.series == .wellbeing ? 3 : 1.8))
            PointMark(
                x: .value("Datum", point.date),
                y: .value("Kennwert", point.value)
            )
            .foregroundStyle(by: .value("Ereignis", point.series.title))
            .symbolSize(point.series == .wellbeing ? 34 : 18)
        }
        .chartForegroundStyleScale(domain: ImpactSeries.allCases.map(\.title),
                                   range: ImpactSeries.allCases.map { ImpactTrendPalette.color(for: $0) })
        .chartLegend(.hidden)
        .chartYScale(domain: 0...maximum)
        .chartXScale(domain: xDomain)
        .chartYAxis {
            AxisMarks(position: .leading)
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 6)) {
                AxisGridLine()
                AxisValueLabel(format: .dateTime.day().month(.twoDigits))
            }
        }
        .frame(height: 285)
        .accessibilityLabel("Zeitlicher Vergleich von Tagesbefinden und ausgewählten Ereignissen")
    }
}

enum ImpactTrendPalette {
    static func color(for series: ImpactSeries) -> Color {
        switch series {
        case .wellbeing: return Color(red: 0.06, green: 0.43, blue: 0.46)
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
                    Circle().fill(ImpactTrendPalette.color(for: series))
                        .frame(width: 11, height: 11)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(series.title).font(.subheadline.bold())
                        Text(series.explanation).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}
