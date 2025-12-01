import SwiftUI

@main
struct ExtendApp: App {
    @StateObject private var scanner = BluetoothScannerViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(scanner)
        }
    }
}
