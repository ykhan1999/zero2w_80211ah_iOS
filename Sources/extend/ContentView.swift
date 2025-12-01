import SwiftUI
import CoreBluetooth

struct ContentView: View {
    @EnvironmentObject var bluetoothVM: BluetoothViewModel

    var body: some View {
        NavigationView {
            VStack {
                statusView

                List(bluetoothVM.devices) { device in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(device.name)
                                .font(.headline)
                            Text(device.id.uuidString)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(device.rssi) dBm")
                            .font(.subheadline)
                            .monospacedDigit()
                    }
                    .padding(.vertical, 4)
                }
                .listStyle(.plain)

                HStack {
                    Button("Start Scan") {
                        bluetoothVM.startScanning()
                    }
                    .frame(maxWidth: .infinity)
                    .buttonStyle(.borderedProminent)
                    .disabled(bluetoothVM.isScanning || bluetoothVM.bluetoothState != .poweredOn)

                    Button("Stop") {
                        bluetoothVM.stopScanning()
                    }
                    .frame(maxWidth: .infinity)
                    .buttonStyle(.bordered)
                    .disabled(!bluetoothVM.isScanning)
                }
                .padding()
            }
            .navigationTitle("Bluetooth Scanner")
        }
    }

    private var statusView: some View {
        VStack(spacing: 4) {
            Text("Bluetooth state: \(stateText(bluetoothVM.bluetoothState))")
                .font(.subheadline)

            Text(bluetoothVM.isScanning ? "Scanning…" : "Not scanning")
                .font(.caption)
                .foregroundStyle(bluetoothVM.isScanning ? .green : .secondary)
        }
        .padding(.top)
    }

    private func stateText(_ state: CBManagerState) -> String {
        switch state {
        case .unknown: return "Unknown"
        case .resetting: return "Resetting"
        case .unsupported: return "Unsupported"
        case .unauthorized: return "Unauthorized"
        case .poweredOff: return "Powered Off"
        case .poweredOn: return "Powered On"
        @unknown default: return "Unknown"
        }
    }
}
