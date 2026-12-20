import Foundation
import Observation
import StockCore

/// Virtual portfolio persisted on-device. No real orders are ever placed.
@Observable
@MainActor
final class PaperStore {
    private static let key = "paper.trades.v1"
    var trades: [PaperTrade] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(trades), forKey: Self.key) }
    }

    init() {
        trades = UserDefaults.standard.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode([PaperTrade].self, from: $0) } ?? []
        #if DEBUG
        // simulator check: -seedPaper YES adds sample trades dated 10 days ago
        if UserDefaults.standard.bool(forKey: "seedPaper"), trades.isEmpty {
            let d = Calendar.current.date(byAdding: .day, value: -10, to: Date())!
            trades = [PaperTrade(symbol: "NVDA", side: .long, quantity: 20, entryPrice: 150, entryDate: d),
                      PaperTrade(symbol: "MSFT", side: .short, quantity: 5, entryPrice: 440, entryDate: d)]
        }
        #endif
    }

    func open(symbol: String, side: TradeSide, quantity: Double, price: Double) {
        trades.insert(PaperTrade(symbol: symbol, side: side, quantity: quantity, entryPrice: price), at: 0)
    }
    func close(_ id: UUID, at price: Double) {
        guard let i = trades.firstIndex(where: { $0.id == id }), trades[i].isOpen else { return }
        trades[i].exitPrice = price; trades[i].exitDate = Date()
    }
    func remove(at offsets: IndexSet, from list: [PaperTrade]) {
        let ids = offsets.map { list[$0].id }
        trades.removeAll { ids.contains($0.id) }
    }
}
