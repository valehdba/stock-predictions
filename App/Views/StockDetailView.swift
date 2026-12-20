import SwiftUI
import Charts
import StockCore

struct StockDetailView: View {
    @Environment(WatchlistStore.self) private var store
    let symbol: String
    @State private var model = StockViewModel()
    #if DEBUG
    @State private var showWhatIf = false
    private let autoOpenWhatIf = UserDefaults.standard.bool(forKey: "openWhatIf")      // simulator check: -openWhatIf YES
    #else
    @State private var showWhatIf = false
    #endif

    var body: some View {
        ScrollView {
            switch model.state {
            case .loading:
                ProgressView().padding(.top, 80)
            case .failed(let msg):
                ContentUnavailableView("Unavailable", systemImage: "chart.line.downtrend.xyaxis", description: Text(msg))
                Button("Retry") { Task { await model.load(symbol, client: store.client) } }
            case .loaded:
                if let p = model.prediction { content(p) }
            }
        }
        .navigationTitle(symbol)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showWhatIf) { WhatIfView(symbol: symbol, candles: model.candles) }
        .task {
            await model.load(symbol, client: store.client)
            #if DEBUG
            if autoOpenWhatIf { showWhatIf = true }
            #endif
        }
    }

    @ViewBuilder
    private func content(_ p: Prediction) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                VStack(alignment: .leading) {
                    Text(model.lastClose ?? 0, format: .number.precision(.fractionLength(2)))
                        .font(.system(size: 34, weight: .bold)).monospacedDigit()
                    Text(String(format: "%+.2f%% expected over %d trading days", p.expectedReturn * 100, p.horizonDays))
                        .font(.subheadline).foregroundStyle(p.expectedReturn >= 0 ? .green : .red)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    SignalBadge(signal: p.signal)
                    Text("Experimental · confidence \(Int(p.confidence * 100))%").font(.caption).foregroundStyle(.secondary)
                }
            }

            chart(p)

            GroupBox("Why this signal") {
                VStack(spacing: 12) {
                    ForEach(p.factors) { f in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(f.name).font(.subheadline)
                                Text(f.detail).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            FactorBar(value: f.value).frame(width: 90, height: 8)
                        }
                    }
                }
            }

            PaperTradeCard(symbol: symbol, price: model.lastClose ?? 0)

            NavigationLink {
                WhatIfView(symbol: symbol, candles: model.candles)
            } label: {
                Label("What if I had traded? (time machine)", systemImage: "clock.arrow.circlepath")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            if let b = p.backtest {
                GroupBox("Track record (this stock, past year)") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Correct direction \(Int(b.hitRate * 100))% of \(b.samples) calls")
                            .font(.subheadline)
                        Text("For comparison, the price rose in \(Int(b.baseline * 100))% of \(p.horizonDays)-day windows.")
                            .font(.caption).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if let n = model.news, !n.headlines.isEmpty {
                GroupBox("Recent headlines (on-device sentiment)") {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(n.headlines.prefix(6)) { h in
                            HStack(alignment: .top) {
                                Circle().fill(h.sentiment > 0.1 ? .green : h.sentiment < -0.1 ? .red : .gray)
                                    .frame(width: 8, height: 8).padding(.top, 6)
                                VStack(alignment: .leading) {
                                    Text(h.title).font(.subheadline)
                                    if !h.source.isEmpty { Text(h.source).font(.caption).foregroundStyle(.secondary) }
                                }
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            Text("Experimental. In backtests on 30 large-cap US stocks over 5 years, these indicators predicted 5-day direction no better than chance (~50%). Educational use only. Not financial advice. Models cannot predict markets reliably; past performance does not guarantee future results.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .padding()
    }

    private func chart(_ p: Prediction) -> some View {
        let recent = Array(model.candles.suffix(45))
        let lows = recent.map(\.close) + p.forecast.map(\.low)
        let highs = recent.map(\.close) + p.forecast.map(\.high)
        return Chart {
            ForEach(recent) { c in
                LineMark(x: .value("Date", c.date), y: .value("Close", c.close), series: .value("s", "Price"))
                    .foregroundStyle(.blue)
            }
            if let last = recent.last {   // anchor the forecast at today's close
                AreaMark(x: .value("Date", last.date), yStart: .value("Low", last.close), yEnd: .value("High", last.close))
                    .foregroundStyle(.orange.opacity(0.2))
                LineMark(x: .value("Date", last.date), y: .value("Forecast", last.close), series: .value("s", "Forecast"))
                    .foregroundStyle(.orange)
            }
            ForEach(p.forecast) { f in
                AreaMark(x: .value("Date", f.date), yStart: .value("Low", f.low), yEnd: .value("High", f.high))
                    .foregroundStyle(.orange.opacity(0.2))
                LineMark(x: .value("Date", f.date), y: .value("Forecast", f.expected), series: .value("s", "Forecast"))
                    .foregroundStyle(.orange).lineStyle(StrokeStyle(lineWidth: 2, dash: [4, 3]))
            }
        }
        .chartYScale(domain: (lows.min() ?? 0) * 0.98 ... (highs.max() ?? 1) * 1.02)
        .frame(height: 220)
    }
}

struct FactorBar: View {
    let value: Double   // -1...1
    var body: some View {
        GeometryReader { g in
            ZStack {
                Capsule().fill(.quaternary)
                Capsule().fill(value >= 0 ? Color.green : Color.red)
                    .frame(width: g.size.width / 2 * abs(value))
                    .frame(maxWidth: .infinity, alignment: value >= 0 ? .leading : .trailing)
                    .offset(x: value >= 0 ? g.size.width / 2 : -g.size.width / 2)
                    .mask(Capsule())
            }
        }
    }
}
