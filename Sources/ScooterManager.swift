import Foundation
import CoreBluetooth
import Combine

struct ScooterData {
    var speedKmh: Double = 0
    var batteryPercent: Int = 0
    var voltage: Double = 0
    var current: Double = 0
    var motorTemp: Double? = nil        // nicht jedes Segway-Modell meldet das
    var controllerTemp: Double? = nil
    var batteryTemp: Double? = nil
    var powerWatt: Double { voltage * current }
}

struct FoundScooter: Identifiable {
    let id: UUID
    let name: String
    let rssi: Int
    let peripheral: CBPeripheral?
}

final class ScooterManager: NSObject, ObservableObject {
    @Published var found: [FoundScooter] = []
    @Published var data = ScooterData()
    @Published var isScanning = false
    @Published var isConnected = false
    @Published var statusText = "Bereit"
    @Published var demoMode = false

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var demoTimer: Timer?
    private var pollTimer: Timer?
    private var txChar: CBCharacteristic?

    // Nordic UART Service (Ninebot/Xiaomi-Familie)
    private let serviceUUID = CBUUID(string: "6E400001-B5A3-F393-E0A9-E50E24DCCA9E")
    private let txUUID      = CBUUID(string: "6E400002-B5A3-F393-E0A9-E50E24DCCA9E")
    private let rxUUID      = CBUUID(string: "6E400003-B5A3-F393-E0A9-E50E24DCCA9E")

    @Published var showAllDevices = false

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: Scan
    func startScan() {
        guard central.state == .poweredOn else { statusText = "Bluetooth ist aus"; return }
        found.removeAll()
        isScanning = true
        statusText = "Suche Roller …"
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    }

    func stopScan() {
        central.stopScan()
        isScanning = false
    }

    private func looksLikeSegway(_ name: String) -> Bool {
        let n = name.lowercased()
        return n.contains("ninebot") || n.contains("segway") || n.hasPrefix("nb") || n.hasPrefix("ns")
    }

    // MARK: Verbinden
    func connect(_ scooter: FoundScooter) {
        guard let p = scooter.peripheral else { return }
        stopScan()
        statusText = "Verbinde mit \(scooter.name) …"
        peripheral = p
        p.delegate = self
        central.connect(p)
    }

    func disconnect() {
        pollTimer?.invalidate()
        demoTimer?.invalidate()
        if let p = peripheral { central.cancelPeripheralConnection(p) }
        isConnected = false
        demoMode = false
        data = ScooterData()
        statusText = "Getrennt"
    }

    // MARK: Demo-Modus (Testdaten)
    func startDemo() {
        demoMode = true
        isConnected = true
        statusText = "Demo-Modus"
        var t = 0.0
        demoTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            guard let self else { return }
            t += 0.2
            self.data = ScooterData(
                speedKmh: max(0, 24 + 18 * sin(t / 4)),
                batteryPercent: max(5, 87 - Int(t / 20)),
                voltage: 40.2 + sin(t / 6),
                current: 3 + 2 * sin(t / 4),
                motorTemp: 102 + 23 * sin(t / 10),
                controllerTemp: 54 + 4 * sin(t / 25),
                batteryTemp: 29 + 2 * sin(t / 40)
            )
        }
    }
}

// MARK: - CoreBluetooth
extension ScooterManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        statusText = central.state == .poweredOn ? "Bereit" : "Bluetooth nicht verfügbar"
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? ""
        guard !name.isEmpty else { return }
        guard showAllDevices || looksLikeSegway(name) else { return }
        guard !found.contains(where: { $0.id == peripheral.identifier }) else { return }
        found.append(FoundScooter(id: peripheral.identifier, name: name, rssi: RSSI.intValue, peripheral: peripheral))
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        isConnected = true
        statusText = "Verbunden"
        peripheral.discoverServices([serviceUUID])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        statusText = "Verbindung fehlgeschlagen"
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        isConnected = false
        statusText = "Verbindung verloren"
    }
}

extension ScooterManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        peripheral.services?.forEach { peripheral.discoverCharacteristics([txUUID, rxUUID], for: $0) }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for c in service.characteristics ?? [] {
            if c.uuid == rxUUID { peripheral.setNotifyValue(true, for: c) }
            if c.uuid == txUUID { txChar = c }
        }
        // Abfrage regelmäßig senden (siehe TODO unten)
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.requestData()
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let bytes = characteristic.value else { return }
        parse(bytes)
    }

    // TODO: Hier kommt das modellspezifische Segway-Protokoll hin.
    // Ältere Modelle: Anfrage-Pakete schicken und Antwort-Register auslesen
    // (Geschwindigkeit, Akku, Spannung, Strom, Temperaturen).
    // Neuere Modelle: erst Authentifizierung/Verschlüsselung, dann dasselbe.
    private func requestData() {
        guard let p = peripheral, let tx = txChar else { return }
        _ = p; _ = tx
        // p.writeValue(Data([...]), for: tx, type: .withoutResponse)
    }

    private func parse(_ bytes: Data) {
        // TODO: bytes -> data.speedKmh, data.batteryPercent, ...
    }
}
