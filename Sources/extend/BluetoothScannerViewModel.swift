import Foundation
import CoreBluetooth

// High-level phase of the scanner UI
enum ScannerPhase {
    case scanning
    case pairing
}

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

    // Which screen we’re on
    @Published var phase: ScannerPhase = .scanning

    private var centralManager: CBCentralManager!
    private var foundPeripheral: CBPeripheral?

    override init() {
        super.init()
        // nil queue = main queue, which matches @MainActor expectations
        centralManager = CBCentralManager(delegate: self, queue: nil)
    }

    // MARK: - Public API

    func restartScan() {
        phase = .scanning
        isFound = false
        foundPeripheralID = nil
        foundPeripheralName = nil
        foundPeripheral = nil

        if bluetoothState == .poweredOn {
            startScan()
        } else {
            statusMessage = "Waiting for Bluetooth to power on…"
        }
    }

    func startPairing() {
        guard let peripheral = foundPeripheral else {
            statusMessage = "No device to pair with."
            return
        }

        statusMessage = "Connecting to \(foundPeripheralName ?? "device")…"

        // This will trigger the iOS system pairing dialog
        // if the Pi requires a passkey / bonding.
        centralManager.connect(peripheral, options: nil)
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
        foundPeripheral = nil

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
            if phase == .scanning {
                statusMessage = "Bluetooth is on. Scanning…"
                startScan()
            }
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

    func centralManager(_ central: CBCentralManager,
                        didConnect peripheral: CBPeripheral) {
        statusMessage = "Connected to \(foundPeripheralName ?? "device")."
        // At this point, pairing should be completed if required.
        // Next steps later: discover services/characteristics here.
    }

    func centralManager(_ central: CBCentralManager,
                        didFailToConnect peripheral: CBPeripheral,
                        error: Error?) {
        statusMessage = "Failed to connect: \(error?.localizedDescription ?? "Unknown error")."
    }

    // MARK: - Helpers

    private func handleFound(_ peripheral: CBPeripheral, name: String) {
        isFound = true
        foundPeripheralID = peripheral.identifier.uuidString
        foundPeripheralName = name
        foundPeripheral = peripheral

        statusMessage = """
        Found device:
        \(name)
        ID: \(peripheral.identifier.uuidString)
        """

        stopScan()

        // After 2 seconds, move to pairing phase
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            guard let self else { return }
            self.phase = .pairing
        }
    }
}
