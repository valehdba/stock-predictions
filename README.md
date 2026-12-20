# Stock Predictions (iOS)

SwiftUI app (iOS 17+) that pulls daily prices (Yahoo Finance, free/keyless) , news headlines (Google News RSS, scored on-device with Apple NaturalLanguage) and fundamentals (SEC EDGAR) and produces a transparent,
rules-based prediction: Buy/Hold/Sell signal, 5-day forecast with an 80% band, per-factor
explanation, and a walk-forward backtest of its own track record.

## Run
```bash
brew install xcodegen
xcodegen generate
open StockPredictions.xcodeproj   # pick a simulator, press Run
```
If `xcodebuild` complains about Command Line Tools: `sudo xcode-select -s /Applications/Xcode.app`.

## Paper trading and "what if"
- **Buy / Short** on any stock's page records a virtual trade at the shown price; the Portfolio tab tracks live P&L (no real orders, ever).
- **What if I had traded?** replays any past entry (and optional exit) date day by day, long or short, and compares following the model's Buy signals against simply holding.

## Layout
- `Core/` – `StockCore` Swift package: indicators, predictor, Yahoo client. Self-checks: `cd Core && swift run verify` (add `--live` to hit the free data sources)
- `App/` – SwiftUI app (watchlist, detail with Swift Charts, search)

## Caveats
- Yahoo's endpoints are unofficial; use a licensed data provider before shipping to the App Store.
- Educational only, not financial advice.
