import Foundation

public struct Candle: Codable, Hashable, Identifiable, Sendable {
    public var id: Date { date }
    public let date: Date
    public let open: Double
    public let high: Double
    public let low: Double
    public let close: Double
    public let volume: Double

    public init(date: Date, open: Double, high: Double, low: Double, close: Double, volume: Double) {
        self.date = date; self.open = open; self.high = high
        self.low = low; self.close = close; self.volume = volume
    }
}

public struct SymbolMatch: Codable, Hashable, Identifiable, Sendable {
    public var id: String { symbol }
    public let symbol: String
    public let name: String
    public let exchange: String
    public init(symbol: String, name: String, exchange: String) {
        self.symbol = symbol; self.name = name; self.exchange = exchange
    }
}

public enum Signal: String, Sendable {
    case strongBuy = "Strong Buy", buy = "Buy", hold = "Hold", sell = "Sell", strongSell = "Strong Sell"

    public init(score: Double) {
        switch score {
        case 0.5...: self = .strongBuy
        case 0.15..<0.5: self = .buy
        case -0.15..<0.15: self = .hold
        case -0.5..<(-0.15): self = .sell
        default: self = .strongSell
        }
    }
}

public struct ForecastPoint: Identifiable, Sendable {
    public var id: Date { date }
    public let date: Date
    public let expected: Double
    public let low: Double
    public let high: Double
}

public struct Factor: Identifiable, Sendable {
    public var id: String { name }
    public let name: String
    public let detail: String
    /// -1 (bearish) ... +1 (bullish)
    public let value: Double
    public let weight: Double
    public init(name: String, detail: String, value: Double, weight: Double) {
        self.name = name; self.detail = detail; self.value = value; self.weight = weight
    }
}

public struct Prediction: Sendable {
    public let score: Double              // -1 ... +1
    public let signal: Signal
    public let confidence: Double         // 0 ... 1, driven by factor agreement and backtest hit rate
    public let horizonDays: Int
    public let expectedReturn: Double     // over horizon, fraction (0.02 = +2%)
    public let forecast: [ForecastPoint]
    public let factors: [Factor]
    public let backtest: Backtest?
}

public struct Backtest: Sendable {
    public let samples: Int
    public let hitRate: Double            // fraction of correct directional calls
    public let baseline: Double           // fraction of horizons where price simply rose
}
