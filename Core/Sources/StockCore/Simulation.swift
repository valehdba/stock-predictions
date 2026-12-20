import Foundation

public enum TradeSide: String, Codable, CaseIterable, Sendable {
    case long = "Buy", short = "Short"
    public var sign: Double { self == .long ? 1 : -1 }
}

/// A virtual (paper) trade. No real orders are ever placed.
public struct PaperTrade: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public let symbol: String
    public let side: TradeSide
    public let quantity: Double
    public let entryPrice: Double
    public let entryDate: Date
    public var exitPrice: Double?
    public var exitDate: Date?

    public init(symbol: String, side: TradeSide, quantity: Double, entryPrice: Double, entryDate: Date = Date()) {
        self.id = UUID(); self.symbol = symbol; self.side = side; self.quantity = quantity
        self.entryPrice = entryPrice; self.entryDate = entryDate
    }
    public var isOpen: Bool { exitPrice == nil }
    public func pnl(at price: Double) -> Double { side.sign * ((exitPrice ?? price) - entryPrice) * quantity }
    public func pnlPct(at price: Double) -> Double { side.sign * ((exitPrice ?? price) / entryPrice - 1) }
}

public struct SimPoint: Identifiable, Sendable {
    public var id: Date { date }
    public let date: Date
    public let price: Double
    public let pnl: Double
    public let pnlPct: Double
    public let dayChange: Double       // P&L change vs previous day
}

public struct SimResult: Sendable {
    public let points: [SimPoint]
    public let entryDate: Date
    public let entryPrice: Double
    public let finalPrice: Double
    public var pnl: Double { points.last?.pnl ?? 0 }
    public var pnlPct: Double { points.last?.pnlPct ?? 0 }
    public let maxDrawdownPct: Double  // worst peak-to-trough fall of the position value
}

public struct StrategyPoint: Identifiable, Sendable {
    public var id: Date { date }
    public let date: Date
    public let strategy: Double        // cumulative return, 0.05 = +5%
    public let buyAndHold: Double
}

public struct StrategyResult: Sendable {
    public let points: [StrategyPoint]
    public let entries: Int            // how many times the model opened a position
    public let daysInMarket: Double    // fraction of days holding a position
    public var strategyReturn: Double { points.last?.strategy ?? 0 }
    public var buyAndHoldReturn: Double { points.last?.buyAndHold ?? 0 }
}

public enum Simulator {
    /// "What if I had bought (or shorted) `quantity` shares on `entry` and held until `exit` (or today)?"
    /// Uses the first trading day on/after `entry`; shows the day-by-day result.
    public static func whatIf(candles: [Candle], entry: Date, exit: Date? = nil,
                              quantity: Double, side: TradeSide) -> SimResult? {
        let cal = Calendar.current
        let from = cal.startOfDay(for: entry)
        let to = exit.map { cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: $0))! }   // inclusive
        let window = candles.filter { $0.date >= from && (to == nil || $0.date < to!) }
        guard let first = window.first, quantity > 0 else { return nil }
        let p0 = first.close
        var points: [SimPoint] = []
        var prevPnl = 0.0, peak = p0 * quantity, maxDD = 0.0
        for c in window {
            let pnl = side.sign * (c.close - p0) * quantity
            let equity = p0 * quantity + pnl
            peak = max(peak, equity)
            maxDD = min(maxDD, equity / peak - 1)
            points.append(SimPoint(date: c.date, price: c.close, pnl: pnl,
                                   pnlPct: side.sign * (c.close / p0 - 1), dayChange: pnl - prevPnl))
            prevPnl = pnl
        }
        return SimResult(points: points, entryDate: first.date, entryPrice: p0,
                         finalPrice: window.last!.close, maxDrawdownPct: maxDD)
    }

    /// Replays the model day by day: hold the stock the next day only when the model says Buy (score >= threshold),
    /// otherwise stay in cash. Only data available up to each day is used (no look-ahead).
    public static func followSignals(candles: [Candle], threshold: Double = 0.15, warmup: Int = 60) -> StrategyResult? {
        let c = candles.map(\.close)
        guard c.count > warmup + 5 else { return nil }
        var strat = 1.0, hold = 1.0
        var pts: [StrategyPoint] = [StrategyPoint(date: candles[warmup].date, strategy: 0, buyAndHold: 0)]
        var prevPos = 0.0, entries = 0, inMarket = 0
        for t in warmup..<(c.count - 1) {
            let score = Predictor.score(closes: Array(c[0...t])) ?? 0
            let pos: Double = score >= threshold ? 1 : 0
            if pos == 1 && prevPos == 0 { entries += 1 }
            if pos == 1 { inMarket += 1 }
            let r = c[t + 1] / c[t] - 1
            strat *= 1 + pos * r
            hold *= 1 + r
            pts.append(StrategyPoint(date: candles[t + 1].date, strategy: strat - 1, buyAndHold: hold - 1))
            prevPos = pos
        }
        return StrategyResult(points: pts, entries: entries, daysInMarket: Double(inMarket) / Double(c.count - 1 - warmup))
    }
}
