import SwiftUI
import Charts
import StockCore

/// Time machine: "what if I had bought on that day?" with a day-by-day result.
struct WhatIfView: View {
    let symbol: String
    let candles: [Candle]

    @State private var entry: Date
    @State private var hasExit = false
    @State private var exit: Date
    @State private var quantity = 10
    @State private var side: TradeSide = .long

    init(symbol: String, candles: [Candle]) {
        self.symbol = symbol; self.candles = candles
        let i = max(candles.count - 21, 0)
        _entry = State(initialValue: candles.isEmpty ? Date() : candles[i].date)
        _exit = State(initialValue: candles.last?.date ?? Date())
    }

    private var range: ClosedRange<Date> {
        guard let a = candles.first?.date, let b = candles.last?.date else { return Date()...Date() }
        return a...b
    }
    private var result: SimResult? {
        Simulator.whatIf(candles: candles, entry: entry, exit: hasExit ? exit : nil, quantity: Double(quantity), side: side)
    }
    private var strategy: StrategyResult? { Simulator.followSignals(candles: candles) }

    var body: some View {
        if candles.isEmpty { ContentUnavailableView("No price data", systemImage: "chart.xyaxis.line") } else { content }
    }

    private var content: some View {
        List {
            Section("Scenario") {
                Picker("Side", selection: $side) { ForEach(TradeSide.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.segmented)
                DatePicker("Entry date", selection: $entry, in: range, displayedComponents: .date)
                Toggle("Sell on a date", isOn: $hasExit.animation())
                if hasExit { DatePicker("Exit date", selection: $exit, in: entry...range.upperBound, displayedComponents: .date) }
                Stepper("Shares: \(quantity)", value: $quantity, in: 1...10_000)
            }

            if let r = result {
                Section("Result") {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(money(r.pnl)).font(.title.bold()).foregroundStyle(color(r.pnl))
                            Text(pct(r.pnlPct)).foregroundStyle(color(r.pnl))
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("In \(r.entryPrice, format: .number.precision(.fractionLength(2)))").font(.caption)
                            Text("\(hasExit ? "Out" : "Now") \(r.finalPrice, format: .number.precision(.fractionLength(2)))").font(.caption)
                            Text("Max drop \(pct(r.maxDrawdownPct))").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Chart(r.points) { p in
                        AreaMark(x: .value("Date", p.date), y: .value("P&L", p.pnl))
                            .foregroundStyle((r.pnl >= 0 ? Color.green : .red).opacity(0.2))
                        LineMark(x: .value("Date", p.date), y: .value("P&L", p.pnl))
                            .foregroundStyle(r.pnl >= 0 ? .green : .red)
                        RuleMark(y: .value("Break-even", 0)).foregroundStyle(.secondary).lineStyle(StrokeStyle(dash: [3, 3]))
                    }
                    .frame(height: 180)
                }

                Section("Day by day") {
                    ForEach(r.points.reversed()) { p in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(p.date, format: .dateTime.day().month().year()).font(.subheadline)
                                Text(p.price, format: .number.precision(.fractionLength(2))).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing) {
                                Text(money(p.pnl)).font(.subheadline.monospacedDigit()).foregroundStyle(color(p.pnl))
                                Text("\(money(p.dayChange)) that day").font(.caption).foregroundStyle(color(p.dayChange))
                            }
                        }
                    }
                }
            } else {
                Section { Text("No price data on or after that date.").foregroundStyle(.secondary) }
            }

            if let s = strategy {
                Section {
                    Chart {
                        ForEach(s.points) { p in
                            LineMark(x: .value("Date", p.date), y: .value("Return", p.strategy * 100), series: .value("s", "Model"))
                                .foregroundStyle(.orange)
                            LineMark(x: .value("Date", p.date), y: .value("Return", p.buyAndHold * 100), series: .value("s", "Buy & hold"))
                                .foregroundStyle(.blue)
                        }
                    }
                    .chartYAxisLabel("% return").frame(height: 160)
                    HStack { Label("Following the model", systemImage: "circle.fill").foregroundStyle(.orange); Spacer(); Text(pct(s.strategyReturn)) }
                    HStack { Label("Just holding", systemImage: "circle.fill").foregroundStyle(.blue); Spacer(); Text(pct(s.buyAndHoldReturn)) }
                    Text("\(s.entries) entries, invested \(Int(s.daysInMarket * 100))% of days.")
                        .font(.caption).foregroundStyle(.secondary)
                } header: { Text("If you had followed the model's Buy signals") }
                footer: { Text("Replayed day by day using only data known at the time. Past results do not predict the future.") }
            }
        }
        .navigationTitle("What if · \(symbol)")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func money(_ v: Double) -> String { (v >= 0 ? "+" : "−") + abs(v).formatted(.number.precision(.fractionLength(2))) }
    private func pct(_ v: Double) -> String { String(format: "%+.1f%%", v * 100) }
    private func color(_ v: Double) -> Color { v >= 0 ? .green : .red }
}
