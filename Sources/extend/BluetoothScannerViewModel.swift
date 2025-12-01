import Foundation
import CoreBluetooth

@MainActor
class BluetoothScannerViewModel: NSObject,
                                 ObservableObject,
                                 @preconcurrency CBCentralManagerDelegate {

    // Target service UUID (128-bit)
    let targetServiceUUID = CBUUID(string: "0000FF00-0000-1000-8000-00805F9B34FB")

    @Published var bluetoothState: CBManagerState = .unknown
    @Published var isScanning: Bool = false
    @Published var isFound: Bool = false
    @Published var statusMessage: String = "Initializing Bluetooth…"

    private var centralManager: CBCentralManager!

    override init() {
        super.init()
        centralManager = CBCentralManager(delegate: self, queue: nil) // main queue
    }

    // MARK: - Public API

    func restartScan() {
        isFound = false

        if bluetoothState == .poweredOn {
            startScan()
        } else {
            statusMessage = "Waiting for Bluetooth to power on…"
        }
    }

    // MARK: - Internal

    private func startScan() {
        guard bluetoothState == .poweredOn else {
            statusMessage = "Bluetooth is not powered on."
            return
        }

        if isScanning {
            centralManager.stopScan()
        }

        isFound = false
        statusMessage = "Scanning for service\n\(targetServiceUUID.uuidString)…"

        // Scan only for peripherals advertising the target service
        centralManager.scanForPeripherals(
            withServices: [targetServiceUUID],
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
        )
        isScanning = true
    }

    private func stopScan() {
        guard isScanning else { return }
        centralManager.stopScan()
        isScanning = false
    }

    // MARK: - CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetoothState = central.state

        switch central.state {
        case .poweredOn:
            statusMessage = "Bluetooth is on. Scanning…"
            startScan()
        case .poweredOff:
            statusMessage = "Bluetooth is off. Turn it on in Settings."
            stopScan()
        case .unauthorized:
            statusMessage = "Bluetooth permission denied."
            stopScan()
        case .unsupported:
            statusMessage = "Bluetooth unsupported on this device."
            stopScan()
        case .resetting:
            statusMessage = "Bluetooth resetting…"
        case .unknown:
            fallthrough
        @unknown default:
            statusMessage = "Bluetooth state unknown."
        }
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String : Any],
                        rssi RSSI: NSNumber) {

        // Extra defensive check: verify the service is in the advertised list
        if let uuids = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID],
           uuids.contains(targetServiceUUID) {

            isFound = true
            statusMessage = "Found device advertising\n\(targetServiceUUID.uuidString)"
            stopScan()
        }
    }
}
