import Foundation
setvbuf(stdout, nil, _IONBF, 0)
@testable import StockCore

var failures = 0
func check(_ ok: Bool, _ msg: String) { print(ok ? "PASS" : "FAIL", msg); if !ok { failures += 1 } }

func series(_ f: (Int) -> Double, n: Int = 250) -> [Candle] {
    (0..<n).map { i in
        let p = f(i)
        return Candle(date: Date(timeIntervalSince1970: 1_700_000_000 + Double(i) * 86_400),
                      open: p, high: p * 1.01, low: p * 0.99, close: p, volume: 1e6)
    }
}

// Indicators
check(abs(Indicators.sma([1, 2, 3, 4], 2)! - 3.5) < 1e-9, "SMA")
check(Indicators.rsi((0..<40).map(Double.init).map { $0 + 1 })! == 100, "RSI all-gains = 100")
check(Indicators.rsi((0..<40).map { 100 - Double($0) })! < 1, "RSI all-losses ~ 0")
check(Indicators.sma([1], 5) == nil, "SMA insufficient data -> nil")

// Predictor direction
var rng = SystemRandomNumberGenerator()
let up = series { 100 * exp(0.004 * Double($0)) * (1 + Double.random(in: -0.004...0.004, using: &rng)) }
let down = series { 100 * exp(-0.004 * Double($0)) * (1 + Double.random(in: -0.004...0.004, using: &rng)) }
let pu = Predictor.predict(candles: up)!, pd = Predictor.predict(candles: down)!
print("uptrend:", pu.signal.rawValue, pu.score, pu.expectedReturn, "conf", pu.confidence)
print("downtrend:", pd.signal.rawValue, pd.score, pd.expectedReturn, "conf", pd.confidence)
check(pu.score > 0 && pu.expectedReturn > 0, "uptrend -> bullish")
check(pd.score < 0 && pd.expectedReturn < 0, "downtrend -> bearish")
check(pu.forecast.count == 5 && pu.forecast.allSatisfy { $0.low < $0.expected && $0.expected < $0.high }, "forecast band ordered")
check(pu.confidence <= 0.50 && pd.confidence <= 0.50, "confidence capped at 50%")
check(Predictor.predict(candles: Array(up.prefix(30))) == nil, "too little data -> nil")

