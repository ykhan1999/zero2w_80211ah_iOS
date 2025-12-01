import SwiftUI

@main
struct BluetoothScannerApp: App {
    @StateObject private var bluetoothVM = BluetoothViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(bluetoothVM)
        }
    }
}
