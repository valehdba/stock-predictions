import SwiftUI

@main
struct StockPredictionsApp: App {
    @State private var store = WatchlistStore()
    @State private var paper = PaperStore()

    var body: some Scene {
        WindowGroup {
            RootView().environment(store).environment(paper)
        }
    }
}
