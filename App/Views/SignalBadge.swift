import SwiftUI
import StockCore

extension Signal {
    var color: Color {
        switch self {
        case .strongBuy, .buy: .green
        case .hold: .orange
        case .sell, .strongSell: .red
        }
    }
}

struct SignalBadge: View {
    let signal: Signal
    var body: some View {
        Label(signal.rawValue, systemImage: signal.systemImage)
            .font(.caption.bold())
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(signal.color.opacity(0.15), in: Capsule())
            .foregroundStyle(signal.color)
    }
}
