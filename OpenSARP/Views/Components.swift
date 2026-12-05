import SwiftUI

/// Latitude / longitude entry in degrees + decimal minutes, with a "pick on map" button.
struct PositionField: View {
    var title: String
    @Binding var point: GeoPoint
    var pick: PickTarget?
    @Environment(AppModel.self) private var model
    @State private var latText = ""
    @State private var lonText = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                if let pick {
                    Button {
                        model.tool = model.tool == .pick(pick) ? .pan : .pick(pick)
                    } label: {
                        Label("Pick on map", systemImage: model.tool == .pick(pick) ? "hand.tap.fill" : "hand.tap")
                            .labelStyle(.iconOnly)
                    }
                    .buttonStyle(.bordered)
                    .tint(model.tool == .pick(pick) ? .accentColor : .secondary)
                    .accessibilityLabel("Pick \(title) on map")
                }
            }
            HStack {
                TextField("Lat", text: $latText)
                    .focused($focused)
                    .onSubmit(commit)
                TextField("Lon", text: $lonText)
                    .focused($focused)
                    .onSubmit(commit)
            }
            .textFieldStyle(.roundedBorder)
            .font(.body.monospacedDigit())
            .autocorrectionDisabled()
            .textInputAutocapitalization(.characters)
        }
        .onAppear(perform: refresh)
        .onChange(of: point) { refresh() }
        .onChange(of: focused) { if !focused { commit() } }
    }

    private func refresh() {
        latText = CoordFormat.lat(point.lat)
        lonText = CoordFormat.lon(point.lon)
    }

    private func commit() {
        if let la = CoordFormat.parse(latText, isLatitude: true),
           let lo = CoordFormat.parse(lonText, isLatitude: false) {
            if la != point.lat || lo != point.lon { point = GeoPoint(lat: la, lon: lo) }
        }
        refresh()
    }
}

/// GMT date/time picker.
struct ZuluDatePicker: View {
    var title: String
    @Binding var date: Date
    var body: some View {
        DatePicker(title, selection: $date, displayedComponents: [.date, .hourAndMinute])
            .environment(\.timeZone, TimeZone(identifier: "UTC")!)
    }
}

/// Numeric field with unit suffix.
struct NumberField: View {
    var title: String
    @Binding var value: Double
    var unit: String = ""
    var digits: Int = 2

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 4) {
                TextField(title, value: $value, format: .number.precision(.fractionLength(0...digits)))
                    .multilineTextAlignment(.trailing)
                    .keyboardType(.decimalPad)
                    .frame(maxWidth: 110)
                if !unit.isEmpty { Text(unit).foregroundStyle(.secondary).frame(minWidth: 28, alignment: .leading) }
            }
        }
    }
}

struct IntField: View {
    var title: String
    @Binding var value: Int
    var range: ClosedRange<Int> = 0...100_000
    var body: some View {
        Stepper(value: $value, in: range) {
            LabeledContent(title, value: "\(value)")
        }
    }
}

struct ColorChoice: View {
    var title = "Colour"
    @Binding var name: String
    var body: some View {
        Picker(title, selection: $name) {
            ForEach(Catalog.palette, id: \.self) { c in
                Text(c.capitalized).tag(c)
            }
        }
    }
}

struct StatusLight: View {
    var status: ForceAvailability
    var body: some View {
        Image(systemName: "circle.fill")
            .foregroundStyle(color)
            .font(.caption2)
            .accessibilityLabel(text)
            .help(text)
    }
    var color: Color {
        switch status {
        case .notSelected: .gray.opacity(0.4)
        case .unavailable: .red
        case .partial: .yellow
        case .available: .green
        }
    }
    var text: String {
        switch status {
        case .notSelected: "Not used"
        case .unavailable: "No data available"
        case .partial: "Data available for part of the drift"
        case .available: "Data available"
        }
    }
}

extension Double {
    var nm: String { String(format: "%.2f NM", self) }
}

/// Empty-state used by managers when no scenario is loaded.
struct NoScenarioView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        ContentUnavailableView {
            Label("No scenario", systemImage: "lifepreserver")
        } description: {
            Text("Start a new case or load an existing scenario.")
        } actions: {
            Button("New Case…") { model.showNewCase = true }.buttonStyle(.borderedProminent)
            Button("Load Scenario…") { model.showCaseBrowser = true }
        }
    }
}
