import Foundation

/// TWSE API 服務 — 從台灣證交所取得加權指數與股票資料
actor TWSEService {
    
    static let shared = TWSEService()
    
    private let session: URLSession
    private let decoder = JSONDecoder()
    
    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: config)
    }
    
    // MARK: - TAIEX OHLC (MI_5MINS_HIST)
    
    /// 從 TWSE MI_5MINS_HIST API 取得某月的加權指數 OHLC
    func fetchTaiexOHLC(yearMonth: String) async throws -> [TaiexRecord] {
        // yearMonth format: "YYYYMM01"
        let urlStr = "https://www.twse.com.tw/indicesReport/MI_5MINS_HIST?response=json&date=\(yearMonth)"
        guard let url = URL(string: urlStr) else {
            throw TWError.invalidURL
        }
        
        let (data, _) = try await session.data(from: url)
        
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rows = json["data"] as? [[String]] else {
            return []
        }
        
        var records: [TaiexRecord] = []
        for row in rows {
            guard row.count >= 5 else { continue }
            
            // 日期：民國年 115/02/06 → 2026-02-06
            let parts = row[0].split(separator: "/")
            guard parts.count == 3,
                  let rocYear = Int(parts[0]) else { continue }
            let year = rocYear + 1911
            let month = String(parts[1])
            let day = String(parts[2])
            let dateStr = String(format: "%d-%@-%@", year,
                                 month.count == 1 ? "0\(month)" : month,
                                 day.count == 1 ? "0\(day)" : day)
            
            let open = Self.parseNumber(row[1])
            let high = Self.parseNumber(row[2])
            let low = Self.parseNumber(row[3])
            let close = Self.parseNumber(row[4])
            
            records.append(TaiexRecord(
                date: dateStr,
                open: round(open * 100) / 100,
                high: round(high * 100) / 100,
                low: round(low * 100) / 100,
                close: round(close * 100) / 100,
                volume: 0
            ))
        }
        
        return records
    }
    
    /// 更新 TAIEX 資料（從 lastDate 到今天）
    func updateTaiex(existingData: [TaiexRecord]) async throws -> [TaiexRecord] {
        guard let lastDate = existingData.last?.date else { return existingData }
        
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        df.locale = Locale(identifier: "en_US_POSIX")
        
        guard let lastDt = df.date(from: lastDate) else { return existingData }
        let today = Date()
        
        // 已是最新
        if lastDate >= df.string(from: today) { return existingData }
        
        // 需要查詢的月份
        var months: Set<String> = []
        var current = Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: lastDt))!
        while current <= today {
            let comps = Calendar.current.dateComponents([.year, .month], from: current)
            months.insert(String(format: "%d%02d01", comps.year!, comps.month!))
            current = Calendar.current.date(byAdding: .month, value: 1, to: current)!
        }
        
        var allData: [String: TaiexRecord] = [:]
        for record in existingData {
            allData[record.date] = record
        }
        
        var addedCount = 0
        var fixedCount = 0
        
        for month in months.sorted() {
            do {
                let records = try await fetchTaiexOHLC(yearMonth: month)
                for record in records {
                    if let old = allData[record.date] {
                        // 修正 OHLC 全相同的錯誤
                        if old.open == old.high && old.high == old.low && old.low == old.close
                            && record.open != record.high {
                            allData[record.date] = record
                            fixedCount += 1
                        }
                    } else if record.date > lastDate {
                        allData[record.date] = record
                        addedCount += 1
                    }
                }
                try await Task.sleep(nanoseconds: 500_000_000) // 0.5 秒延遲
            } catch {
                print("⚠️ 取得 \(month) 失敗: \(error)")
            }
        }
        
        print("✅ TAIEX 更新: 新增 \(addedCount) 筆, 修正 \(fixedCount) 筆")
        return allData.values.sorted { $0.date < $1.date }
    }
    
    // MARK: - All Stocks Daily (STOCK_DAY_ALL)
    
    /// 從 TWSE 取得今日所有上市股票收盤資料
    func fetchAllStocksToday() async throws -> [String: StockRecord] {
        let urlStr = "https://openapi.twse.com.tw/v1/exchangeReport/STOCK_DAY_ALL"
        guard let url = URL(string: urlStr) else {
            throw TWError.invalidURL
        }
        
        let (data, _) = try await session.data(from: url)
        
        guard let items = try JSONSerialization.jsonObject(with: data) as? [[String: String]] else {
            return [:]
        }
        
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let todayStr = df.string(from: Date())
        
        var result: [String: StockRecord] = [:]
        for item in items {
            guard let code = item["Code"]?.trimmingCharacters(in: .whitespaces),
                  !code.isEmpty,
                  let closeStr = item["ClosingPrice"],
                  let openStr = item["OpeningPrice"],
                  let highStr = item["HighestPrice"],
                  let lowStr = item["LowestPrice"],
                  let volStr = item["TradeVolume"] else { continue }
            
            let close = Self.parseNumber(closeStr)
            let open = Self.parseNumber(openStr)
            let high = Self.parseNumber(highStr)
            let low = Self.parseNumber(lowStr)
            let vol = Int(volStr.replacingOccurrences(of: ",", with: "")) ?? 0
            
            guard close > 0 else { continue }
            
            result[code] = StockRecord(
                date: todayStr,
                open: round(open * 100) / 100,
                high: round(high * 100) / 100,
                low: round(low * 100) / 100,
                close: round(close * 100) / 100,
                volume: vol
            )
        }
        
        return result
    }
    
    // MARK: - Helpers
    
    private static func parseNumber(_ s: String) -> Double {
        Double(s.replacingOccurrences(of: ",", with: "")) ?? 0
    }
    
    enum TWError: Error, LocalizedError {
        case invalidURL
        case noData
        
        var errorDescription: String? {
            switch self {
            case .invalidURL: return "無效的 URL"
            case .noData: return "無資料"
            }
        }
    }
}
