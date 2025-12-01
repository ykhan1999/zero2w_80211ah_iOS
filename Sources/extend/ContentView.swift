import SwiftUI
import CoreBluetooth

struct ContentView: View {
    @EnvironmentObject var scanner: BluetoothScannerViewModel
    @State private var showSplash: Bool = true

    var body: some View {
        ZStack {
            // Gradient background for everything
            Color.blue.opacity(0.85)
                .ignoresSafeArea()
            // Main app content (scanning or pairing)
            Group {
                switch scanner.phase {
                case .scanning:
                    ScanningView()
                case .pairing:
                    PairingView()
                }
            }
            .padding()

            // Splash overlay
            if showSplash {
                SplashView()
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .onAppear {
            // Fade out splash after 2 seconds
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                withAnimation(.easeInOut(duration: 0.6)) {
                    showSplash = false
                }
            }
        }
    }
}

// MARK: - Splash Screen

struct SplashView: View {
    var body: some View {
        ZStack {
            // Slightly darker blur card
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .fill(.ultraThinMaterial)
                .shadow(radius: 20)

            VStack(spacing: 16) {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 80, height: 80)
                    .symbolRenderingMode(.hierarchical)

                Text("Zero2W extender")
                    .font(.system(size: 30, weight: .bold, design: .rounded))

                Text("Bridging your Pi over Bluetooth")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(32)
        }
        .padding(40)
    }
}

// MARK: - Scanning Screen

struct ScanningView: View {
    @EnvironmentObject var scanner: BluetoothScannerViewModel

    var body: some View {
        VStack {
            Spacer()

            VStack(spacing: 20) {
                HStack(spacing: 12) {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.title2)
                    Text("Scanning for your Pi")
                        .font(.title3)
                        .bold()
                }

                VStack(spacing: 8) {
                    Text("Looking for device name:")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    Text(scanner.targetName)
                        .font(.footnote)
                        .monospaced()
                        .multilineTextAlignment(.center)
                }

                VStack(spacing: 8) {
                    Text(scanner.statusMessage)
                        .font(.body)
                        .multilineTextAlignment(.center)

                    if scanner.isScanning && !scanner.isFound {
                        ProgressView()
                            .progressViewStyle(.circular)
                    }
                }

                if let name = scanner.foundPeripheralName,
                   let id = scanner.foundPeripheralID {
                    Divider().padding(.vertical, 4)

                    VStack(spacing: 4) {
                        Text("Last found device:")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Text(name)
                            .font(.footnote)

                        Text(id)
                            .font(.caption2)
                            .monospaced()
                            .textSelection(.enabled)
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

    var body: some View {
        VStack {
            Spacer()

            VStack(spacing: 20) {
                HStack(spacing: 12) {
                    Image(systemName: "link")
                        .font(.title2)
                    Text("Pair with Zero2W")
                        .font(.title3)
                        .bold()
                }

                if let name = scanner.foundPeripheralName {
                    Text("Device: \(name)")
                        .font(.headline)
                }

                if let id = scanner.foundPeripheralID {
                    Text("ID:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(id)
                        .font(.caption2)
                        .monospaced()
                        .textSelection(.enabled)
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
