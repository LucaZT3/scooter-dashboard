import SwiftUI

// MARK: - Welche Elemente es gibt
enum WidgetKind: String, Codable, CaseIterable, Identifiable {
    case controllerTemp, motorTemp, battery, batteryTemp, voltage, current, power, minimap

    var id: String { rawValue }

    var title: String {
        switch self {
        case .controllerTemp: return "Controller"
        case .motorTemp:      return "Motor"
        case .battery:        return "Akku"
        case .batteryTemp:    return "Akku-Temperatur"
        case .voltage:        return "Spannung"
        case .current:        return "Strom"
        case .power:          return "Leistung"
        case .minimap:        return "Minimap"
        }
    }
}

/// Ein Element auf dem Dashboard: Breite in Spalten (von 10) und Höhe in Zeilen.
struct DashWidget: Codable, Identifiable, Equatable {
    var kind: WidgetKind
    var span: Int
    var rows: Int
    var id: String { kind.rawValue }
}

// MARK: - Speichern, Hinzufügen, Entfernen, Verschieben
final class DashboardLayoutStore: ObservableObject {
    static let columns = 10

    static let defaults: [DashWidget] = [
        DashWidget(kind: .controllerTemp, span: 3, rows: 2),
        DashWidget(kind: .motorTemp,      span: 4, rows: 2),
        DashWidget(kind: .battery,        span: 3, rows: 2),
        DashWidget(kind: .voltage,        span: 3, rows: 1),
        DashWidget(kind: .current,        span: 3, rows: 1),
        DashWidget(kind: .power,          span: 4, rows: 1),
        DashWidget(kind: .minimap,        span: 10, rows: 2)
    ]

    @Published var items: [DashWidget] {
        didSet { save() }
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: "dashboardLayout.v1"),
           let saved = try? JSONDecoder().decode([DashWidget].self, from: data) {
            items = saved
        } else {
            items = Self.defaults
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: "dashboardLayout.v1")
        }
    }

    var hidden: [WidgetKind] {
        WidgetKind.allCases.filter { kind in !items.contains { $0.kind == kind } }
    }

    func item(_ kind: WidgetKind) -> DashWidget? { items.first { $0.kind == kind } }

    func add(_ kind: WidgetKind) {
        guard item(kind) == nil else { return }
        switch kind {
        case .motorTemp: items.append(DashWidget(kind: kind, span: 4, rows: 2))
        case .minimap:   items.append(DashWidget(kind: kind, span: 10, rows: 2))
        case .controllerTemp, .battery: items.append(DashWidget(kind: kind, span: 3, rows: 2))
        default:         items.append(DashWidget(kind: kind, span: 3, rows: 1))
        }
    }

    func remove(_ kind: WidgetKind) { items.removeAll { $0.kind == kind } }

    func move(_ kind: WidgetKind, by d: Int) {
        guard let i = items.firstIndex(where: { $0.kind == kind }) else { return }
        let j = i + d
        guard items.indices.contains(j) else { return }
        items.swapAt(i, j)
    }

    func resize(_ kind: WidgetKind, span dS: Int = 0, rows dR: Int = 0) {
        guard let i = items.firstIndex(where: { $0.kind == kind }) else { return }
        items[i].span = min(max(items[i].span + dS, 2), Self.columns)
        items[i].rows = min(max(items[i].rows + dR, 1), 5)
    }

    func reset() { items = Self.defaults }
}

// MARK: - Raster, das die Elemente der Reihe nach füllt (kein Überlappen mehr)
struct SpanKey: LayoutValueKey { static let defaultValue = 1 }
struct RowsKey: LayoutValueKey { static let defaultValue = 1 }

struct TileFlowLayout: Layout {
    var columns = DashboardLayoutStore.columns
    var unit: CGFloat = 64
    var spacing: CGFloat = 10

    private func lineHeight(_ rows: Int) -> CGFloat {
        CGFloat(rows) * unit + CGFloat(max(rows - 1, 0)) * spacing
    }

    private func compute(width: CGFloat, subviews: Subviews) -> (rects: [CGRect], height: CGFloat) {
        let colW = (width - spacing * CGFloat(columns - 1)) / CGFloat(columns)
        var rects = [CGRect](repeating: .zero, count: subviews.count)
        var y: CGFloat = 0
        var col = 0
        var lineRows = 0

        for (i, sv) in subviews.enumerated() {
            let span = min(max(sv[SpanKey.self], 1), columns)
            let rows = max(sv[RowsKey.self], 1)
            if col + span > columns {
                y += lineHeight(lineRows) + spacing
                col = 0
                lineRows = 0
            }
            let w = colW * CGFloat(span) + spacing * CGFloat(span - 1)
            rects[i] = CGRect(x: CGFloat(col) * (colW + spacing), y: y,
                              width: w, height: lineHeight(rows))
            col += span
            lineRows = max(lineRows, rows)
        }
        let total = subviews.isEmpty ? 0 : y + lineHeight(lineRows)
        return (rects, total)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 360
        return CGSize(width: w, height: compute(width: w, subviews: subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = compute(width: bounds.width, subviews: subviews)
        for (i, sv) in subviews.enumerated() {
            let r = result.rects[i]
            sv.place(at: CGPoint(x: bounds.minX + r.minX, y: bounds.minY + r.minY),
                     proposal: ProposedViewSize(width: r.width, height: r.height))
        }
    }
}
