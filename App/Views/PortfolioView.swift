import SwiftUI
import Charts
import StockCore

@Observable
@MainActor
final class PricesModel {
    var history: [String: [Candle]] = [:]
    func load(_ symbols: Set<String>) async {
        for s in symbols where history[s] == nil {
            if let c = try? await MarketData().history(symbol: s) { history[s] = c }
        }
    }
    func latest(_ s: String) -> Double? { history[s]?.last?.close }
}

struct PortfolioView: View {
    @Environment(PaperStore.self) private var paper
    @State private var prices = PricesModel()

    private var open: [PaperTrade] { paper.trades.filter(\.isOpen) }
    private var closed: [PaperTrade] { paper.trades.filter { !$0.isOpen } }
    private func pnl(_ t: PaperTrade) -> Double { t.pnl(at: prices.latest(t.symbol) ?? t.entryPrice) }

    var body: some View {
        NavigationStack {
            List {
                if paper.trades.isEmpty {
                    ContentUnavailableView("No paper trades yet", systemImage: "banknote",
                        description: Text("Open a stock and tap Buy or Short to practice with virtual money."))
                } else {
                    Section("Total") {
                        let total = paper.trades.map(pnl).reduce(0, +)
                        Text("\(total >= 0 ? "+" : "−")\(abs(total).formatted(.number.precision(.fractionLength(2))))")
                            .font(.title.bold()).foregroundStyle(total >= 0 ? .green : .red)
                        Text("Open and closed trades combined, virtual money").font(.caption).foregroundStyle(.secondary)
                    }
                    if !open.isEmpty { section("Open", open) }
                    if !closed.isEmpty { section("Closed", closed) }
                }
            }
            .navigationTitle("Portfolio")
            .navigationDestination(for: PaperTrade.self) { TradeDetailView(tradeID: $0.id, prices: prices) }
            .task(id: paper.trades.count) { await prices.load(Set(paper.trades.map(\.symbol))) }
            .refreshable { prices.history = [:]; await prices.load(Set(paper.trades.map(\.symbol))) }
        }
    }

    private func section(_ title: String, _ list: [PaperTrade]) -> some View {
        Section(title) {
            ForEach(list) { t in
                NavigationLink(value: t) {
                    HStack {
                        VStack(alignment: .leading) {
                            Text("\(t.symbol) · \(t.side.rawValue) \(Int(t.quantity))").font(.headline)
                            Text("in \(t.entryPrice, format: .number.precision(.fractionLength(2)))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        let p = pnl(t)
                        VStack(alignment: .trailing) {
                            Text("\(p >= 0 ? "+" : "−")\(abs(p).formatted(.number.precision(.fractionLength(2))))")
                                .foregroundStyle(p >= 0 ? .green : .red).monospacedDigit()
                            Text(String(format: "%+.1f%%", t.pnlPct(at: prices.latest(t.symbol) ?? t.entryPrice) * 100))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .onDelete { paper.remove(at: $0, from: list) }
        }
    }
}

struct TradeDetailView: View {
    @Environment(PaperStore.self) private var paper
    let tradeID: UUID
    let prices: PricesModel

    var body: some View {
        if let t = paper.trades.first(where: { $0.id == tradeID }) {
            let candles = prices.history[t.symbol] ?? []
            let sim = Simulator.whatIf(candles: candles, entry: t.entryDate, exit: t.exitDate, quantity: t.quantity, side: t.side)
            let now = prices.latest(t.symbol) ?? t.entryPrice
            List {
                Section {
                    LabeledContent("Position", value: "\(t.side.rawValue) \(Int(t.quantity)) \(t.symbol)")
                    LabeledContent("Entry", value: t.entryPrice.formatted(.number.precision(.fractionLength(2))))
                    LabeledContent(t.isOpen ? "Now" : "Exit", value: (t.exitPrice ?? now).formatted(.number.precision(.fractionLength(2))))
                    LabeledContent("P&L", value: String(format: "%+.2f (%+.1f%%)", t.pnl(at: now), t.pnlPct(at: now) * 100))
                    if t.isOpen {
                        Button("Close at current price", role: .destructive) { paper.close(t.id, at: now) }
                    }
                }
                if let sim, sim.points.count > 1 {
                    Section("Day by day since entry") {
                        Chart(sim.points) { p in
                            LineMark(x: .value("Date", p.date), y: .value("P&L", p.pnl))
                            RuleMark(y: .value("Zero", 0)).foregroundStyle(.secondary).lineStyle(StrokeStyle(dash: [3, 3]))
                        }.frame(height: 160)
                        ForEach(sim.points.reversed()) { p in
                            HStack {
                                Text(p.date, format: .dateTime.day().month()); Spacer()
                                Text(String(format: "%+.2f", p.pnl)).monospacedDigit().foregroundStyle(p.pnl >= 0 ? .green : .red)
                            }
                        }
                    }
                } else {
                    Section { Text("Prices update once a day. Check back after the next trading day, or use “What if” on the stock page to replay past days right now.")
                        .font(.footnote).foregroundStyle(.secondary) }
                }
            }
            .navigationTitle(t.symbol)
        }
    }
}
