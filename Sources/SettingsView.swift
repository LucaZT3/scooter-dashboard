import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearance") private var appearance = "dark"
    @AppStorage("useMph") private var useMph = false
    @AppStorage("warnTemp") private var warnTemp = 120.0
    @AppStorage("gaugeMax") private var gaugeMax = 70.0
    @AppStorage("mapDistance") private var mapDistance = 300.0

    var body: some View {
        NavigationStack {
            Form {
                Section("Darstellung") {
                    Picker("Darstellung", selection: $appearance) {
                        Text("Schwarz").tag("dark")
                        Text("Weiß").tag("light")
                    }
                    .pickerStyle(.segmented)
                }
                Section("Einheit") {
                    Picker("Einheit", selection: $useMph) {
                        Text("km/h").tag(false)
                        Text("mph").tag(true)
                    }
                    .pickerStyle(.segmented)
                }
                Section("Anzeige") {
                    Stepper("Motor-Warnung ab \(Int(warnTemp)) °C", value: $warnTemp, in: 80...150, step: 5)
                    Stepper("Tacho-Maximum \(Int(gaugeMax)) km/h", value: $gaugeMax, in: 40...100, step: 10)
                    Stepper("Minimap-Zoom: \(Int(mapDistance)) m", value: $mapDistance, in: 100...1000, step: 50)
                }
            }
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.large)
            .toolbar { Button("Fertig") { dismiss() }.fontWeight(.semibold) }
        }
    }
}
