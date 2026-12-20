import SwiftUI

@main
struct StockPredictionsApp: App {
    @State private var store = WatchlistStore()

    var body: some Scene {
        WindowGroup {
            WatchlistView().environment(store)
        }
    }
}
