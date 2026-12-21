import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var scooter: ScooterManager
    @Environment(\.dismiss) private var dismiss
    @StateObject private var layout = DashboardLayoutStore()
    @AppStorage("useMph") private var useMph = false
    @AppStorage("warnTemp") private var warnTemp = 120.0
    @AppStorage("gaugeMax") private var gaugeMax = 70.0

    @State private var showSettings = false
    @State private var blinkOn = false
    @State private var editMode = false          // Schloss offen = Bearbeiten
    @State private var selected: WidgetKind?
    private let blinkTimer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    private var speed: Double { useMph ? scooter.data.speedKmh * 0.621371 : scooter.data.speedKmh }
    private var maxValue: Double { useMph ? (gaugeMax * 0.621371 / 5).rounded() * 5 : gaugeMax }

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()

            VStack(spacing: 0) {
                topBar

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        SpeedGauge(speed: speed, maxValue: maxValue).frame(height: 178)

                        Text("\(Int(speed.rounded()))")
                            .font(.system(size: 104, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                        Text(useMph ? "mph" : "km/h").font(.title3).foregroundStyle(.secondary)

                        TileFlowLayout {
                            ForEach(layout.items) { item in
                                widget(item)
                                    .layoutValue(key: SpanKey.self, value: item.span)
                                    .layoutValue(key: RowsKey.self, value: item.rows)
                            }
                        }
                        .padding(.top, 8)

                        if editMode { editExtras }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }

                if editMode, let kind = selected, let item = layout.item(kind) {
                    controlBar(for: item)
                }
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .onReceive(blinkTimer) { _ in blinkOn.toggle() }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    // MARK: Obere Leiste
    private var topBar: some View {
        HStack(spacing: 16) {
            Button {
                editMode.toggle()
                if !editMode { selected = nil }
            } label: {
                Image(systemName: editMode ? "lock.open.fill" : "lock.fill").font(.title2)
            }
            Spacer()
            if editMode {
                Text("Layout bearbeiten").font(.subheadline.weight(.semibold))
                Spacer()
            }
            Button { showSettings = true } label: { Image(systemName: "gearshape").font(.title2) }
            Button { scooter.disconnect(); dismiss() } label: { Image(systemName: "xmark.circle").font(.title) }
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    // MARK: Ein Element (mit Bearbeiten-Rahmen)
    @ViewBuilder
    private func widget(_ item: DashWidget) -> some View {
        let isSelected = selected == item.kind
        ZStack(alignment: .topLeading) {
            content(item.kind)
            if editMode {
                RoundedRectangle(cornerRadius: 14)
                    .stroke(isSelected ? Color.blue : Color.secondary.opacity(0.6),
                            style: StrokeStyle(lineWidth: isSelected ? 3 : 1, dash: [5, 4]))
                Button {
                    if selected == item.kind { selected = nil }
                    layout.remove(item.kind)
                } label: {
                    Image(systemName: "minus.circle.fill").font(.title2).foregroundStyle(.white, .red)
                }
                .padding(4)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { if editMode { selected = item.kind } }
    }

    @ViewBuilder
    private func content(_ kind: WidgetKind) -> some View {
        switch kind {
        case .controllerTemp:
            Tile(title: "Controller", value: temp(scooter.data.controllerTemp))
        case .motorTemp:
            MotorTile(temp: scooter.data.motorTemp, warnAt: warnTemp, blinkOn: blinkOn)
        case .battery:
            Tile(title: "Akku", value: "\(scooter.data.batteryPercent) %", sub: temp(scooter.data.batteryTemp))
        case .batteryTemp:
            Tile(title: "Akku-Temp.", value: temp(scooter.data.batteryTemp))
        case .voltage:
            Tile(title: "Spannung", value: String(format: "%.1f V", scooter.data.voltage))
        case .current:
            Tile(title: "Strom", value: String(format: "%.1f A", scooter.data.current))
        case .power:
            Tile(title: "Leistung", value: String(format: "%.0f W", scooter.data.powerWatt))
        case .minimap:
            MiniMapView()
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.3)))
        }
    }

    // MARK: Bearbeiten: Hinzufügen und Zurücksetzen
    private var editExtras: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(selected == nil ? "Tippe auf ein Element, um es zu ändern." : "Unten kannst du es vergrößern und verschieben.")
                .font(.footnote).foregroundStyle(.secondary)

            if !layout.hidden.isEmpty {
                Text("HINZUFÜGEN").font(.caption).tracking(1.5).foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], spacing: 8) {
                    ForEach(layout.hidden) { kind in
                        Button {
                            layout.add(kind)
                            selected = kind
                        } label: {
                            Label(kind.title, systemImage: "plus.circle.fill")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(Color(.secondarySystemBackground), in: Capsule())
                        }
                        .foregroundStyle(.primary)
                    }
                }
            }

            Button("Standard wiederherstellen") { selected = nil; layout.reset() }
                .font(.footnote).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
    }

    // MARK: Bearbeiten: Größe und Reihenfolge des gewählten Elements
    private func controlBar(for item: DashWidget) -> some View {
        VStack(spacing: 10) {
            Text(item.kind.title).font(.subheadline.bold())
            HStack(spacing: 18) {
                StepControl(label: "Breite",
                            minus: { layout.resize(item.kind, span: -1) },
                            plus:  { layout.resize(item.kind, span: 1) })
                StepControl(label: "Höhe",
                            minus: { layout.resize(item.kind, rows: -1) },
                            plus:  { layout.resize(item.kind, rows: 1) })
                HStack(spacing: 8) {
                    Button { layout.move(item.kind, by: -1) } label: { Image(systemName: "arrow.left.circle.fill") }
                    Button { layout.move(item.kind, by: 1) } label: { Image(systemName: "arrow.right.circle.fill") }
                }
                .font(.title2)
            }
        }
        .foregroundStyle(.primary)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial)
    }

    private func temp(_ t: Double?) -> String { t.map { String(format: "%.0f °C", $0) } ?? "–" }
}

