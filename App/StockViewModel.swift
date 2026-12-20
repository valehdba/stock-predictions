import Foundation
import Observation
import StockCore

@Observable
@MainActor
final class StockViewModel {
    enum State { case loading, loaded, failed(String) }
    var state: State = .loading
    var candles: [Candle] = []
    var prediction: Prediction?
    var news: NewsSummary?
    var fundamentals: FundamentalsSummary?
    var lastClose: Double? { candles.last?.close }

    func load(_ symbol: String, client: YahooFinanceClient) async {
        state = .loading
        do {
            async let history = MarketData().history(symbol: symbol)
            async let headlines = try? NewsSentimentClient().fetch(symbol: symbol)   // news is optional
            async let fund = try? EdgarClient().fundamentals(symbol: symbol)       // optional; US-listed only
            let c = try await history
            let fu = await fund
            let n = await headlines
            // Heavy backtest runs off the main actor.
            let p = await Task.detached(priority: .userInitiated) { Predictor.predict(candles: c, news: n, fundamentals: fu) }.value
            candles = c; prediction = p; news = n; fundamentals = fu
            state = p == nil ? .failed("Not enough price history to make a prediction.") : .loaded
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}
