import SwiftUI

@main
struct Zero2W80211ahApp: App {
    @StateObject private var scanner = BluetoothScannerViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(scanner)
        }
    }
}
