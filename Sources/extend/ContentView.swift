import SwiftUI
import CoreBluetooth

struct ContentView: View {
    @EnvironmentObject var scanner: BluetoothScannerViewModel

    var body: some View {
        ZStack {
            VStack(spacing: 24) {
                Text("Zero2W 802.11ah Scanner")
                    .font(.title2)
                    .bold()

                VStack(spacing: 8) {
                    Text("Target service UUID:")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    Text(scanner.targetServiceUUID.uuidString)
                        .font(.footnote)
                        .monospaced()
                        .multilineTextAlignment(.center)
                        .textSelection(.enabled)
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

            // Overlay checkmark when target service is found
            if scanner.isFound {
                VStack(spacing: 12) {
                    Image(systemName: "checkmark.circle.fill")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 80, height: 80)

                    Text("Device Found!")
                        .font(.headline)

                    Text("Advertising service:")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Text(scanner.targetServiceUUID.uuidString)
                        .font(.caption2)
                        .multilineTextAlignment(.center)
                        .textSelection(.enabled)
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
