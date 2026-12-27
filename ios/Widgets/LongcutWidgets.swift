// The widget extension: the Live Activity of a running guidance and the home screen widget.
import ActivityKit
import AppIntents
import SwiftUI
import UIKit
import WidgetKit

@main
struct LongcutWidgets: WidgetBundle {
    var body: some Widget {
        GuideLiveActivity()
        RoundWidget()
    }
}

func park(_ style: UIFont.TextStyle, _ weight: Int) -> Font {
    let base = parkFont(style, weight)
    // The lock screen gives a fixed height: large type grows only so far.
    let font = UIFontMetrics(forTextStyle: style).scaledFont(for: base, maximumPointSize: base.pointSize * 1.3)
    return Font(font as CTFont)
}

private func icon(_ name: String, _ size: CGFloat) -> some View {
    Image(name).resizable().scaledToFit().frame(width: size, height: size).accessibilityHidden(true)
}

struct GuideLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: GuideAttributes.self) { context in
            LockScreen(note: context.state)
                .activityBackgroundTint(Sign.sheet.color)
                .activitySystemActionForegroundColor(Sign.ink.color)
        } dynamicIsland: { context in
            let note = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    icon(note.icon, 40).foregroundStyle(Sign.blaze.color)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(note.short).font(park(.title3, 800)).monospacedDigit()
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(note.title).font(park(.headline, 700)).lineLimit(2)
                        Text(note.text).font(park(.subheadline, 450)).lineLimit(2)
                        Buttons(note: note, ink: .white)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } compactLeading: {
                icon(note.icon, 22).foregroundStyle(Sign.blaze.color)
            } compactTrailing: {
                Text(note.short).font(park(.subheadline, 800)).monospacedDigit()
            } minimal: {
                icon(note.icon, 20).foregroundStyle(Sign.blaze.color)
            }
            .keylineTint(Sign.blaze.color)
        }
    }
}

private struct LockScreen: View {
    let note: GuideNote

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                icon(note.icon, 40)
                    .foregroundStyle(Sign.onBlaze.color)
                    .padding(8)
                    .background(Sign.blaze.color, in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    Text(note.title).font(park(.headline, 800)).lineLimit(2)
                    if !note.text.isEmpty { Text(note.text).font(park(.subheadline, 450)).lineLimit(2) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            ProgressView(value: Double(note.percent), total: 100)
                .tint(Sign.ink.color)
                .accessibilityHidden(true)
            Buttons(note: note, ink: Sign.ink.color)
        }
        .foregroundStyle(Sign.ink.color)
        .padding(14)
    }
}

/// The actions of the Android notification: voice, take the offered way, end.
private struct Buttons: View {
    let note: GuideNote
    let ink: Color

    var body: some View {
        HStack(spacing: 8) {
            Button(intent: GuideIntent(.voice)) {
                icon(note.voice ? "ic_voice" : "ic_mute", 22).frame(width: 30, height: 22)
            }
            .accessibilityLabel(note.voiceLabel)
            if let take = note.takeLabel {
                Button(intent: GuideIntent(.take)) { Text(take).lineLimit(1) }
            }
            Spacer(minLength: 0)
            Button(intent: GuideIntent(.end)) { Text(note.endLabel).lineLimit(1) }
        }
        .font(park(.subheadline, 700))
        .buttonStyle(.bordered)
        .tint(ink)
    }
}
