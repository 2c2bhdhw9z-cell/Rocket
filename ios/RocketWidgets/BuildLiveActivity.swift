import SwiftUI
import WidgetKit
import ActivityKit

@main
struct RocketWidgetsBundle: WidgetBundle {
    var body: some Widget { BuildLiveActivity() }
}

/// How the build is doing: its icon, and amber only when it needs you.
private extension BuildActivityAttributes.ContentState {
    var icon: String { finished ? (phase == "Done" ? "done" : "alert") : phase == "Needs you" ? "help" : "model" }
    var tint: Color { phase == "Needs you" || (finished && phase != "Done") ? Color(red: 0.89, green: 0.64, blue: 0.24) : .white }
}

private struct StateIcon: View {
    var state: BuildActivityAttributes.ContentState
    var size: CGFloat = 17
    var body: some View { Image("rk." + state.icon).font(.system(size: size)).foregroundStyle(state.tint) }
}

/// How long it has been going, or what it ended as.
private struct Elapsed: View {
    var state: BuildActivityAttributes.ContentState
    var size: CGFloat = 13
    var body: some View {
        if !state.finished {
            Text(timerInterval: state.startedAt...Date.distantFuture, countsDown: false)
                .font(.system(size: size, weight: .medium).monospacedDigit())
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 58, alignment: .trailing)
        }
    }
}

struct BuildLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BuildActivityAttributes.self) { context in
            LockScreenBuild(name: context.state.name ?? context.attributes.projectName, state: context.state)
                .activityBackgroundTint(Color(red: 0.04, green: 0.04, blue: 0.047).opacity(0.9))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { StateIcon(state: context.state, size: 21).padding(.leading, 6).padding(.top, 2) }
                DynamicIslandExpandedRegion(.trailing) { Elapsed(state: context.state, size: 14).foregroundStyle(.secondary).padding(.trailing, 4) }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.name ?? context.attributes.projectName).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.phase).font(.system(size: 14, weight: .medium)).foregroundStyle(context.state.tint)
                        Text(context.state.line).font(.system(size: 14)).foregroundStyle(.secondary).lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 6)
                }
            } compactLeading: {
                StateIcon(state: context.state)
            } compactTrailing: {
                if context.state.finished { Text(context.state.phase).font(.system(size: 13, weight: .medium)).lineLimit(1) }
                else { Elapsed(state: context.state).frame(maxWidth: 44) }
            } minimal: {
                StateIcon(state: context.state)
            }
            .keylineTint(.white)
            .widgetURL(URL(string: "rocket://project/\(context.attributes.slug)"))
        }
    }
}

private struct LockScreenBuild: View {
    var name: String
    var state: BuildActivityAttributes.ContentState
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                StateIcon(state: state, size: 15)
                Text(state.phase).font(.system(size: 14, weight: .medium)).foregroundStyle(state.tint)
                Spacer()
                Elapsed(state: state).foregroundStyle(.secondary)
            }
            Text(name).font(.system(size: 18, weight: .semibold)).lineLimit(1)
            Text(state.line).font(.system(size: 15)).foregroundStyle(.secondary).lineLimit(2)
        }
        .padding(18)
        .foregroundStyle(.white)
    }
}
