import Foundation
import NaturalLanguage

public struct Headline: Identifiable, Sendable {
    public var id: String { title }
    public let title: String
    public let source: String
    public let date: Date?
    public let sentiment: Double      // -1 ... +1
}

public struct NewsSummary: Sendable {
    public let headlines: [Headline]
    /// Mean headline sentiment, -1 ... +1
    public var score: Double { headlines.isEmpty ? 0 : headlines.map(\.sentiment).reduce(0, +) / Double(headlines.count) }
}

/// Free news via Google News RSS; sentiment scored fully on-device (Apple NaturalLanguage).
public struct NewsSentimentClient: Sendable {
    public init() {}

    public func fetch(symbol: String, limit: Int = 15) async throws -> NewsSummary {
        var comps = URLComponents(string: "https://news.google.com/rss/search")!
        comps.queryItems = [.init(name: "q", value: "\(symbol) stock when:7d"), .init(name: "hl", value: "en-US"),
                            .init(name: "gl", value: "US"), .init(name: "ceid", value: "US:en")]
        let (data, _) = try await URLSession.shared.data(from: comps.url!)
        return Self.summarize(rss: data, limit: limit)
    }

    static func summarize(rss: Data, limit: Int) -> NewsSummary {
        let items = RSSParser.parse(rss).prefix(limit)
        return NewsSummary(headlines: items.map {
            Headline(title: $0.title, source: $0.source, date: $0.date, sentiment: score($0.title))
        })
    }

    static func score(_ text: String) -> Double {
        let t = NLTagger(tagSchemes: [.sentimentScore])
        t.string = text
        let (tag, _) = t.tag(at: text.startIndex, unit: .paragraph, scheme: .sentimentScore)
        return Double(tag?.rawValue ?? "0") ?? 0
    }
}

private final class RSSParser: NSObject, XMLParserDelegate {
    struct Item { var title = "", source = "", date: Date? }
    private var items: [Item] = []
    private var cur: Item?
    private var text = ""
    private static let fmt: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"; return f
    }()

    static func parse(_ data: Data) -> [Item] {
        let p = RSSParser(); let x = XMLParser(data: data); x.delegate = p; x.parse(); return p.items
    }
    func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        if e == "item" { cur = Item() }; text = ""
    }
    func parser(_ p: XMLParser, foundCharacters s: String) { text += s }
    func parser(_ p: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) {
        let v = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch e {
        case "title": if cur != nil { cur!.title = v }
        case "source": cur?.source = v
        case "pubDate": cur?.date = Self.fmt.date(from: v)
        case "item": if let c = cur, !c.title.isEmpty { items.append(c) }; cur = nil
        default: break
        }
    }
}
