import SwiftUI
import CoreBluetooth

// MARK: - App Navigation

enum MainScreen {
    case dashboard
    case scanning
    case pairing
    case setupMode
    case setupOptimization
    case setupNetwork
    case applyingConfig
    case deviceDashboard
}

enum DeviceRole: String {
    case transmitter
    case receiver
}

enum OptimizationPreference: String {
    case distance
    case speed
}

struct ContentView: View {
    @EnvironmentObject var scanner: BluetoothScannerViewModel

    @State private var mainScreen: MainScreen = .dashboard

    // Wizard state
    @State private var selectedRole: DeviceRole?
    @State private var optimization: OptimizationPreference?
    @State private var homeSSID: String = ""
    @State private var homePassword: String = ""
    @State private var hotspotSSID: String = ""
    @State private var hotspotPassword: String = ""

    var body: some View {
        ZStack {
            Color.blue.opacity(0.85)
                .ignoresSafeArea()

            Group {
                switch mainScreen {
                case .dashboard:
                    DashboardView(
                        mainScreen: $mainScreen,
                        onOpenDevice: { device in
                            scanner.currentDevice = device
                            mainScreen = .deviceDashboard
                        },
                        onResetDevice: { device in
                            scanner.currentDevice = device

                            selectedRole = nil
                            optimization = nil
                            homeSSID = ""
                            homePassword = ""
                            hotspotSSID = ""
                            hotspotPassword = ""

                            mainScreen = .setupMode
                        }
                    )

                case .scanning:
                    ScanningView(onBackToDashboard: {
                        mainScreen = .dashboard
                    })

                case .pairing:
                    PairingView(onBackToDashboard: {
                        mainScreen = .dashboard
                    })

                case .setupMode:
                    ModeSelectionView(
                        selectedRole: $selectedRole,
                        onNext: {
                            mainScreen = .setupOptimization
                        },
                        onBackToDashboard: {
                            mainScreen = .dashboard
                        }
                    )

                case .setupOptimization:
                    OptimizationSelectionView(
                        selectedPreference: $optimization,
                        onNext: {
                            mainScreen = .setupNetwork
                        },
                        onBack: {
                            mainScreen = .setupMode
                        }
                    )

                case .setupNetwork:
                    NetworkConfigView(
                        role: selectedRole,
                        homeSSID: $homeSSID,
                        homePassword: $homePassword,
                        hotspotSSID: $hotspotSSID,
                        hotspotPassword: $hotspotPassword,
                        onNext: {
                            // Write BLE config, then wait for confirmation
                            scanner.applyConfiguration(
                                role: selectedRole,
                                optimization: optimization,
                                homeSSID: homeSSID,
                                homePassword: homePassword,
                                hotspotSSID: hotspotSSID,
                                hotspotPassword: hotspotPassword
                            )
                            mainScreen = .applyingConfig
                        },
                        onBack: {
                            mainScreen = .setupOptimization
                        }
                    )

                case .applyingConfig:
                    ApplyingConfigView(
                        onSkipToDashboard: {
                            mainScreen = .deviceDashboard
                        }
                    )

                case .deviceDashboard:
                    DeviceDashboardView(
                        device: scanner.currentDevice,
                        role: selectedRole,
                        optimization: optimization,
                        homeSSID: homeSSID,
                        hotspotSSID: hotspotSSID,
                        onBackToDevices: {
                            mainScreen = .dashboard
                        }
                    )
                }
            }
            .padding()
        }
        // Keep scanning/pairing screens in sync with the scanner's phase
        .onChange(of: scanner.phase) {
            switch scanner.phase {
            case .scanning:
                mainScreen = .scanning
            case .pairing:
                mainScreen = .pairing
            }
        }
        // When pairing completes, jump into the wizard
        .onChange(of: scanner.isPaired) {
            if scanner.isPaired {
                selectedRole = nil
                optimization = nil
                homeSSID = ""
                homePassword = ""
                hotspotSSID = ""
                hotspotPassword = ""

                mainScreen = .setupMode
            }
        }
        // When config is confirmed from the device, go to stats
        .onChange(of: scanner.configConfirmed) {
            if scanner.configConfirmed {
                mainScreen = .deviceDashboard
            }
        }
    }
}

