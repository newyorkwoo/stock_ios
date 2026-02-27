import Foundation

// MARK: - TAIEX Record
struct TaiexRecord: Codable, Identifiable {
    var id: String { date }
    let date: String
    let open: Double
    let high: Double
    let low: Double
    let close: Double
    let volume: Int
    
    var dateObject: Date? {
        Self.dateFormatter.date(from: date)
    }
    
    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()
}

// MARK: - Stock Record
struct StockRecord: Codable {
    let date: String
    let open: Double
    let high: Double
    let low: Double
    let close: Double
    let volume: Int
}

// MARK: - Stock Names (code → name mapping)
typealias StockNameMap = [String: String]

// MARK: - Stock Data (code → [records])
typealias AllStocksData = [String: [StockRecord]]

// MARK: - Correlation Result
struct CorrelationResult: Identifiable {
    var id: String { stockId }
    let stockId: String
    let stockName: String
    let correlation: Double
    let dataPoints: Int
}

// MARK: - Black Period (大跌波段)
struct BlackPeriod {
    let startIndex: Int
    let endIndex: Int
    let startDate: String
    let endDate: String
    let highDate: String
    let lowDate: String
    let change: Double  // negative percentage
}

// MARK: - Chart Data Point (for overlay)
struct OverlayPoint: Identifiable {
    var id: String { date }
    let date: String
    let close: Double
}

// MARK: - MA Data Point
struct MAPoint {
    let index: Int
    let date: String
    let value: Double
}
