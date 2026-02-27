import Foundation

/// 主要 ViewModel — 管理所有資料載入、計算與 UI 狀態
@MainActor
class StockViewModel: ObservableObject {
    
    // MARK: - Published State
    
    @Published var taiexData: [TaiexRecord] = []
    @Published var filteredData: [TaiexRecord] = []
    @Published var stockNames: StockNameMap = [:]
    @Published var correlationResults: [CorrelationResult] = []
    @Published var blackPeriods: [BlackPeriod] = []
    @Published var ma20: [MAPoint] = []
    @Published var ma60: [MAPoint] = []
    
    @Published var startDate: Date
    @Published var endDate: Date
    
    @Published var overlayStockId: String? = nil
    @Published var overlayStockName: String? = nil
    @Published var overlayData: [OverlayPoint] = []
    
    @Published var isLoading = false
    @Published var isUpdating = false
    @Published var isCalculatingCorrelation = false
    @Published var hasStockData = false
    @Published var errorMessage: String? = nil
    @Published var statusMessage: String? = nil
    
    @Published var serverURL: String {
        didSet { DataStore.shared.serverURL = serverURL }
    }
    
    // MARK: - Private
    
    private var allStocksData: AllStocksData? = nil
    private let store = DataStore.shared
    
    // MARK: - Init
    
    init() {
        let calendar = Calendar.current
        let now = Date()
        self.endDate = now
        self.startDate = calendar.date(byAdding: .year, value: -1, to: now)!
        self.serverURL = DataStore.shared.serverURL
    }
    
    // MARK: - Data Loading
    
    /// 初始載入（App啟動時呼叫）
    func loadInitialData() async {
        isLoading = true
        defer { isLoading = false }
        
        // 載入 TAIEX
        let records = store.loadTaiexData()
        taiexData = records
        
        // 載入股票名稱
        stockNames = store.loadStockNames()
        
        // 檢查是否有股票歷史資料
        hasStockData = store.hasStockData
        
        // 篩選 & 計算
        filterAndCompute()
        
        statusMessage = "已載入 \(records.count) 筆 TAIEX 資料"
    }
    
    /// 從 TWSE 更新最新 TAIEX 資料
    func updateTaiexData() async {
        guard !isUpdating else { return }
        isUpdating = true
        defer { isUpdating = false }
        
        statusMessage = "正在更新加權指數..."
        
        do {
            let updated = try await TWSEService.shared.updateTaiex(existingData: taiexData)
            let newCount = updated.count - taiexData.count
            taiexData = updated
            store.saveTaiexData(updated)
            filterAndCompute()
            
            if newCount > 0 {
                statusMessage = "✅ 已更新 \(newCount) 筆新資料"
            } else {
                statusMessage = "✅ 資料已是最新"
            }
        } catch {
            errorMessage = "更新失敗: \(error.localizedDescription)"
        }
    }
    
    /// 下載股票歷史資料（用於相關度計算）
    func downloadStockData() async {
        isLoading = true
        statusMessage = "正在下載股票歷史資料..."
        
        do {
            let data = try await store.downloadStockData(from: serverURL)
            allStocksData = data
            hasStockData = true
            statusMessage = "✅ 已下載 \(data.count) 支股票資料"
        } catch {
            errorMessage = "下載失敗: \(error.localizedDescription)"
        }
        
        isLoading = false
    }
    
    // MARK: - Filtering & Computation
    
    /// 篩選日期範圍 & 計算 MA、黑色期間
    func filterAndCompute() {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        df.locale = Locale(identifier: "en_US_POSIX")
        
        let startStr = df.string(from: startDate)
        let endStr = df.string(from: endDate)
        
        filteredData = taiexData.filter { $0.date >= startStr && $0.date <= endStr }
        
        // 計算 MA
        ma20 = calculateMA(data: filteredData, period: 20)
        ma60 = calculateMA(data: filteredData, period: 60)
        
        // 偵測黑色期間
        blackPeriods = BlackPeriodDetector.detect(data: filteredData)
        
        // 如果有覆疊股票，重新載入
        if let stockId = overlayStockId {
            loadOverlayFromCache(stockId: stockId)
        }
    }
    
    /// 日期範圍變更
    func dateRangeChanged() {
        filterAndCompute()
        clearCorrelation()
    }
    
    // MARK: - Correlation
    
    /// 計算所有股票的相關度
    func calculateCorrelation() async {
        guard !isCalculatingCorrelation else { return }
        
        // 確保有股票資料
        if allStocksData == nil {
            allStocksData = store.loadAllStocksData()
        }
        
        guard let stocks = allStocksData else {
            errorMessage = "請先下載股票歷史資料"
            return
        }
        
        isCalculatingCorrelation = true
        statusMessage = "正在計算相關度..."
        
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        df.locale = Locale(identifier: "en_US_POSIX")
        let startStr = df.string(from: startDate)
        let endStr = df.string(from: endDate)
        
        // 在背景執行緒計算
        let taiex = taiexData
        let names = stockNames
        
        let results = await Task.detached(priority: .userInitiated) {
            CorrelationCalculator.calculate(
                taiexData: taiex,
                stocksData: stocks,
                stockNames: names,
                startDate: startStr,
                endDate: endStr,
                threshold: 0.9
            )
        }.value
        
        correlationResults = results
        isCalculatingCorrelation = false
        statusMessage = "找到 \(results.count) 支高相關度股票"
    }
    
    func clearCorrelation() {
        correlationResults = []
    }
    
    // MARK: - Overlay Stock
    
    /// 選擇覆疊股票
    func selectOverlayStock(_ stockId: String, name: String) {
        if overlayStockId == stockId {
            // 取消選取
            clearOverlay()
            return
        }
        
        overlayStockId = stockId
        overlayStockName = name
        loadOverlayFromCache(stockId: stockId)
    }
    
    func clearOverlay() {
        overlayStockId = nil
        overlayStockName = nil
        overlayData = []
    }
    
    private func loadOverlayFromCache(stockId: String) {
        guard let stocks = allStocksData ?? store.loadAllStocksData(),
              let records = stocks[stockId] else {
            overlayData = []
            return
        }
        
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        df.locale = Locale(identifier: "en_US_POSIX")
        let startStr = df.string(from: startDate)
        let endStr = df.string(from: endDate)
        
        overlayData = records
            .filter { $0.date >= startStr && $0.date <= endStr }
            .map { OverlayPoint(date: $0.date, close: $0.close) }
    }
    
    // MARK: - Moving Average
    
    private func calculateMA(data: [TaiexRecord], period: Int) -> [MAPoint] {
        guard data.count >= period else { return [] }
        
        var result: [MAPoint] = []
        
        for i in (period - 1)..<data.count {
            var sum = 0.0
            for j in (i - period + 1)...i {
                sum += data[j].close
            }
            result.append(MAPoint(
                index: i,
                date: data[i].date,
                value: round(sum / Double(period) * 100) / 100
            ))
        }
        
        return result
    }
}
