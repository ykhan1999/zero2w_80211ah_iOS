import Foundation
import CoreBluetooth

@MainActor
class BluetoothViewModel: NSObject, ObservableObject, @preconcurrency CBCentralManagerDelegate {
    @Published var devices: [DiscoveredDevice] = []
    @Published var isScanning: Bool = false
    @Published var bluetoothState: CBManagerState = .unknown

    private var centralManager: CBCentralManager!

    override init() {
        super.init()
        // nil queue -> main queue (matches @MainActor)
        centralManager = CBCentralManager(delegate: self, queue: nil)
    }

    // MARK: - Public API

    func startScanning() {
        guard bluetoothState == .poweredOn else { return }
        guard !isScanning else { return }

        devices.removeAll()
        centralManager.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
        )
        isScanning = true
    }

    func stopScanning() {
        guard isScanning else { return }
        centralManager.stopScan()
        isScanning = false
    }

    // MARK: - CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetoothState = central.state

        if central.state == .poweredOn {
            startScanning()
        } else {
            isScanning = false
        }
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String : Any],
                        rssi RSSI: NSNumber) {

        let name = peripheral.name
            ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String)
            ?? "Unknown"
        let id = peripheral.identifier

        if let index = devices.firstIndex(where: { $0.id == id }) {
            devices[index].rssi = RSSI.intValue
            devices[index].name = name
        } else {
            let device = DiscoveredDevice(id: id, name: name, rssi: RSSI.intValue)
            devices.append(device)
        }
    }
}

struct DiscoveredDevice: Identifiable, Equatable {
    let id: UUID
    var name: String
    var rssi: Int
}
