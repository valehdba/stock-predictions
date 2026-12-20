import SwiftUI
import StockCore

/// Virtual buy/short at the displayed price.
struct PaperTradeCard: View {
    @Environment(PaperStore.self) private var paper
    let symbol: String
    let price: Double
    @State private var quantity = 10
    @State private var confirmation: String?

    var body: some View {
        GroupBox("Paper trading (virtual money)") {
            VStack(alignment: .leading, spacing: 12) {
                Stepper("Shares: \(quantity)", value: $quantity, in: 1...10_000)
                Text("Cost at \(price, format: .number.precision(.fractionLength(2))): \(Double(quantity) * price, format: .number.precision(.fractionLength(2)))")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button { trade(.long) } label: { Label("Buy", systemImage: "arrow.up.right").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent).tint(.green)
                    Button { trade(.short) } label: { Label("Short", systemImage: "arrow.down.right").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent).tint(.red)
                }
                if let confirmation { Text(confirmation).font(.footnote).foregroundStyle(.green) }
            }
        }
    }

    private func trade(_ side: TradeSide) {
        paper.open(symbol: symbol, side: side, quantity: Double(quantity), price: price)
        confirmation = "Virtual \(side == .long ? "buy" : "short") recorded. Track it in the Portfolio tab."
    }
}
