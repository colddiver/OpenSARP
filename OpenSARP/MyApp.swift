import SwiftUI

@main struct MyApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(model)
                #if DEBUG
                .storeLayoutCheck()
                #endif
                .onOpenURL { url in
                    if CaseStore.isScenarioFile(url) { model.openExternal(url) } else { model.charts.importFile(url) }
                }
        }
        .onChange(of: phase) { if phase != .active, model.dirty { model.save() } }
        .commands {
            CommandMenu("Case") {
                Button("New Case…") { model.showNewCase = true }.keyboardShortcut("n")
                Button("Load Scenario…") { model.showCaseBrowser = true }.keyboardShortcut("o")
                Button("Save Scenario") { model.save() }.keyboardShortcut("s").disabled(model.scenario == nil)
                Button("Reload Scenario") { model.reload() }.disabled(model.scenario == nil)
                Button("Close Scenario") { model.closeScenario() }.disabled(model.scenario == nil)
                Divider()
                Button("Print Case…") { model.showReport = true }.keyboardShortcut("p").disabled(model.scenario == nil)
            }
        }
    }
}
