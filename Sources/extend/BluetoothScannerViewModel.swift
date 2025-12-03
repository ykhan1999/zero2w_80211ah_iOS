import Foundation
import CoreBluetooth

// MARK: - High-level scanner phase

enum ScannerPhase {
    case scanning
    case pairing
}

// MARK: - Models

// Device saved for dashboard
struct SavedDevice: Identifiable, Codable, Hashable {
    let id: String            // peripheral.identifier.uuidString
    var name: String          // mutable so we can update if needed
    var subtitle: String?     // e.g. "Last seen: …"
    var lastConnected: Date?
}

// Device discovered during scan
struct ScanResult: Identifiable, Hashable {
    let id: String            // peripheral.identifier.uuidString
    let name: String
}

// MARK: - ViewModel

@MainActor
class BluetoothScannerViewModel: NSObject,
                                 ObservableObject,
                                 @preconcurrency CBCentralManagerDelegate,
                                 @preconcurrency CBPeripheralDelegate {

    // The advertised BLE name we’re looking for
    let targetName = "rpi_zero2w_unnamed"

    // MARK: - Config + Stats Service UUIDs (Pi firmware should implement these)

    // Service — must match your PRIMARY_SERVICE = 1234567800001000800000805F9B34FB
    private let configServiceUUID = CBUUID(string: "12345678-0000-1000-8000-00805F9B34FB")

    // Config characteristics — match LECHAR UUID=0001 .. 0006 & 0007 in your config
    private let roleCharUUID         = CBUUID(string: "0001")  // Role
    private let optCharUUID          = CBUUID(string: "0002")  // Optimization
    private let homeSSIDCharUUID     = CBUUID(string: "0003")  // HomeSSID
    private let homePassCharUUID     = CBUUID(string: "0004")  // HomePass
    private let hotspotSSIDCharUUID  = CBUUID(string: "0005")  // HotspotSSID
    private let hotspotPassCharUUID  = CBUUID(string: "0006")  // HotspotPass
    private let applyCharUUID        = CBUUID(string: "0007")  // Apply

    // Stats characteristics — match LECHAR UUID=0008 .. 000B in your config
    private let linkStatusCharUUID   = CBUUID(string: "0008")  // LinkStatus
    private let rssiCharUUID         = CBUUID(string: "0009")  // RSSI
    private let dataRateCharUUID     = CBUUID(string: "000A")  // DataRate
    private let channelCharUUID      = CBUUID(string: "000B")  // Channel

    // MARK: - Published UI State

    @Published var bluetoothState: CBManagerState = .unknown
    @Published var isScanning: Bool = false
    @Published var isFound: Bool = false
    @Published var statusMessage: String = "Initializing Bluetooth…"

    // Last-selected peripheral info
    @Published var foundPeripheralID: String?
    @Published var foundPeripheralName: String?

    // Which scanner screen we’re on
    @Published var phase: ScannerPhase = .scanning

    // Dashboard devices
    @Published var savedDevices: [SavedDevice] = []

    // Pairing + current device for wizard / stats
    @Published var isPaired: Bool = false
    @Published var currentDevice: SavedDevice?

    // Devices discovered during scanning
    @Published var discoveredDevices: [ScanResult] = []

    // Config discovery + confirmation
    @Published var isConfigReady: Bool = false
    @Published var configConfirmed: Bool = false

    // Stats (read from BLE)
    @Published var linkStatus: String = "Unknown"
    @Published var rssi: Int?
    @Published var dataRateMbps: Double?
    @Published var channelDescription: String?

    // MARK: - Private

    private var centralManager: CBCentralManager!
    private var foundPeripheral: CBPeripheral?

    private var configCharacteristics: [CBUUID: CBCharacteristic] = [:]
    private var discoveredPeripherals: [String: CBPeripheral] = [:]

    private let savedDevicesKey = "Zero2W_SavedDevices"
    private var waitingForConfigConfirmation: Bool = false

    // MARK: - Init

    override init() {
        super.init()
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
        discoveredDevices.removeAll()
        discoveredPeripherals.removeAll()

        isPaired = false
        currentDevice = nil
        isConfigReady = false
        configCharacteristics.removeAll()
        configConfirmed = false
        waitingForConfigConfirmation = false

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

        let peripherals = centralManager.retrievePeripherals(withIdentifiers: [uuid])

        if let peripheral = peripherals.first {
            foundPeripheral = peripheral
            foundPeripheralID = peripheral.identifier.uuidString
            foundPeripheralName = savedDevice.name
            peripheral.delegate = self

            configCharacteristics.removeAll()
            isConfigReady = false
            configConfirmed = false
            waitingForConfigConfirmation = false

            centralManager.connect(peripheral, options: nil)
        } else {
            phase = .scanning
            restartScan()
        }
    }

    func deleteDevice(_ device: SavedDevice) {
        savedDevices.removeAll { $0.id == device.id }
        saveSavedDevices()

        if currentDevice?.id == device.id {
            currentDevice = nil
        }
    }

    /// Called when user taps a device from scan results.
    func selectScanResult(_ result: ScanResult) {
        guard let peripheral = discoveredPeripherals[result.id] else {
            statusMessage = "Unable to re-find device. Try rescanning."
            return
        }

        foundPeripheral = peripheral
        foundPeripheralID = peripheral.identifier.uuidString
        foundPeripheralName = result.name
        isFound = true

        stopScan()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.phase = .pairing
        }
    }

    /// Write wizard configuration values to BLE characteristics
    /// and request a read-back confirmation.
    func applyConfiguration(role: DeviceRole?,
                            optimization: OptimizationPreference?,
                            homeSSID: String,
                            homePassword: String,
                            hotspotSSID: String,
                            hotspotPassword: String) {

        guard let peripheral = foundPeripheral else {
            statusMessage = "No connected device to configure."
            return
        }

        guard isConfigReady else {
            statusMessage = "Configuration not ready yet. Please wait a moment."
            return
        }

        statusMessage = "Writing configuration…"

        // Map enums to bytes
        let roleByte: UInt8
        switch role {
        case .transmitter:
            roleByte = 0x00
        case .receiver:
            roleByte = 0x01
        case .none:
            roleByte = 0x00
        }

        let optByte: UInt8
        switch optimization {
        case .distance:
            optByte = 0x00
        case .speed:
            optByte = 0x01
        case .none:
            optByte = 0x00
        }

        let homeSSIDData    = homeSSID.data(using: .utf8) ?? Data()
        let homePassData    = homePassword.data(using: .utf8) ?? Data()
        let hotspotSSIDData = hotspotSSID.data(using: .utf8) ?? Data()
        let hotspotPassData = hotspotPassword.data(using: .utf8) ?? Data()

        func write(_ uuid: CBUUID, data: Data) {
            guard let char = configCharacteristics[uuid] else { return }
            peripheral.writeValue(data, for: char, type: .withResponse)
        }

        // Role + optimization
        write(roleCharUUID, data: Data([roleByte]))
        write(optCharUUID, data: Data([optByte]))

        // Network fields
        write(homeSSIDCharUUID, data: homeSSIDData)
        write(homePassCharUUID, data: homePassData)
        write(hotspotSSIDCharUUID, data: hotspotSSIDData)
        write(hotspotPassCharUUID, data: hotspotPassData)

        // Apply trigger
        if let applyChar = configCharacteristics[applyCharUUID] {
            peripheral.writeValue(Data([0x01]), for: applyChar, type: .withResponse)
        }

        // Now wait for read-back confirmation
        waitingForConfigConfirmation = true
        configConfirmed = false
        statusMessage = "Configuration sent. Waiting for device to confirm…"

        readBackConfig(peripheral: peripheral)
    }

    // MARK: - Internal scan helpers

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
        discoveredDevices.removeAll()
        discoveredPeripherals.removeAll()

        statusMessage = """
        Scanning for peripherals…
        Looking for name:
        \(targetName)
        """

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

        // 1. Check advertised local name
        if let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String,
           name == targetName {
            handleDiscovered(peripheral: peripheral, name: name)
            return
        }

        // 2. Fallback: peripheral.name
        if let name = peripheral.name,
           name == targetName {
            handleDiscovered(peripheral: peripheral, name: name)
            return
        }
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

        configCharacteristics.removeAll()
        isConfigReady = false
        configConfirmed = false
        waitingForConfigConfirmation = false

        peripheral.delegate = self
        peripheral.discoverServices([configServiceUUID])

        // Pairing done from iOS standpoint; wizard can start
        isPaired = true
    }

    func centralManager(_ central: CBCentralManager,
                        didFailToConnect peripheral: CBPeripheral,
                        error: Error?) {
        statusMessage = "Failed to connect: \(error?.localizedDescription ?? "Unknown error")."
    }

    // MARK: - CBPeripheralDelegate

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error = error {
            statusMessage = "Error discovering services: \(error.localizedDescription)"
            return
        }

        guard let services = peripheral.services else { return }

        for service in services where service.uuid == configServiceUUID {
            statusMessage = "Found config service, discovering characteristics…"
            peripheral.discoverCharacteristics(
                [
                    roleCharUUID,
                    optCharUUID,
                    homeSSIDCharUUID,
                    homePassCharUUID,
                    hotspotSSIDCharUUID,
                    hotspotPassCharUUID,
                    applyCharUUID,
                    linkStatusCharUUID,
                    rssiCharUUID,
                    dataRateCharUUID,
                    channelCharUUID
                ],
                for: service
            )
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didDiscoverCharacteristicsFor service: CBService,
                    error: Error?) {
        if let error = error {
            statusMessage = "Error discovering characteristics: \(error.localizedDescription)"
            return
        }

        guard let chars = service.characteristics else { return }

        for c in chars {
            configCharacteristics[c.uuid] = c
        }

        if configCharacteristics[applyCharUUID] != nil {
            isConfigReady = true
            statusMessage = "Configuration channel ready."
        }

        // Pull initial stats if possible
        refreshStats(peripheral: peripheral)
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        if let error = error {
            statusMessage = "Read error: \(error.localizedDescription)"
            return
        }

        guard let data = characteristic.value else { return }

        switch characteristic.uuid {

        // Config echo-back
        case roleCharUUID:
            if waitingForConfigConfirmation {
                configConfirmed = true
                waitingForConfigConfirmation = false
                statusMessage = "Configuration confirmed by device."
            }

        case optCharUUID,
             homeSSIDCharUUID,
             homePassCharUUID,
             hotspotSSIDCharUUID,
             hotspotPassCharUUID:
            if waitingForConfigConfirmation {
                configConfirmed = true
                waitingForConfigConfirmation = false
                statusMessage = "Configuration confirmed by device."
            }

        // Stats
        case linkStatusCharUUID:
            if let byte = data.first {
                if byte == 0x00 {
                    linkStatus = "Disconnected"
                } else if byte == 0x01 {
                    linkStatus = "Connected"
                } else {
                    linkStatus = "Unknown (\(byte))"
                }
            }

        case rssiCharUUID:
            if let raw = data.first {
                // Interpret as signed Int8 in dBm
                let signed = Int(Int8(bitPattern: raw))
                rssi = signed
            }

        case dataRateCharUUID:
            if data.count >= 2 {
                // uint16, units of 0.1 Mbps
                let value = UInt16(data[0]) | (UInt16(data[1]) << 8)
                dataRateMbps = Double(value) / 10.0
            }

        case channelCharUUID:
            if let str = String(data: data, encoding: .utf8), !str.isEmpty {
                channelDescription = str
            }

        default:
            break
        }
    }

    // MARK: - Helpers

    private func handleDiscovered(peripheral: CBPeripheral, name: String) {
        let idString = peripheral.identifier.uuidString

        discoveredPeripherals[idString] = peripheral

        if !discoveredDevices.contains(where: { $0.id == idString }) {
            let result = ScanResult(id: idString, name: name)
            discoveredDevices.append(result)
        }

        statusMessage = "Found \(discoveredDevices.count) device(s). Tap one to continue."
    }

    private func readBackConfig(peripheral: CBPeripheral) {
        let uuids: [CBUUID] = [
            roleCharUUID,
            optCharUUID,
            homeSSIDCharUUID,
            homePassCharUUID,
            hotspotSSIDCharUUID,
            hotspotPassCharUUID
        ]
        for uuid in uuids {
            if let char = configCharacteristics[uuid] {
                peripheral.readValue(for: char)
            }
        }
    }

    private func refreshStats(peripheral: CBPeripheral) {
        let uuids: [CBUUID] = [
            linkStatusCharUUID,
            rssiCharUUID,
            dataRateCharUUID,
            channelCharUUID
        ]
        for uuid in uuids {
            if let char = configCharacteristics[uuid] {
                peripheral.readValue(for: char)
            }
        }
    }
}
