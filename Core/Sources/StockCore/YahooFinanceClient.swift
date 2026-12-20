import Foundation

/// Minimal client for Yahoo Finance's public (unofficial, keyless) endpoints.
/// For production use, swap in a licensed provider (Polygon, Alpha Vantage, IEX, ...).
public struct YahooFinanceClient: Sendable {
    public enum ClientError: LocalizedError {
        case badResponse, noData
        public var errorDescription: String? {
            switch self {
            case .badResponse: "The market data service returned an unexpected response."
            case .noData: "No price data available for this symbol."
            }
        }
    }

    private let session: URLSession
    private let host: String
    public init(session: URLSession = .shared, host: String = "query1.finance.yahoo.com") {
        self.session = session; self.host = host
    }

    public func history(symbol: String, range: String = "1y") async throws -> [Candle] {
        var comps = URLComponents(string: "https://\(host)/v8/finance/chart/\(symbol.uppercased())")!
        comps.queryItems = [.init(name: "range", value: range), .init(name: "interval", value: "1d")]
        let data = try await get(comps.url!)
        return try Self.parseChart(data)
    }

    public func search(_ query: String) async throws -> [SymbolMatch] {
        var comps = URLComponents(string: "https://\(host)/v1/finance/search")!
        comps.queryItems = [.init(name: "q", value: query), .init(name: "quotesCount", value: "8"), .init(name: "newsCount", value: "0")]
        let data = try await get(comps.url!)
        return Self.parseSearch(data)
    }

    private func get(_ url: URL) async throws -> Data {
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await session.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw ClientError.badResponse }
        return data
    }

    // MARK: Parsing (internal for tests)

    struct Chart: Decodable {
        struct Result: Decodable {
            struct Indicators: Decodable {
                struct Quote: Decodable {
                    let open, high, low, close, volume: [Double?]
                }
                let quote: [Quote]
            }
            let timestamp: [TimeInterval]?
            let indicators: Indicators
        }
        struct Body: Decodable { let result: [Result]? }
        let chart: Body
    }

    static func parseChart(_ data: Data) throws -> [Candle] {
        guard let r = try JSONDecoder().decode(Chart.self, from: data).chart.result?.first,
              let ts = r.timestamp, let q = r.indicators.quote.first else { throw ClientError.noData }
        var out: [Candle] = []
        for (i, t) in ts.enumerated() {
            guard i < q.close.count, let c = q.close[i], let o = q.open[i],
                  let h = q.high[i], let l = q.low[i] else { continue }   // skip halted/null days
            out.append(Candle(date: Date(timeIntervalSince1970: t), open: o, high: h, low: l, close: c,
                              volume: q.volume[i] ?? 0))
        }
        guard !out.isEmpty else { throw ClientError.noData }
        return out
    }

    static func parseSearch(_ data: Data) -> [SymbolMatch] {
        struct S: Decodable {
            struct Q: Decodable { let symbol: String?; let shortname: String?; let longname: String?; let exchDisp: String?; let quoteType: String? }
            let quotes: [Q]
        }
        guard let s = try? JSONDecoder().decode(S.self, from: data) else { return [] }
        return s.quotes.compactMap { q in
            guard let sym = q.symbol, q.quoteType == "EQUITY" || q.quoteType == "ETF" else { return nil }
            return SymbolMatch(symbol: sym, name: q.shortname ?? q.longname ?? sym, exchange: q.exchDisp ?? "")
        }
    }
}

/// Free, keyless price history: tries Yahoo's primary host, then its secondary host.
public struct MarketData: Sendable {
    public init() {}
    public func history(symbol: String) async throws -> [Candle] {
        do { return try await YahooFinanceClient().history(symbol: symbol) }
        catch { return try await YahooFinanceClient(host: "query2.finance.yahoo.com").history(symbol: symbol) }
    }
}
