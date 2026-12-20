import Foundation
import StockCore

setvbuf(stdout, nil, _IONBF, 0)

let symbols = ["AAPL","MSFT","NVDA","GOOGL","AMZN","META","TSLA","JPM","BAC","XOM","CVX","JNJ","PFE","UNH","WMT",
               "KO","PEP","PG","HD","DIS","NFLX","INTC","AMD","BA","CAT","GE","T","VZ","MRK","COST"]
let horizon = 5
let cache = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "/tmp/tune-cache.json")

// 1. Price history (cached on disk so reruns don't hit Yahoo).
struct Cache: Codable { var data: [String: [Candle]] }
var history = (try? JSONDecoder().decode(Cache.self, from: Data(contentsOf: cache)))?.data ?? [:]
let client = YahooFinanceClient()
for s in symbols where history[s] == nil {
    do { history[s] = try await client.history(symbol: s, range: "5y"); print("fetched", s, history[s]!.count) }
    catch { print("skip", s, error.localizedDescription) }
    try? await Task.sleep(for: .milliseconds(400))
}
try JSONEncoder().encode(Cache(data: history)).write(to: cache)

// 2. Precompute factor vectors + realised forward return for every (stock, day).
struct Sample { let v: [Double]; let r: Double; let frac: Double }   // frac = position in stock's timeline 0...1
var samples: [Sample] = []
for (_, candles) in history {
    let c = candles.map(\.close)
    guard c.count > 200 else { continue }
    let lo = 60, hi = c.count - horizon - 1
    for t in lo...hi {
        guard let f = Predictor.factors(for: Array(c[0...t])) else { continue }
        samples.append(Sample(v: f.map(\.value), r: c[t + horizon] / c[t] - 1, frac: Double(t - lo) / Double(hi - lo)))
    }
}
let train = samples.filter { $0.frac < 0.7 }, test = samples.filter { $0.frac >= 0.7 }
print("stocks:", history.count, "samples:", samples.count, "train:", train.count, "test:", test.count)

// 3. Evaluation: long/short expectancy per call, hit rate, coverage.
struct Stats { var calls = 0, hits = 0; var edge = 0.0; var n = 0
    var hitRate: Double { calls > 0 ? Double(hits) / Double(calls) : 0 }
    var edgePerCall: Double { calls > 0 ? edge / Double(calls) : 0 }
    var coverage: Double { n > 0 ? Double(calls) / Double(n) : 0 } }

func evaluate(_ w: [Double], _ set: [Sample]) -> Stats {
    var st = Stats(); st.n = set.count
    let wsum = w.reduce(0, +)
    for s in set {
        var sc = 0.0; for i in 0..<w.count { sc += s.v[i] * w[i] }
        sc /= wsum
        guard abs(sc) >= 0.15 else { continue }
        st.calls += 1
        let dir: Double = sc > 0 ? 1 : -1
        st.edge += dir * s.r
        if dir * s.r > 0 { st.hits += 1 }
    }
    return st
}
func baseline(_ set: [Sample]) -> (up: Double, mean: Double) {
    (Double(set.filter { $0.r > 0 }.count) / Double(set.count), set.map(\.r).reduce(0, +) / Double(set.count))
}

// 4. Random search on TRAIN only; require >= 10% coverage so it can't just stop calling.
let names = ["Trend price/SMA50", "Trend SMA20/50", "Momentum 10d", "MACD", "RSI", "Bollinger"]
let current = [0.25, 0.15, 0.15, 0.20, 0.15, 0.10]
var best = current, bestEdge = evaluate(current, train).edgePerCall
var rng = SystemRandomNumberGenerator()
for _ in 0..<20_000 {
    let w = (0..<6).map { _ in -log(Double.random(in: 1e-9...1, using: &rng)) }    // Dirichlet(1)
    let st = evaluate(w, train)
    if st.coverage >= 0.10 && st.edgePerCall > bestEdge { best = w.map { $0 / w.reduce(0, +) }; bestEdge = st.edgePerCall }
}

func row(_ label: String, _ w: [Double]) {
    let a = evaluate(w, train), b = evaluate(w, test)
    print(String(format: "%-10@ train: hit %.1f%% edge %+.3f%% cov %2.0f%% | TEST: hit %.1f%% edge %+.3f%% cov %2.0f%% (%d calls)",
                 label as NSString, a.hitRate*100, a.edgePerCall*100, a.coverage*100, b.hitRate*100, b.edgePerCall*100, b.coverage*100, b.calls))
}
let bt = baseline(test), btr = baseline(train)
print(String(format: "\nbuy&hold: train up %.1f%% mean %+.3f%% | TEST up %.1f%% mean %+.3f%% (per %dd window)", btr.up*100, btr.mean*100, bt.up*100, bt.mean*100, horizon))
row("current", current)
row("equal", Array(repeating: 1.0/6, count: 6))
row("tuned", best)
print("\nweights (current -> tuned):")
for i in 0..<6 { print(String(format: "  %-18@ %.2f -> %.2f", names[i] as NSString, current[i], best[i])) }

// Per-factor test edge, to see which signals carry information at all.
print("\nsingle-factor test edge (long/short, |v|>=0.15):")
for i in 0..<6 {
    var w = [Double](repeating: 1e-9, count: 6); w[i] = 1
    let b = evaluate(w, test)
    print(String(format: "  %-18@ hit %.1f%% edge %+.3f%% (%d calls)", names[i] as NSString, b.hitRate*100, b.edgePerCall*100, b.calls))
}
