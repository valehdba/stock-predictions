import Foundation
import Observation
import StockCore

@Observable
@MainActor
final class WatchlistStore {
    private static let key = "watchlist.symbols"
    var symbols: [String] {
        didSet { UserDefaults.standard.set(symbols, forKey: Self.key) }
    }
    let client = YahooFinanceClient()

    init() {
        symbols = UserDefaults.standard.stringArray(forKey: Self.key) ?? ["AAPL", "MSFT", "NVDA", "TSLA"]
    }

    func add(_ s: String) {
        let u = s.uppercased()
        if !symbols.contains(u) { symbols.append(u) }
    }
    func remove(at offsets: IndexSet) { symbols.remove(atOffsets: offsets) }
}

extension Signal {
    var systemImage: String {
        switch self {
        case .strongBuy, .buy: "arrow.up.right"
        case .hold: "minus"
        case .sell, .strongSell: "arrow.down.right"
        }
    }
}
