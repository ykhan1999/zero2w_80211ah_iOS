import Foundation
import CoreBluetooth

// High-level phase of the scanner UI
enum ScannerPhase {
    case scanning
    case pairing
}

// Model for a saved device shown on the dashboard
struct SavedDevice: Identifiable, Codable, Hashable {
    let id: String            // peripheral.identifier.uuidString
    var name: String          // mutable so we can update if needed
    var subtitle: String?     // e.g. "Last seen: …"
    var lastConnected: Date?
}

@MainActor
class BluetoothScannerViewModel: NSObject,
                                 ObservableObject,
                                 @preconcurrency CBCentralManagerDelegate {

    // The advertised BLE name we’re looking for
    let targetName = "rpi_zero2w_unnamed"

    // MARK: - Published UI State

    @Published var bluetoothState: CBManagerState = .unknown
    @Published var isScanning: Bool = false
    @Published var isFound: Bool = false
    @Published var statusMessage: String = "Initializing Bluetooth…"

    // For UI/debugging: store the last-found peripheral ID and name
    @Published var foundPeripheralID: String?
    @Published var foundPeripheralName: String?

    // Which scanner screen we’re on
    @Published var phase: ScannerPhase = .scanning

    // Devices shown on the dashboard
    @Published var savedDevices: [SavedDevice] = []

    // Pairing + current device for the wizard / stats
    @Published var isPaired: Bool = false
    @Published var currentDevice: SavedDevice?

    // MARK: - Private

    private var centralManager: CBCentralManager!
    private var foundPeripheral: CBPeripheral?

    private let savedDevicesKey = "Zero2W_SavedDevices"

    override init() {
        super.init()
        // nil queue = main queue, which matches @MainActor expectations
        centralManager = CBCentralManager(delegate: self, queue: nil)
        loadSavedDevices()
    }

    // MARK: - Public API

    func restartScan() {
        phase = .scanning
        isFound = false
        foundPeripheralID = nil
        foundPeripheralName = nil
        foundPeripheral = nil

        // reset pairing state when starting over
        isPaired = false
        currentDevice = nil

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

    /// Optionally used if you later want to re-connect via Bluetooth.
    func connect(to savedDevice: SavedDevice) {
        guard bluetoothState == .poweredOn else {
            statusMessage = "Bluetooth is not powered on."
            return
        }

        guard let uuid = UUID(uuidString: savedDevice.id) else {
            statusMessage = "Saved device ID is invalid."
            return
        }

        statusMessage = "Reconnecting to \(savedDevice.name)…"

        isPaired = false
        currentDevice = savedDevice
        phase = .pairing

        // Try to retrieve an existing instance of the peripheral
        let peripherals = centralManager.retrievePeripherals(withIdentifiers: [uuid])

        if let peripheral = peripherals.first {
            foundPeripheral = peripheral
            foundPeripheralID = peripheral.identifier.uuidString
            foundPeripheralName = savedDevice.name
            centralManager.connect(peripheral, options: nil)
        } else {
            // If we can't retrieve it directly, fall back to scanning
            phase = .scanning
            restartScan()
        }
    }

    @MainActor
    func deleteDevice(_ device: SavedDevice) {
        savedDevices.removeAll { $0.id == device.id }
        saveSavedDevices()

        if currentDevice?.id == device.id {
            currentDevice = nil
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

    // MARK: - Persistence

    private func loadSavedDevices() {
        let defaults = UserDefaults.standard
        guard let data = defaults.data(forKey: savedDevicesKey) else {
            return
        }
        do {
            let decoded = try JSONDecoder().decode([SavedDevice].self, from: data)
            savedDevices = decoded
        } catch {
            print("Failed to decode saved devices:", error)
        }
    }

    private func saveSavedDevices() {
        let defaults = UserDefaults.standard
        do {
            let data = try JSONEncoder().encode(savedDevices)
            defaults.set(data, forKey: savedDevicesKey)
        } catch {
            print("Failed to encode saved devices:", error)
        }
    }

    private func addOrUpdateSavedDevice(id: String, name: String) {
        let now = Date()
        if let index = savedDevices.firstIndex(where: { $0.id == id }) {
            var existing = savedDevices[index]
            existing.name = name
            existing.lastConnected = now
            savedDevices[index] = existing
        } else {
            let device = SavedDevice(
                id: id,
                name: name,
                subtitle: nil,
                lastConnected: now
            )
            savedDevices.append(device)
        }

        saveSavedDevices()
    }

    // MARK: - CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetoothState = central.state

        switch central.state {
        case .poweredOn:
            // No auto-scan; wait for the user
            statusMessage = "Bluetooth is on. Ready to scan."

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

        // Persist as a saved device for the dashboard
        if let id = foundPeripheralID,
           let name = foundPeripheralName {
            addOrUpdateSavedDevice(id: id, name: name)
            currentDevice = savedDevices.first(where: { $0.id == id })
        }

        // Mark pairing complete so the UI can start the wizard
        isPaired = true

        // At this point, pairing should be completed if required.
        // Later you can discover services/characteristics here.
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