// MARK: - Dashboard Screen

struct DashboardView: View {
    @EnvironmentObject var scanner: BluetoothScannerViewModel
    @Binding var mainScreen: MainScreen

    var onOpenDevice: (SavedDevice) -> Void
    var onResetDevice: (SavedDevice) -> Void

    @State private var showOnboardingSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {

            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Zero2W extender")
                        .font(.largeTitle.bold())
                    Text("Your paired extenders")
                        .font(.subheadline)
                        .opacity(0.8)
                }

                Spacer()

                Button {
                    startScan()
                } label: {
                    Image(systemName: "plus")
                        .imageScale(.large)
                        .padding(8)
                }
                .buttonStyle(.borderedProminent)
                .tint(.white.opacity(0.9))
                .foregroundColor(.blue)
                .clipShape(Circle())
            }

            if scanner.savedDevices.isEmpty {
                emptyStateCard
            } else {
                devicesList
            }

            Spacer()
        }
        .onAppear {
            if scanner.savedDevices.isEmpty {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    showOnboardingSheet = true
                }
            }
        }
        .sheet(isPresented: $showOnboardingSheet) {
            ScanOnboardingSheet {
                startScan()
                showOnboardingSheet = false
            }
            .environmentObject(scanner)
        }
    }

    private var emptyStateCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "wifi.slash")
                .font(.system(size: 40))
                .padding(.bottom, 4)

            Text("No devices saved yet")
                .font(.headline)

            Text("Set up your first Zero2W extender to get started.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .opacity(0.8)

            Button {
                showOnboardingSheet = true
            } label: {
                HStack {
                    Image(systemName: "sparkles")
                    Text("Help me set one up")
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .tint(.white.opacity(0.95))
            .foregroundColor(.blue)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(.ultraThinMaterial)
        .cornerRadius(28)
        .shadow(radius: 24)
    }

    private var devicesList: some View {
        List {
            ForEach(scanner.savedDevices) { device in
                HStack(alignment: .center, spacing: 12) {
                    Button {
                        onOpenDevice(device)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(device.name)
                                    .font(.headline)
                                if let subtitle = device.subtitle {
                                    Text(subtitle)
                                        .font(.caption)
                                        .opacity(0.7)
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .imageScale(.small)
                                .opacity(0.4)
                        }
                    }
                    .buttonStyle(.plain)

                    HStack(spacing: 6) {
                        Button {
                            onResetDevice(device)
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .imageScale(.small)
                        }
                        .buttonStyle(.bordered)
                        .tint(.white.opacity(0.9))

                        Button(role: .destructive) {
                            scanner.deleteDevice(device)
                        } label: {
                            Image(systemName: "trash")
                                .imageScale(.small)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    private func startScan() {
        mainScreen = .scanning
        scanner.restartScan()
    }
}

// MARK: - Onboarding Sheet

struct ScanOnboardingSheet: View {
    @Environment(\.dismiss) private var dismiss

    var onStartScan: () -> Void

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 24) {
                HStack(spacing: 12) {
                    Image(systemName: "wand.and.rays")
                        .font(.largeTitle)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Set up your extender")
                            .font(.title2.bold())
                        Text("We'll scan for your Zero2W extender and guide you through pairing.")
                            .font(.subheadline)
                            .opacity(0.8)
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    Label("Make sure your Zero2W is powered on", systemImage: "power")
                    Label("Keep your phone close to the extender", systemImage: "iphone")
                    Label("You'll be asked to enter the fixed passkey", systemImage: "key.fill")
                }
                .font(.subheadline)

                Spacer()

                Button {
                    onStartScan()
                    dismiss()
                } label: {
                    HStack {
                        Spacer()
                        Image(systemName: "dot.radiowaves.left.and.right")
                        Text("Start scanning")
                            .bold()
                        Spacer()
                    }
                    .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)
            }
            .padding(24)
            .navigationTitle("Get started")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Scanning Screen

struct ScanningView: View {
    @EnvironmentObject var scanner: BluetoothScannerViewModel
    var onBackToDashboard: () -> Void = {}

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Button {
                    onBackToDashboard()
                } label: {
                    Image(systemName: "chevron.left")
                    Text("Dashboard")
                }
                .buttonStyle(.bordered)
                .tint(.white.opacity(0.9))

                Spacer()
            }

            Spacer(minLength: 8)

            VStack(spacing: 20) {
                HStack(spacing: 12) {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.title2)
                    Text("Scanning for devices...")
                        .font(.title3)
                        .bold()
                }

                VStack(spacing: 8) {
                    Text(scanner.statusMessage)
                        .font(.body)
                        .multilineTextAlignment(.center)

                    if scanner.isScanning && scanner.discoveredDevices.isEmpty {
                        ProgressView()
                            .progressViewStyle(.circular)
                    }
                }

                if !scanner.discoveredDevices.isEmpty {
                    Divider()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Found devices")
                            .font(.headline)

                        ForEach(scanner.discoveredDevices) { device in
                            Button {
                                scanner.selectScanResult(device)
                            } label: {
                                HStack {
                                    Image(systemName: "antenna.radiowaves.left.and.right")
                                        .imageScale(.medium)
                                    Text(device.name)
                                        .font(.body)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .imageScale(.small)
                                        .opacity(0.4)
                                }
                                .padding(10)
                                .background(.thinMaterial)
                                .cornerRadius(16)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(24)
            .background(.ultraThinMaterial)
            .cornerRadius(28)
            .shadow(radius: 24)

            Spacer()

            Button {
                scanner.restartScan()
            } label: {
                HStack {
                    Image(systemName: "arrow.clockwise")
                    Text("Rescan")
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .tint(.white.opacity(0.9))
            .foregroundColor(.blue)
            .padding(.bottom, 32)
        }
    }
}

// MARK: - Pairing Screen

struct PairingView: View {
    @EnvironmentObject var scanner: BluetoothScannerViewModel
    var onBackToDashboard: () -> Void = {}

    var body: some View {
        VStack {
            HStack {
                Button {
                    onBackToDashboard()
                } label: {
                    Image(systemName: "chevron.left")
                    Text("Dashboard")
                }
                .buttonStyle(.bordered)
                .tint(.white.opacity(0.9))

                Spacer()
            }

            Spacer()

            VStack(spacing: 20) {
                HStack(spacing: 12) {
                    Image(systemName: "link")
                        .font(.title2)
                    Text("Pair with device")
                        .font(.title3)
                        .bold()
                }

                if let name = scanner.foundPeripheralName {
                    Text("Device: \(name)")
                        .font(.headline)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Pairing instructions")
                        .font(.subheadline)
                        .bold()

                    Text("""
Tap “Start Pairing” below.

When iOS shows the Bluetooth pairing prompt, \
enter the fixed passkey configured on your Pi server \
and confirm to complete pairing.
""")
                    .font(.footnote)
                }
                .padding(16)
                .background(.thinMaterial)
                .cornerRadius(16)

                Text(scanner.statusMessage)
                    .font(.footnote)
                    .multilineTextAlignment(.center)

                Button {
                    scanner.startPairing()
                } label: {
                    HStack {
                        Image(systemName: "checkmark.shield")
                        Text("Start Pairing")
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
                .tint(.white.opacity(0.95))
                .foregroundColor(.green)
            }
            .padding(24)
            .background(.ultraThinMaterial)
            .cornerRadius(28)
            .shadow(radius: 24)

            Spacer()

            Button {
                scanner.restartScan()
            } label: {
                Text("Back to Scan")
                    .font(.footnote)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.bordered)
            .tint(.white.opacity(0.9))
            .padding(.bottom, 32)
        }
    }
}

// MARK: - Applying Config Screen

struct ApplyingConfigView: View {
    @EnvironmentObject var scanner: BluetoothScannerViewModel
    var onSkipToDashboard: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Spacer()
            }

            Spacer()

            VStack(spacing: 16) {
                ProgressView()
                    .progressViewStyle(.circular)
                    .scaleEffect(1.2)

                Text("Applying configuration…")
                    .font(.headline)

                Text(scanner.statusMessage)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .opacity(0.85)
                    .padding(.horizontal)
            }
            .padding(24)
            .background(.ultraThinMaterial)
            .cornerRadius(28)
            .shadow(radius: 24)

            Spacer()

            Button {
                onSkipToDashboard()
            } label: {
                Text("Skip and view stats")
                    .font(.footnote)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.bordered)
            .tint(.white.opacity(0.9))
            .padding(.bottom, 32)
        }
    }
}

// MARK: - Wizard Step 1: Mode Selection

struct ModeSelectionView: View {
    @Binding var selectedRole: DeviceRole?
    var onNext: () -> Void
    var onBackToDashboard: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Button {
                    onBackToDashboard()
                } label: {
                    Image(systemName: "chevron.left")
                    Text("Devices")
                }
                .buttonStyle(.bordered)
                .tint(.white.opacity(0.9))
                Spacer()
            }

            Text("How will this extender be used?")
                .font(.title2.bold())
                .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 16) {
                modeButton(
                    title: "Transmitter mode",
                    subtitle: "Connects to your home Wi-Fi and rebroadcasts via HaLow.",
                    role: .transmitter
                )
                modeButton(
                    title: "Receiver mode",
                    subtitle: "Joins a HaLow network and exposes a local hotspot.",
                    role: .receiver
                )
            }

            Spacer()

            Button {
                if selectedRole != nil {
                    onNext()
                }
            } label: {
                HStack {
                    Spacer()
                    Text("Next")
                        .bold()
                    Spacer()
                }
                .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(.white.opacity(selectedRole == nil ? 0.4 : 0.95))
            .disabled(selectedRole == nil)
        }
    }

    private func modeButton(title: String, subtitle: String, role: DeviceRole) -> some View {
        Button {
            selectedRole = role
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.subheadline)
                    .opacity(0.8)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.ultraThinMaterial)
            .cornerRadius(20)
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .stroke(selectedRole == role ? Color.white.opacity(0.9) : Color.clear, lineWidth: 2)
            )
        }
    }
}

// MARK: - Wizard Step 2: Optimization Selection

struct OptimizationSelectionView: View {
    @Binding var selectedPreference: OptimizationPreference?
    var onNext: () -> Void
    var onBack: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Button {
                    onBack()
                } label: {
                    Image(systemName: "chevron.left")
                    Text("Back")
                }
                .buttonStyle(.bordered)
                .tint(.white.opacity(0.9))
                Spacer()
            }

            Text("What should this extender optimize for?")
                .font(.title2.bold())
                .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 16) {
                optButton(
                    title: "Optimize for distance",
                    subtitle: "Lower throughput, but more robust links at long range.",
                    pref: .distance
                )
                optButton(
                    title: "Optimize for speed",
                    subtitle: "Higher throughput when signal is strong.",
                    pref: .speed
                )
            }

            Spacer()

            Button {
                if selectedPreference != nil {
                    onNext()
                }
            } label: {
                HStack {
                    Spacer()
                    Text("Next")
                        .bold()
                    Spacer()
                }
                .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(.white.opacity(selectedPreference == nil ? 0.4 : 0.95))
            .disabled(selectedPreference == nil)
        }
    }

    private func optButton(title: String, subtitle: String, pref: OptimizationPreference) -> some View {
        Button {
            selectedPreference = pref
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.subheadline)
                    .opacity(0.8)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.ultraThinMaterial)
            .cornerRadius(20)
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .stroke(selectedPreference == pref ? Color.white.opacity(0.9) : Color.clear, lineWidth: 2)
            )
        }
    }
}

