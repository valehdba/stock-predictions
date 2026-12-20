import Foundation

public struct FundamentalsSummary: Sendable {
    public let revenueGrowthYoY: Double?     // latest quarter vs same quarter a year earlier
    public let netIncomeLatest: Double?
    public let netMargin: Double?
    public let periodEnd: Date?

    /// -1 ... +1
    public var score: Double {
        var s = 0.0, w = 0.0
        if let g = revenueGrowthYoY { s += min(max(g * 4, -1), 1) * 0.6; w += 0.6 }
        if let m = netMargin { s += min(max(m * 4, -1), 1) * 0.4; w += 0.4 }
        return w > 0 ? s / w : 0
    }
    public var summary: String {
        var parts: [String] = []
        if let g = revenueGrowthYoY { parts.append(String(format: "revenue %+.0f%% YoY", g * 100)) }
        if let m = netMargin { parts.append(String(format: "net margin %.0f%%", m * 100)) }
        return parts.joined(separator: ", ")
    }
    public var isUsable: Bool { revenueGrowthYoY != nil || netMargin != nil }
}

/// Free fundamentals from SEC EDGAR (XBRL "company facts"). US-listed companies only.
public struct EdgarClient: Sendable {
    public init() {}

    private static let revenueTags = ["RevenueFromContractWithCustomerExcludingAssessedTax", "Revenues", "SalesRevenueNet"]

    public func fundamentals(symbol: String) async throws -> FundamentalsSummary {
        guard let cik = try await cik(for: symbol) else { throw YahooFinanceClient.ClientError.noData }
        let data = try await get("https://data.sec.gov/api/xbrl/companyfacts/CIK\(String(format: "%010d", cik)).json")
        return try Self.summarize(companyFacts: data)
    }

    private func cik(for symbol: String) async throws -> Int? {
        let data = try await get("https://www.sec.gov/files/company_tickers.json")
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: [String: Any]] else { return nil }
        return obj.values.first { ($0["ticker"] as? String)?.uppercased() == symbol.uppercased() }?["cik_str"] as? Int
    }

    private func get(_ url: String) async throws -> Data {
        var req = URLRequest(url: URL(string: url)!, timeoutInterval: 20)
        req.setValue("StockPredictionsApp (educational)", forHTTPHeaderField: "User-Agent")   // SEC requires a UA
        let (d, r) = try await URLSession.shared.data(for: req)
        guard (r as? HTTPURLResponse)?.statusCode == 200 else { throw YahooFinanceClient.ClientError.badResponse }
        return d
    }

    struct Fact { let start: Date, end: Date, val: Double }

    static func summarize(companyFacts data: Data) throws -> FundamentalsSummary {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let gaap = (root["facts"] as? [String: Any])?["us-gaap"] as? [String: Any]
        else { throw YahooFinanceClient.ClientError.noData }

        func quarters(_ tags: [String]) -> [Fact] {
            for tag in tags {
                guard let units = ((gaap[tag] as? [String: Any])?["units"] as? [String: Any])?["USD"] as? [[String: Any]] else { continue }
                let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = TimeZone(identifier: "UTC"); f.locale = Locale(identifier: "en_US_POSIX")
                var byEnd: [Date: Fact] = [:]
                for u in units {
                    guard let s = (u["start"] as? String).flatMap(f.date), let e = (u["end"] as? String).flatMap(f.date),
                          let v = u["val"] as? Double ?? (u["val"] as? Int).map(Double.init) else { continue }
                    let days = e.timeIntervalSince(s) / 86_400
                    if days > 80 && days < 100 { byEnd[e] = Fact(start: s, end: e, val: v) }   // single-quarter durations
                }
                let facts = byEnd.values.sorted { $0.end < $1.end }
                if facts.count >= 5 { return facts }
            }
            return []
        }
        func yoy(_ q: [Fact]) -> (latest: Fact, prior: Fact)? {
            guard let l = q.last else { return nil }
            guard let p = q.first(where: { abs($0.end.timeIntervalSince(l.end) + 365 * 86_400) < 20 * 86_400 }) else { return nil }
            return (l, p)
        }

        let rev = quarters(revenueTags), ni = quarters(["NetIncomeLoss"])
        let r = yoy(rev)
        let growth = r.flatMap { $0.prior.val > 0 ? $0.latest.val / $0.prior.val - 1 : nil }
        let latestNI = ni.last, latestRev = rev.last
        let margin: Double? = (latestNI != nil && latestRev != nil && latestNI!.end == latestRev!.end && latestRev!.val > 0)
            ? latestNI!.val / latestRev!.val : nil
        return FundamentalsSummary(revenueGrowthYoY: growth, netIncomeLatest: latestNI?.val, netMargin: margin, periodEnd: rev.last?.end)
    }
}
