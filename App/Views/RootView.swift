import SwiftUI

struct RootView: View {
    #if DEBUG
    @State private var tab = UserDefaults.standard.integer(forKey: "startTab")          // simulator check: -startTab 1
    #else
    @State private var tab = 0
    #endif
    var body: some View {
        TabView(selection: $tab) {
            WatchlistView().tabItem { Label("Predictions", systemImage: "chart.line.uptrend.xyaxis") }.tag(0)
            PortfolioView().tabItem { Label("Portfolio", systemImage: "banknote") }.tag(1)
        }
    }
}
