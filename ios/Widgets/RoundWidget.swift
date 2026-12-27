// The home screen widget "Just head out", the twin of widget/RoundWidget.kt: a button per duration.
import SwiftUI
import WidgetKit

/// The colours of res/values*/colors_widget.xml.
private let paperTone = Tone(light: 0xF4FBF6, dark: 0x0E1512)
private let tileTone = Tone(light: 0xAAF0D3, dark: 0x00513D)
private let labelTone = Tone(light: 0x002117, dark: 0xAAF0D3)
private let headingTone = Tone(light: 0x161D1A, dark: 0xDDE4DF)

private struct RoundEntry: TimelineEntry {
    let date: Date
}

/// Nothing on it changes: one entry, never refreshed.
private struct RoundProvider: TimelineProvider {
    func placeholder(in context: Context) -> RoundEntry { RoundEntry(date: Date()) }
    func getSnapshot(in context: Context, completion: @escaping (RoundEntry) -> Void) { completion(RoundEntry(date: Date())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<RoundEntry>) -> Void) {
        completion(Timeline(entries: [RoundEntry(date: Date())], policy: .never))
    }
}

struct RoundWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "round", provider: RoundProvider()) { _ in
            RoundView()
        }
        .configurationDisplayName("widget_name")
        .description("widget_description")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct RoundView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("widget_name")
                .font(park(.headline, 700))
                .foregroundStyle(headingTone.color)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            if family == .systemSmall { small } else { row }
        }
        .containerBackground(paperTone.color, for: .widget)
    }

    /// iOS gives a small widget one target only, so it offers the shortest round.
    private var small: some View {
        tile(ROUND_MINUTES[0]).widgetURL(roundURL(ROUND_MINUTES[0]))
    }

    private var row: some View {
        HStack(spacing: 6) {
            ForEach(ROUND_MINUTES, id: \.self) { min in
                Link(destination: roundURL(min)) { tile(min) }
            }
        }
    }

    private func tile(_ min: Int) -> some View {
        Text(Duration.seconds(min * 60).formatted(.units(allowed: [.minutes], width: .abbreviated)))
            .font(park(.title2, 800))
            .foregroundStyle(labelTone.color)
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(tileTone.color, in: RoundedRectangle(cornerRadius: 16))
            .accessibilityLabel(String(format: NSLocalizedString("widget_round", comment: ""), min))
    }
}
