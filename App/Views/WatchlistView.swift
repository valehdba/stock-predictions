import SwiftUI
import StockCore

struct WatchlistView: View {
    @Environment(WatchlistStore.self) private var store
    @State private var showSearch = false
    // Launch arg `-openSymbol AAPL` deep-links to a stock (handy for simulator checks).
    @State private var path: [String] = UserDefaults.standard.string(forKey: "openSymbol").map { [$0] } ?? []

    var body: some View {
        NavigationStack(path: $path) {
            List {
                ForEach(store.symbols, id: \.self) { sym in
                    NavigationLink(value: sym) { WatchlistRow(symbol: sym) }
                }
                .onDelete(perform: store.remove)

                Section {
                    Text("Experimental signals from a simple technical-analysis model. Backtests show no reliable edge over chance. For education only, not financial advice.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Predictions")
            .navigationDestination(for: String.self) { StockDetailView(symbol: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add", systemImage: "plus") { showSearch = true }
                }
                ToolbarItem(placement: .topBarLeading) { EditButton() }
            }
            .sheet(isPresented: $showSearch) { SearchView() }
        }
    }
}

struct WatchlistRow: View {
    @Environment(WatchlistStore.self) private var store
    let symbol: String
    @State private var model = StockViewModel()

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(symbol).font(.headline)
                if let p = model.prediction {
                    Text(String(format: "%+.1f%% in %dd", p.expectedReturn * 100, p.horizonDays))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            switch model.state {
            case .loading: ProgressView()
            case .failed: Image(systemName: "exclamationmark.triangle").foregroundStyle(.secondary)
            case .loaded:
                VStack(alignment: .trailing, spacing: 4) {
                    Text(model.lastClose ?? 0, format: .number.precision(.fractionLength(2))).monospacedDigit()
                    if let p = model.prediction { SignalBadge(signal: p.signal) }
                }
            }
        }
        .task { await model.load(symbol, client: store.client) }
    }
}
