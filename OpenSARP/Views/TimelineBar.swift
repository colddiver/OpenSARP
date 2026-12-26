import SwiftUI

/// Time slider under the map. Drifts are integrated once over the whole timeline (LKP to the
/// end of the slider) with the time-varying, space-varying wind and current fields; moving the
/// slider sets the scenario clock and shows the datum, error circles, Monte Carlo cloud and the
/// wind/current arrows at that time without recalculating.
struct TimelineBar: View {
    @Environment(AppModel.self) private var model
    @State private var playing = false

    var body: some View {
        if let s = model.scenario, let tl = model.timeline {
            let span = max(60, tl.upperBound.timeIntervalSince(tl.lowerBound))
            let project = max(0, s.settings.projectHours) * 3600
            let maxValue = max(0, span - project)
            let step = max(60, s.settings.stepMinutes * 60)
            HStack(spacing: 12) {
                Button {
                    if !playing, s.clock.timeIntervalSince(tl.lowerBound) >= maxValue - 1 { setClock(tl.lowerBound) }
                    playing.toggle()
                } label: {
                    Image(systemName: playing ? "pause.fill" : "play.fill").frame(width: 22)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(playing ? "Pause" : "Play drift")

                VStack(spacing: 2) {
                    Slider(value: Binding(get: { min(maxValue, max(0, s.clock.timeIntervalSince(tl.lowerBound))) },
                                          set: { v in
                                              let snapped = (v / step).rounded() * step
                                              setClock(tl.lowerBound.addingTimeInterval(min(maxValue, max(0, snapped))))
                                          }),
                           in: 0...max(maxValue, 1))
                    CoverageStrip(scenario: s, timeline: tl)
                        .frame(height: 6)
                        .padding(.horizontal, 10)
                    HStack {
                        Text(Self.short(tl.lowerBound))
                        Spacer()
                        Text(elapsed(s)).fontWeight(.semibold).lineLimit(1).minimumScaleFactor(0.7)
                        Spacer()
                        Text(Self.short(tl.upperBound))
                    }
                    .font(.caption2).monospacedDigit().foregroundStyle(.secondary)
                }

                Menu {
                    Button { setClock(tl.lowerBound) } label: { Label("Go to LKP", systemImage: "backward.end") }
                    Button { model.setClockToNow() } label: { Label("Go to now", systemImage: "clock") }
                    Button { setClock(tl.lowerBound.addingTimeInterval(maxValue)) } label: { Label("Go to end", systemImage: "forward.end") }
                    Divider()
                    ForEach([6.0, 12, 24, 48], id: \.self) { h in
                        Button("Extend timeline \(Int(h)) h") { model.timelineExtraHours += h }
                    }
                    if model.timelineExtraHours > 0 {
                        Button("Reset timeline length") { model.timelineExtraHours = 0 }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Timeline options")
            }
            .padding(.horizontal, 14).padding(.vertical, 6)
            .background(.bar)
            .overlay(alignment: .top) { Divider() }
            .task(id: playing) {
                guard playing else { return }
                while !Task.isCancelled, playing {
                    try? await Task.sleep(for: .milliseconds(120))
                    guard let s = model.scenario, let tl = model.timeline else { break }
                    let next = s.clock.addingTimeInterval(step)
                    if next.timeIntervalSince(tl.lowerBound) > maxValue + 1 { playing = false; break }
                    setClock(next)
                }
            }
        }
    }

    private func setClock(_ t: Date) {
        guard model.scenario != nil, model.openScenario.clock != t else { return }
        model.openScenario.clock = t
    }

    /// Time since the LKP of the selected (or first active) target.
    private func elapsed(_ s: Scenario) -> String {
        let active = s.targets.filter { !$0.deactivated }
        guard let t = active.first(where: { $0.id == model.selectedTargetID }) ?? active.first else { return s.clock.zulu }
        let d = s.datumTime.timeIntervalSince(t.time)
        let m = Int((abs(d) / 60).rounded())
        let label = String(format: "%@%d h %02d", d < 0 ? "−" : "+", m / 60, m % 60)
        return "\(Self.short(s.datumTime)) · LKP \(label)"
    }

    private static let shortFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "dd HHmm'Z'"
        return f
    }()
    static func short(_ d: Date) -> String { shortFormat.string(from: d) }
}

/// Bands under the slider showing when wind (indigo) and current (cyan) data exist, with a tick
/// at each target's LKP time. A drift that runs past the bands is using persisted (or no) data.
private struct CoverageStrip: View {
    var scenario: Scenario
    var timeline: ClosedRange<Date>

    var body: some View {
        GeometryReader { g in
            let x = { (d: Date) -> CGFloat in
                let span = max(1, timeline.upperBound.timeIntervalSince(timeline.lowerBound))
                return CGFloat(min(1, max(0, d.timeIntervalSince(timeline.lowerBound) / span))) * g.size.width
            }
            ZStack(alignment: .topLeading) {
                Capsule().fill(.quaternary).frame(height: 6)
                if let r = Self.range(scenario.winds) {
                    Capsule().fill(Color.indigo.opacity(0.7))
                        .frame(width: max(3, x(r.upperBound) - x(r.lowerBound)), height: 3)
                        .offset(x: x(r.lowerBound))
                }
                if let r = Self.range(scenario.currents) {
                    Capsule().fill(Color.cyan.opacity(0.8))
                        .frame(width: max(3, x(r.upperBound) - x(r.lowerBound)), height: 3)
                        .offset(x: x(r.lowerBound), y: 3)
                }
                ForEach(scenario.targets.filter { !$0.deactivated }) { t in
                    Rectangle().fill(Color(uiColor: .named(t.color)))
                        .frame(width: 2, height: 6)
                        .offset(x: x(t.time) - 1)
                }
            }
        }
        .accessibilityHidden(true)
    }

    static func range(_ obs: [EnvObservation]) -> ClosedRange<Date>? {
        guard let lo = obs.map(\.time).min(), let hi = obs.map(\.time).max() else { return nil }
        return lo...hi
    }
}