// Parsing, including null (halted) days
let json = #"{"chart":{"result":[{"timestamp":[1,2,3],"indicators":{"quote":[{"open":[1,null,3],"high":[1,null,3],"low":[1,null,3],"close":[1,null,3],"volume":[10,null,30]}]}}]}}"#
check((try? YahooFinanceClient.parseChart(Data(json.utf8)))?.count == 2, "chart parser skips null rows")
check((try? YahooFinanceClient.parseChart(Data(#"{"chart":{"result":null}}"#.utf8))) == nil, "chart parser: no result -> error")
let sj = #"{"quotes":[{"symbol":"AAPL","shortname":"Apple","exchDisp":"NASDAQ","quoteType":"EQUITY"},{"symbol":"X","quoteType":"CRYPTOCURRENCY"}]}"#
check(YahooFinanceClient.parseSearch(Data(sj.utf8)).map(\.symbol) == ["AAPL"], "search parser filters types")


// Offline parsers
let rss = #"<rss><channel><item><title>Apple soars on record profit</title><source>X</source><pubDate>Mon, 01 Jan 2024 10:00:00 GMT</pubDate></item><item><title>Stock plunges amid fraud probe</title></item></channel></rss>"#
let ns = NewsSentimentClient.summarize(rss: Data(rss.utf8), limit: 10)
check(ns.headlines.count == 2, "rss parser")
check(ns.headlines[0].sentiment > ns.headlines[1].sentiment, "sentiment orders positive > negative (\(ns.headlines.map(\.sentiment)))")
let withNews = Predictor.predict(candles: up, news: NewsSummary(headlines: (0..<5).map { Headline(title: "t\($0)", source: "", date: nil, sentiment: 0.8) }))!
check(withNews.factors.count == 7 && withNews.score >= pu.score - 0.2, "news factor added")

let facts = #"{"facts":{"us-gaap":{"Revenues":{"units":{"USD":[{"start":"2023-01-01","end":"2023-03-31","val":100},{"start":"2023-04-01","end":"2023-06-30","val":100},{"start":"2023-07-01","end":"2023-09-30","val":100},{"start":"2023-10-01","end":"2023-12-31","val":100},{"start":"2024-01-01","end":"2024-03-31","val":120}]}},"NetIncomeLoss":{"units":{"USD":[{"start":"2023-01-01","end":"2023-03-31","val":10},{"start":"2023-04-01","end":"2023-06-30","val":10},{"start":"2023-07-01","end":"2023-09-30","val":10},{"start":"2023-10-01","end":"2023-12-31","val":10},{"start":"2024-01-01","end":"2024-03-31","val":24}]}}}}}"#
let fu = try EdgarClient.summarize(companyFacts: Data(facts.utf8))
check(abs(fu.revenueGrowthYoY! - 0.2) < 1e-9 && abs(fu.netMargin! - 0.2) < 1e-9 && fu.score > 0, "edgar summarize (\(fu.summary))")

// Simulation
let lin = series { 100 + Double($0) }                         // +1 per day
let cal = Calendar.current
let w = Simulator.whatIf(candles: lin, entry: lin[10].date, quantity: 10, side: .long)!
check(abs(w.entryPrice - 110) < 1e-9 && abs(w.pnl - Double(lin.count - 11) * 10) < 1e-6, "whatIf long pnl")
check(abs(w.points[1].dayChange - 10) < 1e-9 && w.maxDrawdownPct == 0, "whatIf daily change / no drawdown on uptrend")
let sh = Simulator.whatIf(candles: lin, entry: lin[10].date, quantity: 10, side: .short)!
check(abs(sh.pnl + w.pnl) < 1e-9 && sh.maxDrawdownPct < 0, "whatIf short mirrors long")
let ex = Simulator.whatIf(candles: lin, entry: lin[10].date, exit: lin[20].date, quantity: 1, side: .long)!
check(ex.points.count == 11 && abs(ex.pnl - 10) < 1e-9, "whatIf with exit date (\(ex.points.count) pts)")
check(Simulator.whatIf(candles: lin, entry: Date.distantFuture, quantity: 1, side: .long) == nil, "whatIf entry after data -> nil")
var tr = PaperTrade(symbol: "X", side: .long, quantity: 5, entryPrice: 100)
check(abs(tr.pnl(at: 110) - 50) < 1e-9 && tr.isOpen, "paper trade open pnl")
tr.exitPrice = 90
check(abs(tr.pnl(at: 500) + 50) < 1e-9 && !tr.isOpen, "paper trade closed pnl fixed at exit")
let sr = Simulator.followSignals(candles: up)!
check(sr.points.count > 100 && sr.daysInMarket >= 0 && sr.daysInMarket <= 1, "followSignals runs (strategy \(sr.strategyReturn), hold \(sr.buyAndHoldReturn))")
check(abs(sr.buyAndHoldReturn - (up.last!.close / up[60].close - 1)) < 1e-9, "followSignals buy&hold matches price move")

// Live checks (free sources): `swift run verify --live`
if CommandLine.arguments.contains("--live") {
    let c = try await MarketData().history(symbol: "AAPL")
    check(c.count > 100, "live history AAPL (\(c.count) candles, last \(c.last!.close))")
    let n = try await NewsSentimentClient().fetch(symbol: "AAPL")
    check(!n.headlines.isEmpty, "live news AAPL (\(n.headlines.count) headlines, score \(n.score))")
    let fl = try await EdgarClient().fundamentals(symbol: "AAPL")
    check(fl.isUsable, "live edgar AAPL (\(fl.summary))")
    if let p = Predictor.predict(candles: c, news: n, fundamentals: fl) {
        print("AAPL:", p.signal.rawValue, String(format: "score %.2f exp %+.2f%% conf %.0f%%", p.score, p.expectedReturn*100, p.confidence*100),
              "backtest:", p.backtest.map { "\($0.hitRate) of \($0.samples) vs base \($0.baseline)" } ?? "n/a")
    }
}
exit(failures == 0 ? 0 : 1)
