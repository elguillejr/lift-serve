import SwiftUI

@main
struct LiftServeApp: App {
    @StateObject private var store = PhoneStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
        }
    }
}