// MARK: - Wizard Step 3: Network Config

struct NetworkConfigView: View {
    let role: DeviceRole?

    @Binding var homeSSID: String
    @Binding var homePassword: String
    @Binding var hotspotSSID: String
    @Binding var hotspotPassword: String

    var onNext: () -> Void
    var onBack: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Button {
                    onBack()
                } label: {
                    Image(systemName: "chevron.left")
                    Text("Back")
                }
                .buttonStyle(.bordered)
                .tint(.white.opacity(0.9))
                Spacer()
            }

            Text(titleText)
                .font(.title2.bold())
                .frame(maxWidth: .infinity, alignment: .leading)

            Group {
                if role == .transmitter {
                    labeledField("Home Wi-Fi name (SSID)", text: $homeSSID)
                    labeledSecureField("Home Wi-Fi password", text: $homePassword)
                } else {
                    labeledField("Hotspot name (SSID)", text: $hotspotSSID)
                    labeledSecureField("Hotspot password", text: $hotspotPassword)
                }
            }
            .padding(16)
            .background(.ultraThinMaterial)
            .cornerRadius(20)

            Spacer()

            Button {
                onNext()
            } label: {
                HStack {
                    Spacer()
                    Text("Finish setup")
                        .bold()
                    Spacer()
                }
                .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(.white.opacity(0.95))
        }
    }

    private var titleText: String {
        if role == .transmitter {
            return "Connect to your home Wi-Fi"
        } else {
            return "Configure your Wi-Fi hotspot"
        }
    }

    private func labeledField(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.footnote)
                .opacity(0.8)
            TextField(label, text: text)
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .textFieldStyle(.roundedBorder)
        }
    }

    private func labeledSecureField(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.footnote)
                .opacity(0.8)
            SecureField(label, text: text)
                .textFieldStyle(.roundedBorder)
        }
    }
}