struct StepControl: View {
    let label: String
    let minus: () -> Void
    let plus: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Button(action: minus) { Image(systemName: "minus.circle.fill") }
            Button(action: plus) { Image(systemName: "plus.circle.fill") }
        }
        .font(.title2)
    }
}

// MARK: - Kacheln
struct Tile: View {
    let title: String
    let value: String
    var sub: String? = nil

    var body: some View {
        VStack(spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title2.bold()).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
            if let sub { Text(sub).font(.caption2).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
    }
}

struct MotorTile: View {
    let temp: Double?
    let warnAt: Double
    let blinkOn: Bool

    private var hot: Bool { (temp ?? 0) >= warnAt }
    private var iconColor: Color { hot ? (blinkOn ? .red : .gray) : .gray }
    private var tempText: String { temp.map { String(format: "%.0f °C", $0) } ?? "–" }

    var body: some View {
        GeometryReader { g in
            Group {
                if g.size.height < 100 {
                    HStack(spacing: 8) {
                        icon(26)
                        Text(tempText).font(.system(size: 26, weight: .heavy, design: .rounded))
                            .monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
                    }
                } else {
                    VStack(spacing: 4) {
                        icon(34)
                        Text(tempText).font(.system(size: 36, weight: .heavy, design: .rounded))
                            .monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
                        Text(hot ? "Pause machen" : "Motor").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.red, lineWidth: hot ? 2 : 0))
    }

    private func icon(_ size: CGFloat) -> some View {
        MotorIcon()
            .stroke(iconColor, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
    }
}

struct MotorIcon: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 32
        var p = Path()
        p.addRoundedRect(in: CGRect(x: 7 * s, y: 9 * s, width: 14 * s, height: 14 * s),
                         cornerSize: CGSize(width: 2.5 * s, height: 2.5 * s))
        for x in [11.0, 15.0] { p.move(to: CGPoint(x: x * s, y: 9 * s)); p.addLine(to: CGPoint(x: x * s, y: 23 * s)) }
        p.move(to: CGPoint(x: 21 * s, y: 16 * s)); p.addLine(to: CGPoint(x: 27 * s, y: 16 * s))
        p.move(to: CGPoint(x: 7 * s, y: 13 * s));  p.addLine(to: CGPoint(x: 4 * s, y: 13 * s))
        p.move(to: CGPoint(x: 7 * s, y: 19 * s));  p.addLine(to: CGPoint(x: 4 * s, y: 19 * s))
        return p
    }
}
