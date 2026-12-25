import SwiftUI
import WidgetKit
import ActivityKit

@main
struct RocketWidgetsBundle: WidgetBundle {
    var body: some Widget { BuildLiveActivity() }
}

/// The Lock Screen and Dynamic Island use plain white (no custom accent colour).
private let lime = Color.white

struct BuildLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BuildActivityAttributes.self) { context in
            LockScreenBuild(context: context)
                .activityBackgroundTint(Color.black.opacity(0.85))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    PhaseIcon(state: context.state).padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if !context.state.finished {
                        Text(timerInterval: context.state.startedAt...Date.distantFuture, countsDown: false)
                            .font(.system(size: 14, weight: .semibold).monospacedDigit())
                            .frame(maxWidth: 64, alignment: .trailing)
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.name ?? context.attributes.projectName).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(context.state.phase).font(.system(size: 13, weight: .semibold)).foregroundStyle(lime)
                        Text(context.state.line).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } compactLeading: {
                PhaseIcon(state: context.state)
            } compactTrailing: {
                if context.state.finished {
                    Text(context.state.phase).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                } else {
                    Text(timerInterval: context.state.startedAt...Date.distantFuture, countsDown: false)
                        .font(.system(size: 12, weight: .semibold).monospacedDigit()).frame(maxWidth: 44)
                }
            } minimal: {
                PhaseIcon(state: context.state)
            }
            .keylineTint(lime)
            .widgetURL(URL(string: "rocket://project/\(context.attributes.slug)"))
        }
    }
}

private struct PhaseIcon: View {
    var state: BuildActivityAttributes.ContentState
    var body: some View {
        Image(systemName: state.finished ? (state.phase == "Done" ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                                         : state.phase == "Needs you" ? "hand.raised.fill" : "hammer.fill")
            .foregroundStyle(state.finished && state.phase != "Done" ? .orange : lime)
    }
}

private struct LockScreenBuild: View {
    let context: ActivityViewContext<BuildActivityAttributes>
    var body: some View {
        HStack(spacing: 14) {
            PhaseIcon(state: context.state).font(.system(size: 26))
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(context.state.name ?? context.attributes.projectName).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                    Spacer()
                    if !context.state.finished {
                        Text(timerInterval: context.state.startedAt...Date.distantFuture, countsDown: false)
                            .font(.system(size: 13, weight: .medium).monospacedDigit()).foregroundStyle(.secondary)
                            .frame(maxWidth: 60, alignment: .trailing)
                    }
                }
                Text(context.state.phase).font(.system(size: 13, weight: .semibold)).foregroundStyle(lime)
                Text(context.state.line).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .padding(16)
        .foregroundStyle(.white)
    }
}
