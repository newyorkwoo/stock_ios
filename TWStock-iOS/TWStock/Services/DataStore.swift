import Foundation

/// 本地資料儲存 — 管理 JSON 資料的讀寫與快取
class DataStore {
    
    static let shared = DataStore()
    
    private let fileManager = FileManager.default
    
    private var documentsDir: URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
    
    private init() {}
    
    // MARK: - TAIEX Data
    
    /// 載入 TAIEX 數據（優先 Documents，否則 Bundle）
    func loadTaiexData() -> [TaiexRecord] {
        let docFile = documentsDir.appendingPathComponent("taiex_data.json")
        
        // 優先從 Documents 讀取（已更新的版本）
        if fileManager.fileExists(atPath: docFile.path) {
            if let data = try? Data(contentsOf: docFile),
               let records = try? JSONDecoder().decode([TaiexRecord].self, from: data) {
                print("📂 從 Documents 載入 TAIEX: \(records.count) 筆")
                return records
            }
        }
        
        // 回退到 Bundle（初始安裝的資料）
        if let bundleURL = Bundle.main.url(forResource: "taiex_data", withExtension: "json"),
           let data = try? Data(contentsOf: bundleURL),
           let records = try? JSONDecoder().decode([TaiexRecord].self, from: data) {
            print("📦 從 Bundle 載入 TAIEX: \(records.count) 筆")
            // 複製到 Documents 以便後續更新
            saveTaiexData(records)
            return records
        }
        
        print("❌ 無法載入 TAIEX 資料")
        return []
    }
    
    /// 儲存 TAIEX 數據到 Documents
    func saveTaiexData(_ records: [TaiexRecord]) {
        let docFile = documentsDir.appendingPathComponent("taiex_data.json")
        if let data = try? JSONEncoder().encode(records) {
            try? data.write(to: docFile)
            print("💾 已儲存 TAIEX: \(records.count) 筆")
        }
    }
    
    // MARK: - Stock Names
    
    /// 載入股票名稱對照表
    func loadStockNames() -> StockNameMap {
        let docFile = documentsDir.appendingPathComponent("stock_names.json")
        
        if fileManager.fileExists(atPath: docFile.path),
           let data = try? Data(contentsOf: docFile),
           let names = try? JSONDecoder().decode(StockNameMap.self, from: data) {
            return names
        }
        
        if let bundleURL = Bundle.main.url(forResource: "stock_names", withExtension: "json"),
           let data = try? Data(contentsOf: bundleURL),
           let names = try? JSONDecoder().decode(StockNameMap.self, from: data) {
            // 複製到 Documents
            try? data.write(to: docFile)
            return names
        }
        
        return [:]
    }
    
    // MARK: - Stock Data (all stocks history for correlation)
    
    /// 載入所有股票歷史資料
    func loadAllStocksData() -> AllStocksData? {
        let docFile = documentsDir.appendingPathComponent("stocks_recent_5y.json")
        guard fileManager.fileExists(atPath: docFile.path) else { return nil }
        
        guard let data = try? Data(contentsOf: docFile),
              let stocks = try? JSONDecoder().decode(AllStocksData.self, from: data) else {
            return nil
        }
        
        print("📂 載入股票資料: \(stocks.count) 支")
        return stocks
    }
    
    /// 儲存所有股票歷史資料
    func saveAllStocksData(_ stocks: AllStocksData) {
        let docFile = documentsDir.appendingPathComponent("stocks_recent_5y.json")
        if let data = try? JSONEncoder().encode(stocks) {
            try? data.write(to: docFile)
            print("💾 已儲存股票資料: \(stocks.count) 支")
        }
    }
    
    // MARK: - Download Stock Data from Server
    
    /// 從伺服器下載股票歷史資料
    func downloadStockData(from serverURL: String) async throws -> AllStocksData {
        // 嘗試從伺服器下載 stocks_recent_5y.json
        let urlStr = serverURL.hasSuffix("/")
            ? "\(serverURL)stock_data/stocks_recent_5y.json"
            : "\(serverURL)/stock_data/stocks_recent_5y.json"
        
        guard let url = URL(string: urlStr) else {
            throw DataError.invalidURL
        }
        
        print("📡 下載股票資料: \(urlStr)")
        let (data, response) = try await URLSession.shared.data(from: url)
        
        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw DataError.downloadFailed
        }
        
        let stocks = try JSONDecoder().decode(AllStocksData.self, from: data)
        
        // 儲存到本地
        saveAllStocksData(stocks)
        
        print("✅ 下載完成: \(stocks.count) 支股票")
        return stocks
    }
    
    /// 用今日 TWSE 資料更新本地股票資料
    func appendTodayData(
        to existing: AllStocksData,
        todayData: [String: StockRecord]
    ) -> AllStocksData {
        var updated = existing
        let today = todayData.values.first?.date ?? ""
        
        for (code, record) in todayData {
            if var history = updated[code] {
                if let lastDate = history.last?.date, lastDate < today {
                    history.append(record)
                    updated[code] = history
                }
            }
        }
        
        return updated
    }
    
    // MARK: - Settings
    
    var serverURL: String {
        get {
            UserDefaults.standard.string(forKey: "serverURL") ?? "http://localhost:5173"
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "serverURL")
        }
    }
    
    var hasStockData: Bool {
        fileManager.fileExists(atPath: documentsDir.appendingPathComponent("stocks_recent_5y.json").path)
    }
    
    enum DataError: Error, LocalizedError {
        case invalidURL
        case downloadFailed
        
        var errorDescription: String? {
            switch self {
            case .invalidURL: return "無效的伺服器位址"
            case .downloadFailed: return "下載失敗"
            }
        }
    }
}
