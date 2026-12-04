import SwiftUI

@main
struct CompanyNewsApp: App {
    @StateObject private var store = WatchlistStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
        }
    }
}
