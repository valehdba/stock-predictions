import Foundation

/// Transparent, rules-based predictor. Combines trend, momentum and mean-reversion factors
/// into a score in [-1, 1], projects a damped drift forecast with a volatility band, and
/// walk-forward backtests its own directional calls so the user sees how (un)reliable it is.
public enum Predictor {
    public static let minimumCandles = 60

    public static func predict(candles: [Candle], horizonDays: Int = 5, runBacktest: Bool = true, news: NewsSummary? = nil, fundamentals: FundamentalsSummary? = nil) -> Prediction? {
        let closes = candles.map(\.close)
        guard closes.count >= minimumCandles, let last = closes.last,
              let sigma = Indicators.dailyVolatility(closes),
              var factors = factors(for: closes) else { return nil }
        if let news, news.headlines.count >= 3 {
            let v = min(max(news.score * 2, -1), 1)
            factors.append(Factor(name: "News sentiment (7d)",
                                  detail: "\(news.headlines.count) headlines, avg " + String(format: "%+.2f", news.score), value: v, weight: 0.10))
        }
        if let fu = fundamentals, fu.isUsable {
            factors.append(Factor(name: "Fundamentals (SEC)", detail: fu.summary, value: fu.score, weight: 0.10))
        }

        let score = combine(factors)

        // Forecast: damped blend of recent trend and the signal score, scaled by volatility.
        let drift = Indicators.trend(closes, 30)
        let trendDrift = (drift?.slope ?? 0) * (drift?.r2 ?? 0)       // only trust well-fitting trends
        let dailyMu = 0.5 * trendDrift + 0.1 * score * sigma
        let cal = Calendar(identifier: .gregorian)
        let start = candles.last!.date
        var points: [ForecastPoint] = []
        var day = start
        var added = 0
        while added < horizonDays {
            day = cal.date(byAdding: .day, value: 1, to: day)!
            if cal.isDateInWeekend(day) { continue }
            added += 1
            let t = Double(added)
            let mid = last * exp(dailyMu * t)
            let band = 1.28 * sigma * t.squareRoot()                  // ~80% interval
            points.append(ForecastPoint(date: day, expected: mid,
                                        low: last * exp(dailyMu * t - band),
                                        high: last * exp(dailyMu * t + band)))
        }
        let expRet = (points.last!.expected / last) - 1

        let bt = runBacktest ? backtest(closes: closes, horizon: horizonDays) : nil
        let agreement = abs(factors.map { $0.value.sign }.reduce(0, +)) / Double(factors.count)
        // Out-of-sample tests (30 large caps, 5y, 5-day horizon) showed ~50% direction accuracy for every
        // technical factor, so confidence is deliberately low and capped at 50%. The only way to earn
        // more is for this stock's own backtest to beat the better of "always up" / "always down".
        var conf = 0.10 + 0.20 * agreement + 0.10 * abs(score)
        if let bt, bt.samples >= 30 {
            conf += 0.30 * max(0, bt.hitRate - max(bt.baseline, 1 - bt.baseline)) * 4
        }
        conf = min(max(conf, 0.05), 0.50)

        return Prediction(score: score, signal: Signal(score: score), confidence: conf,
                          horizonDays: horizonDays, expectedReturn: expRet,
                          forecast: points, factors: factors, backtest: bt)
    }

    public static func factors(for c: [Double]) -> [Factor]? {
        guard let last = c.last, let s20 = Indicators.sma(c, 20), let s50 = Indicators.sma(c, 50),
              let rsi = Indicators.rsi(c), let macd = Indicators.macd(c),
              let pb = Indicators.percentB(c), c.count > 11 else { return nil }
        let mom = last / c[c.count - 11] - 1
        func clamp(_ v: Double) -> Double { min(max(v, -1), 1) }
        let pct = { (v: Double) in String(format: "%+.1f%%", v * 100) }

        return [
            Factor(name: "Trend (price vs SMA50)", detail: "\(pct(last / s50 - 1)) vs 50-day average",
                   value: clamp((last / s50 - 1) * 10), weight: 0.25),
            Factor(name: "Trend (SMA20 vs SMA50)", detail: s20 > s50 ? "Short-term above long-term" : "Short-term below long-term",
                   value: clamp((s20 / s50 - 1) * 20), weight: 0.15),
            Factor(name: "Momentum (10d)", detail: "\(pct(mom)) over 10 sessions", value: clamp(mom * 8), weight: 0.15),
            Factor(name: "MACD", detail: macd.histogram >= macd.prevHistogram ? "Histogram rising" : "Histogram falling",
                   value: clamp(macd.histogram / last * 400) * 0.7 + (macd.histogram >= macd.prevHistogram ? 0.3 : -0.3), weight: 0.2),
            // Mean reversion: oversold is bullish, overbought is bearish.
            Factor(name: "RSI(14)", detail: String(format: "%.0f", rsi) + (rsi < 30 ? " – oversold" : rsi > 70 ? " – overbought" : " – neutral"),
                   value: clamp((50 - rsi) / 25) * (rsi < 30 || rsi > 70 ? 1 : 0.3), weight: 0.15),
            Factor(name: "Bollinger %B", detail: String(format: "%.2f", pb), value: clamp((0.5 - pb) * 2) * 0.6, weight: 0.10),
        ]
    }

    /// Technical-only score in [-1, 1] for a price series, or nil if there is too little data.
    public static func score(closes: [Double]) -> Double? { factors(for: closes).map(combine) }

    static func combine(_ f: [Factor]) -> Double {
        let wsum = f.map(\.weight).reduce(0, +)
        return min(max(f.map { $0.value * $0.weight }.reduce(0, +) / wsum, -1), 1)
    }

    /// Walk-forward: at each past day use only data up to that day, compare call vs realised move.
    static func backtest(closes c: [Double], horizon h: Int) -> Backtest? {
        let warmup = 60
        guard c.count > warmup + h + 10 else { return nil }
        var hits = 0, n = 0, ups = 0
        for t in warmup..<(c.count - h) {
            guard let f = factors(for: Array(c[0...t])) else { continue }
            let s = combine(f)
            guard abs(s) >= 0.15 else { continue }                      // only count non-"Hold" calls
            let realised = c[t + h] / c[t] - 1
            n += 1
            if (s > 0) == (realised > 0) { hits += 1 }
            if realised > 0 { ups += 1 }
        }
        guard n > 0 else { return nil }
        return Backtest(samples: n, hitRate: Double(hits) / Double(n), baseline: Double(ups) / Double(n))
    }
}

private extension Double {
    var sign: Double { self > 0 ? 1 : self < 0 ? -1 : 0 }
}
