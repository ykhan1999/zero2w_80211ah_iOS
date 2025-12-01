import Foundation
import CoreBluetooth

@MainActor
class BluetoothScannerViewModel: NSObject,
                                 ObservableObject,
                                 @preconcurrency CBCentralManagerDelegate {

    // The advertised BLE name we’re looking for
    let targetName = "rpi_zero2w_unnamed"

    @Published var bluetoothState: CBManagerState = .unknown
    @Published var isScanning: Bool = false
    @Published var isFound: Bool = false
    @Published var statusMessage: String = "Initializing Bluetooth…"

    // For UI/debugging: store the last-found peripheral ID and name
    @Published var foundPeripheralID: String?
    @Published var foundPeripheralName: String?

    private var centralManager: CBCentralManager!

    override init() {
        super.init()
        // nil queue = main queue, which matches @MainActor expectations
        centralManager = CBCentralManager(delegate: self, queue: nil)
    }

    // MARK: - Public API

    func restartScan() {
        isFound = false
        foundPeripheralID = nil
        foundPeripheralName = nil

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
        foundPeripheralID = nil
        foundPeripheralName = nil

        statusMessage = """
        Scanning for peripherals…
        Looking for name:
        \(targetName)
        """

        // Scan ALL peripherals; we filter by name in didDiscover
        centralManager.scanForPeripherals(
            withServices: nil,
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

        // 1. Check advertised local name (best source)
        if let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String,
           name == targetName {
            print("FOUND via advertised local name:", name, peripheral.identifier)
            handleFound(peripheral, name: name)
            return
        }

        // 2. Fallback: some devices expose only peripheral.name
        if let name = peripheral.name,
           name == targetName {
            print("FOUND via peripheral.name:", name, peripheral.identifier)
            handleFound(peripheral, name: name)
            return
        }

        // Otherwise ignore and keep scanning
    }

    // MARK: - Helpers

    private func handleFound(_ peripheral: CBPeripheral, name: String) {
        isFound = true
        foundPeripheralID = peripheral.identifier.uuidString
        foundPeripheralName = name

        statusMessage = """
        Found device:
        \(name)
        ID: \(peripheral.identifier.uuidString)
        """

        stopScan()
    }
}
