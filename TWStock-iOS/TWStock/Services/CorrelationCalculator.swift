import Foundation

/// 皮爾森相關係數計算器
struct CorrelationCalculator {
    
    /// 計算 TAIEX 與所有股票的相關度
    /// - Parameters:
    ///   - taiexData: TAIEX K 線資料（已按日期排序）
    ///   - stocksData: 所有股票歷史資料
    ///   - stockNames: 股票名稱對照表
    ///   - startDate: 起始日期
    ///   - endDate: 結束日期
    ///   - threshold: 最低相關度門檻 (預設 0.9)
    /// - Returns: 排序後的相關度結果
    static func calculate(
        taiexData: [TaiexRecord],
        stocksData: AllStocksData,
        stockNames: StockNameMap,
        startDate: String,
        endDate: String,
        threshold: Double = 0.9
    ) -> [CorrelationResult] {
        
        // 建立 TAIEX 日期→收盤價 lookup
        var taiexMap: [String: Double] = [:]
        for record in taiexData {
            if record.date >= startDate && record.date <= endDate {
                taiexMap[record.date] = record.close
            }
        }
        
        let taiexDates = taiexMap.keys.sorted()
        guard taiexDates.count >= 30 else { return [] }  // 至少30個交易日
        
        var results: [CorrelationResult] = []
        
        for (stockCode, stockHistory) in stocksData {
            // 建立股票日期→收盤價 lookup
            var stockMap: [String: Double] = [:]
            for record in stockHistory {
                if record.date >= startDate && record.date <= endDate {
                    stockMap[record.date] = record.close
                }
            }
            
            // 找出共同日期
            var commonTaiex: [Double] = []
            var commonStock: [Double] = []
            
            for date in taiexDates {
                if let taiexVal = taiexMap[date],
                   let stockVal = stockMap[date],
                   stockVal > 0 {
                    commonTaiex.append(taiexVal)
                    commonStock.append(stockVal)
                }
            }
            
            guard commonTaiex.count >= 30 else { continue }
            
            // 計算皮爾森相關係數
            let corr = pearsonCorrelation(x: commonTaiex, y: commonStock)
            
            if corr >= threshold {
                let name = stockNames[stockCode] ?? stockCode
                results.append(CorrelationResult(
                    stockId: stockCode,
                    stockName: name,
                    correlation: corr,
                    dataPoints: commonTaiex.count
                ))
            }
        }
        
        // 按相關度降序排列
        return results.sorted { $0.correlation > $1.correlation }
    }
    
    /// 皮爾森相關係數
    private static func pearsonCorrelation(x: [Double], y: [Double]) -> Double {
        let n = Double(x.count)
        guard n > 1 else { return 0 }
        
        let sumX = x.reduce(0, +)
        let sumY = y.reduce(0, +)
        let sumXY = zip(x, y).reduce(0) { $0 + $1.0 * $1.1 }
        let sumX2 = x.reduce(0) { $0 + $1 * $1 }
        let sumY2 = y.reduce(0) { $0 + $1 * $1 }
        
        let numerator = n * sumXY - sumX * sumY
        let denominator = sqrt((n * sumX2 - sumX * sumX) * (n * sumY2 - sumY * sumY))
        
        guard denominator > 0 else { return 0 }
        
        return numerator / denominator
    }
}
