import SwiftUI
import CoreBluetooth

struct ContentView: View {
    @EnvironmentObject var scanner: BluetoothScannerViewModel

    var body: some View {
        ZStack {
            VStack(spacing: 24) {
                Text("extend – Zero2W Scanner")
                    .font(.title2)
                    .bold()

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
                    .padding(.top, 8)
                }

                Spacer()

                Button {
                    scanner.restartScan()
                } label: {
                    HStack {
                        Image(systemName: "arrow.clockwise")
                        Text("Rescan")
                    }
                }
                .buttonStyle(.borderedProminent)
                .padding(.bottom, 40)
            }
            .padding()

            // Overlay checkmark when the target device is found
            if scanner.isFound {
                VStack(spacing: 12) {
                    Image(systemName: "checkmark.circle.fill")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 80, height: 80)

                    Text("Device Found!")
                        .font(.headline)

                    if let name = scanner.foundPeripheralName {
                        Text(name)
                            .font(.subheadline)
                    }

                    if let id = scanner.foundPeripheralID {
                        Text("ID:")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(id)
                            .font(.caption2)
                            .monospaced()
                            .multilineTextAlignment(.center)
                            .textSelection(.enabled)
                    }
                }
                .padding(40)
                .background(.ultraThinMaterial)
                .cornerRadius(24)
                .shadow(radius: 20)
                .transition(.scale.combined(with: .opacity))
            }
        }
    }
}
