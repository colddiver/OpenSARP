import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @State private var columns: NavigationSplitViewVisibility = Self.initialColumns
    /// In a compact-width window (Split View, a narrow Stage Manager window) the split view
    /// collapses to one column: show the map, not the sidebar, whose entries are buttons and
    /// would otherwise never lead to it.
    @State private var compactColumn: NavigationSplitViewColumn = .detail
    @State private var shareItem: ShareImage?

    var body: some View {
        @Bindable var model = model
        NavigationSplitView(columnVisibility: $columns, preferredCompactColumn: $compactColumn) {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 260, ideal: 300, max: 360)
        } detail: {
            ZStack(alignment: .top) {
                // Not under the timeline and status bar: MapKit's Apple Maps logo and Legal link
                // sit at the map's bottom edge and must stay visible.
                MapCanvas(model: model)
                CalculationProgressBar(progress: model.monteCarloProgress, busy: model.isComputingMonteCarlo || model.isComputingPOS)
                MapAttribution()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                VStack(spacing: 8) {
                    if case .pick(let t) = model.tool { promptBanner(t.prompt, continuous: t.isContinuous) }
                    if model.tool == .linearRuler { RulerBanner(linear: true) }
                    if model.tool == .radialRuler { RulerBanner(linear: false) }
                    if let info = model.dragInfo {
                        Label(info, systemImage: "square.dashed")
                            .font(.callout).monospacedDigit()
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(.regularMaterial, in: Capsule())
                            .shadow(radius: 2)
                    }
                }
                .padding(.top, 8)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    if model.scenario?.targets.isEmpty == false, model.timeline != nil { TimelineBar() }
                    StatusBar()
                }
            }
            .toolbar { MapToolbar(share: { shareItem = $0 }) }
            .navigationTitle(model.scenario?.displayName ?? "OpenSARP")
            .navigationBarTitleDisplayMode(.inline)
            .inspector(isPresented: Binding(get: { model.manager != nil }, set: { if !$0 { model.manager = nil; model.tool = .pan } })) {
                ManagerInspector()
                    .inspectorColumnWidth(min: 340, ideal: 400, max: 520)
            }
        }
        .sheet(isPresented: $model.showCaseBrowser) { CaseBrowserView() }
        .sheet(isPresented: $model.showNewCase) { NewCaseView() }
        .sheet(isPresented: $model.showGoTo) { GoToView().presentationDetents([.medium]) }
        .sheet(isPresented: $model.showReport) { ReportView() }
        .sheet(isPresented: $model.showWizard) { WizardView() }
        .sheet(item: $shareItem) { item in ShareSheet(items: [item.image]) }
        // A manager chosen in the collapsed sidebar opens over the map.
        .onChange(of: model.manager) { if model.manager != nil { compactColumn = .detail } }
        .importConflictAlert(conflict: $model.pendingImport) { s, replace in
            model.importScenario(s, replace: replace, open: true)
        }
        .onAppear {
            #if DEBUG
            if StoreDemo.isOn { return }
            #endif
            if model.scenario == nil { model.showCaseBrowser = !CaseStore.list().isEmpty }
        }
    }

    private static var initialColumns: NavigationSplitViewVisibility {
        #if DEBUG
        // App Store screenshots: the manager screens give the map the sidebar's room.
        if StoreDemo.isOn, StoreDemo.manager != nil { return .detailOnly }
        #endif
        return .all
    }

    private func promptBanner(_ text: String, continuous: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "hand.tap")
            Text(text).font(.callout)
            Button(continuous ? "Done" : "Cancel") { model.cancelPick() }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
        .shadow(radius: 2)
    }
}

struct ShareImage: Identifiable {
    let id = UUID()
    let image: UIImage
}

struct ShareSheet: UIViewControllerRepresentable {
    var items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

/// Linear range ruler / variable range ruler readout.
struct RulerBanner: View {
    @Environment(AppModel.self) private var model
    var linear: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: linear ? "ruler" : "circle.dashed")
            if linear {
                let pts = model.rulerPoints
                let total = zip(pts, pts.dropFirst()).reduce(0.0) { $0 + $1.0.distance(to: $1.1) }
                let brg = pts.count >= 2 ? pts[pts.count - 2].bearing(to: pts[pts.count - 1]) : nil
                Text(pts.isEmpty ? "Tap points to measure" : "Range \(Units.nm(total).nm)")
                    .monospacedDigit()
                if let brg { Text(String(format: "Bearing %03.0f°T", brg)).monospacedDigit() }
                Button("Clear") { model.rulerPoints = [] }
            } else {
                if let c = model.radialCentre, let e = model.radialEdge {
                    let r = Units.nm(c.distance(to: e))
                    Text("Radius \(r.nm)").monospacedDigit()
                    Text(String(format: "Area %.1f NM²", Double.pi * r * r)).monospacedDigit()
                } else {
                    Text(model.radialCentre == nil ? "Tap the centre" : "Tap the edge")
                }
                Button("Clear") { model.radialCentre = nil; model.radialEdge = nil }
            }
            Button("Done") {
                model.tool = .pan
                model.rulerPoints = []; model.radialCentre = nil; model.radialEdge = nil
            }
            .buttonStyle(.borderedProminent)
        }
        .font(.callout)
        .controlSize(.small)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
        .shadow(radius: 2)
    }
}

