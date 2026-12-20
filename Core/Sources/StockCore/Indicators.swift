import Foundation

/// Classic technical indicators. All functions are pure and return `nil`/empty on insufficient data.
public enum Indicators {
    public static func sma(_ x: [Double], _ n: Int) -> Double? {
        guard n > 0, x.count >= n else { return nil }
        return x.suffix(n).reduce(0, +) / Double(n)
    }

    /// EMA series aligned to input (first n-1 values seeded by running SMA).
    public static func emaSeries(_ x: [Double], _ n: Int) -> [Double] {
        guard n > 0, !x.isEmpty else { return [] }
        let k = 2.0 / Double(n + 1)
        var out = [Double](); out.reserveCapacity(x.count)
        var e = x[0]
        for v in x { e = v * k + e * (1 - k); out.append(e) }
        return out
    }

    /// Wilder's RSI.
    public static func rsi(_ x: [Double], _ n: Int = 14) -> Double? {
        guard x.count > n else { return nil }
        var gain = 0.0, loss = 0.0
        for i in 1...n {
            let d = x[i] - x[i - 1]
            if d >= 0 { gain += d } else { loss -= d }
        }
        var ag = gain / Double(n), al = loss / Double(n)
        if x.count > n + 1 {
            for i in (n + 1)..<x.count {
                let d = x[i] - x[i - 1]
                ag = (ag * Double(n - 1) + max(d, 0)) / Double(n)
                al = (al * Double(n - 1) + max(-d, 0)) / Double(n)
            }
        }
        if al == 0 { return 100 }
        return 100 - 100 / (1 + ag / al)
    }

    public struct MACD: Sendable { public let line, signal, histogram, prevHistogram: Double }

    public static func macd(_ x: [Double]) -> MACD? {
        guard x.count >= 35 else { return nil }
        let e12 = emaSeries(x, 12), e26 = emaSeries(x, 26)
        let line = zip(e12, e26).map { $0 - $1 }
        let sig = emaSeries(line, 9)
        let h = zip(line, sig).map { $0 - $1 }
        return MACD(line: line.last!, signal: sig.last!, histogram: h.last!, prevHistogram: h[h.count - 2])
    }

    /// Bollinger %B: 0 = lower band, 1 = upper band.
    public static func percentB(_ x: [Double], _ n: Int = 20, k: Double = 2) -> Double? {
        guard let m = sma(x, n) else { return nil }
        let w = x.suffix(n)
        let sd = (w.map { ($0 - m) * ($0 - m) }.reduce(0, +) / Double(n)).squareRoot()
        guard sd > 0 else { return 0.5 }
        return (x.last! - (m - k * sd)) / (2 * k * sd)
    }

    /// Standard deviation of daily log returns.
    public static func dailyVolatility(_ x: [Double], _ n: Int = 30) -> Double? {
        guard x.count > 2 else { return nil }
        let w = Array(x.suffix(n + 1))
        let r = zip(w.dropFirst(), w).map { log($0 / $1) }
        let m = r.reduce(0, +) / Double(r.count)
        return (r.map { ($0 - m) * ($0 - m) }.reduce(0, +) / Double(max(r.count - 1, 1))).squareRoot()
    }

    /// Least-squares slope of log price over the last n points (per-day drift) and R².
    public static func trend(_ x: [Double], _ n: Int = 30) -> (slope: Double, r2: Double)? {
        guard x.count >= n, n > 2 else { return nil }
        let y = x.suffix(n).map { log($0) }
        let nn = Double(n)
        let xm = (nn - 1) / 2, ym = y.reduce(0, +) / nn
        var sxy = 0.0, sxx = 0.0, syy = 0.0
        for (i, v) in y.enumerated() {
            let dx = Double(i) - xm, dy = v - ym
            sxy += dx * dy; sxx += dx * dx; syy += dy * dy
        }
        guard sxx > 0 else { return nil }
        return (sxy / sxx, syy > 0 ? (sxy * sxy) / (sxx * syy) : 0)
    }
}