// MARK: - Device Dashboard (stats from BLE)

struct DeviceDashboardView: View {
    @EnvironmentObject var scanner: BluetoothScannerViewModel

    let device: SavedDevice?
    let role: DeviceRole?
    let optimization: OptimizationPreference?
    let homeSSID: String
    let hotspotSSID: String
    var onBackToDevices: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Button {
                    onBackToDevices()
                } label: {
                    Image(systemName: "chevron.left")
                    Text("Devices")
                }
                .buttonStyle(.bordered)
                .tint(.white.opacity(0.9))
                Spacer()
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(device?.name ?? "Extender")
                    .font(.title2.bold())
                if let role {
                    Text(role == .transmitter ? "Transmitter mode" : "Receiver mode")
                        .font(.subheadline)
                        .opacity(0.8)
                }
                if let optimization {
                    Text("Optimized for \(optimization == .distance ? "distance" : "speed")")
                        .font(.footnote)
                        .opacity(0.8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 16) {
                statRow(label: "Link status", value: scanner.linkStatus)
                statRow(label: "RSSI", value: rssiText)
                statRow(label: "Data rate", value: dataRateText)
                statRow(label: "Channel", value: scanner.channelDescription ?? "Unknown")

                if role == .transmitter {
                    statRow(label: "Upstream Wi-Fi", value: homeSSID.isEmpty ? "Not set" : homeSSID)
                } else if role == .receiver {
                    statRow(label: "Hotspot SSID", value: hotspotSSID.isEmpty ? "Not set" : hotspotSSID)
                }
            }
            .padding(16)
            .background(.ultraThinMaterial)
            .cornerRadius(24)

            Spacer()
        }
    }

    private var rssiText: String {
        if let rssi = scanner.rssi {
            return "\(rssi) dBm"
        } else {
            return "Unknown"
        }
    }

    private var dataRateText: String {
        if let rate = scanner.dataRateMbps {
            return String(format: "%.1f Mbps", rate)
        } else {
            return "Unknown"
        }
    }

    private func statRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.footnote)
                .opacity(0.8)
            Spacer()
            Text(value)
                .font(.footnote.bold())
        }
    }
}
