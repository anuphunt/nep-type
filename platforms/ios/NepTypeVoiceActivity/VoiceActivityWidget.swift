import SwiftUI
import WidgetKit

@main struct VoiceActivityBundle: WidgetBundle {
    var body: some Widget { VoiceActivityWidget() }
}

struct VoiceActivityWidget: Widget {
    private static let text = "NepType voice typing (Beta) is on"

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: VoiceActivityAttributes.self) { _ in
            HStack(spacing: 12) {
                Image(systemName: "mic.fill").foregroundStyle(.orange).accessibilityHidden(true)
                Text(Self.text).font(.subheadline.weight(.medium))
                Spacer(minLength: 8)
                end
            }
            .padding()
        } dynamicIsland: { _ in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: "mic.fill").foregroundStyle(.orange).padding(.leading, 6).accessibilityHidden(true) }
                DynamicIslandExpandedRegion(.center) { Text(Self.text).font(.subheadline.weight(.medium)) }
                DynamicIslandExpandedRegion(.bottom) { end }
            } compactLeading: {
                Image(systemName: "mic.fill").foregroundStyle(.orange).accessibilityLabel(Self.text)
            } compactTrailing: {
                Text("On").font(.caption)
            } minimal: {
                Image(systemName: "mic.fill").foregroundStyle(.orange).accessibilityLabel(Self.text)
            }
        }
    }
    private var end: some View {
        Button(intent: EndVoiceTypingIntent()) { Text("End") }.accessibilityLabel("End voice typing")
    }
}
