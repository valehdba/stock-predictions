import SwiftUI
import StockCore

struct SearchView: View {
    @Environment(WatchlistStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [SymbolMatch] = []

    var body: some View {
        NavigationStack {
            List(results) { m in
                Button {
                    store.add(m.symbol); dismiss()
                } label: {
                    VStack(alignment: .leading) {
                        Text(m.symbol).font(.headline)
                        Text("\(m.name) · \(m.exchange)").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .overlay { if results.isEmpty && !query.isEmpty { ContentUnavailableView.search(text: query) } }
            .navigationTitle("Add Stock")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Ticker or company")
            .task(id: query) {
                guard query.count >= 1 else { results = []; return }
                try? await Task.sleep(for: .milliseconds(300))      // debounce; cancelled when query changes
                guard !Task.isCancelled else { return }
                results = (try? await store.client.search(query)) ?? []
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}