struct MapToolbar: ToolbarContent {
    @Environment(AppModel.self) private var model
    var share: (ShareImage) -> Void

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button { model.zoom(0.5) } label: { Label("Zoom In", systemImage: "plus.magnifyingglass") }
            Button { model.zoom(2) } label: { Label("Zoom Out", systemImage: "minus.magnifyingglass") }
            Button { model.centerOnTargets() } label: { Label("Center on Targets", systemImage: "scope") }
                .disabled(model.scenario == nil)
            Button { model.showGoTo = true } label: { Label("Go To", systemImage: "location.magnifyingglass") }
            Menu {
                Button { model.tool = .linearRuler } label: { Label("Linear Range Ruler", systemImage: "ruler") }
                Button { model.tool = .radialRuler } label: { Label("Variable Range Ruler", systemImage: "circle.dashed") }
            } label: { Label("Rulers", systemImage: "ruler") }
            Button {
                if let img = model.snapshotProvider?() {
                    share(ShareImage(image: Attribution.credited(img, Attribution.forMap(model, plain: true))))
                }
            } label: { Label("Screen Shot", systemImage: "camera") }
            Button { model.showReport = true } label: { Label("Print Case", systemImage: "printer") }
                .disabled(model.scenario == nil)
        }
    }
}

struct StatusBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 16) {
            if let s = model.scenario {
                Label(s.displayName + (model.dirty ? " •" : ""), systemImage: s.isTraining ? "graduationcap" : "folder")
                    .lineLimit(1)
                    .layoutPriority(-1)
            } else {
                Text("No scenario loaded").foregroundStyle(.secondary)
            }
            Spacer()
            // Side by side when they fit; stacked in a narrow window (Slide Over, a third of the
            // screen), where together they are wider than the window and would push the bar
            // and the timeline above it off both edges.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { pointerAndClock }
                VStack(alignment: .trailing, spacing: 2) { pointerAndClock }
            }
        }
        .font(.callout)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(.bar)
    }

    @ViewBuilder private var pointerAndClock: some View {
        if let p = model.pointerCoordinate {
            Text(CoordFormat.point(p)).monospacedDigit().lineLimit(1).fixedSize()
                .accessibilityLabel("Pointer position \(CoordFormat.point(p))")
        }
        if model.scenario != nil { ClockControl() }
    }
}

/// Scenario clock (GMT) with step arrows; the increment is chosen from the menu.
struct ClockControl: View {
    @Environment(AppModel.self) private var model
    @State private var editing = false

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 6) {
            Button { model.stepClock(-1) } label: { Image(systemName: "chevron.left") }
                .accessibilityLabel("Clock back")
            Button { editing = true } label: {
                Text(model.scenario?.clock.zulu ?? "").monospacedDigit().fontWeight(.semibold).lineLimit(1).fixedSize()
            }
            .popover(isPresented: $editing) {
                Form {
                    if model.scenario != nil {
                        ZuluDatePicker(title: "Scenario clock (GMT)", date: Binding(get: { model.openScenario.clock }, set: { model.openScenario.clock = $0 }))
                    }
                    Picker("Arrow increment", selection: $model.clockIncrementMinutes) {
                        Text("15 min").tag(15.0); Text("30 min").tag(30.0); Text("1 hour").tag(60.0)
                        Text("3 hours").tag(180.0); Text("6 hours").tag(360.0); Text("12 hours").tag(720.0); Text("1 day").tag(1440.0)
                    }
                    Button("Set to now") { model.setClockToNow() }
                }
                .frame(minWidth: 360, minHeight: 220)
            }
            Button { model.stepClock(1) } label: { Image(systemName: "chevron.right") }
                .accessibilityLabel("Clock forward")
        }
        .buttonStyle(.borderless)
    }
}

/// Thin bar along the top of the map while drift results are still being calculated: it fills
/// as the Monte Carlo ensemble runs, and slides while the POS of the planned searches is
/// recalculated. The CANSARP drift is calculated at once and needs none.
struct CalculationProgressBar: View {
    var progress: Double?
    var busy: Bool

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .leading) {
                Rectangle().fill(.tint.opacity(0.2))
                if let progress {
                    Rectangle().fill(.tint)
                        .frame(width: w * min(1, max(0.02, progress)))
                        .animation(.linear(duration: 0.2), value: progress)
                } else if busy {
                    TimelineView(.animation) { context in
                        let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.4) / 1.4
                        Rectangle().fill(.tint)
                            .frame(width: w * 0.3)
                            .offset(x: w * 1.3 * phase - w * 0.3)
                    }
                }
            }
            .clipped()
        }
        .frame(height: 3)
        .opacity(busy ? 1 : 0)
        .animation(.easeInOut(duration: 0.25), value: busy)
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityLabel(progress != nil ? "Calculating Monte Carlo drift" : "Calculating probability of success")
        .accessibilityValue(progress.map { "\(Int($0 * 100)) percent" } ?? "")
        .accessibilityHidden(!busy)
    }
}
