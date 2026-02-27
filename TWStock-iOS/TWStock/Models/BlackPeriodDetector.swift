import Foundation

/// 偵測大跌波段（高低差超過 threshold% 的期間）
struct BlackPeriodDetector {
    
    /// 使用滑動窗口偵測大跌波段
    /// - Parameters:
    ///   - data: TAIEX 日K數據
    ///   - windowDays: 滑動窗口天數 (預設120)
    ///   - threshold: 跌幅門檻 (預設 -18%)
    /// - Returns: 合併後的黑色波段
    static func detect(
        data: [TaiexRecord],
        windowDays: Int = 120,
        threshold: Double = -18.0
    ) -> [BlackPeriod] {
        guard data.count > 1 else { return [] }
        
        let actualDays = min(windowDays, data.count)
        var rawPeriods: [BlackPeriod] = []
        
        // 掃描所有可能的窗口
        for startIdx in 0..<data.count {
            let endIdx = min(startIdx + actualDays - 1, data.count - 1)
            
            var highestPrice = -Double.infinity
            var lowestPrice = Double.infinity
            var highIndex = startIdx
            var lowIndex = startIdx
            
            for i in startIdx...endIdx {
                if data[i].high > highestPrice {
                    highestPrice = data[i].high
                    highIndex = i
                }
                if data[i].low < lowestPrice {
                    lowestPrice = data[i].low
                    lowIndex = i
                }
            }
            
            let changePercent = ((lowestPrice - highestPrice) / highestPrice) * 100
            
            // 跌幅超過門檻且高點在低點之前（下跌趨勢）
            if changePercent <= threshold && highIndex < lowIndex {
                rawPeriods.append(BlackPeriod(
                    startIndex: highIndex,
                    endIndex: lowIndex,
                    startDate: data[highIndex].date,
                    endDate: data[lowIndex].date,
                    highDate: data[highIndex].date,
                    lowDate: data[lowIndex].date,
                    change: changePercent
                ))
            }
        }
        
        guard !rawPeriods.isEmpty else { return [] }
        
        // 步驟1: 按起始時間排序
        let sorted = rawPeriods.sorted { $0.startIndex < $1.startIndex }
        
        // 步驟2: 合併重疊的波段
        var merged = [sorted[0]]
        for i in 1..<sorted.count {
            let current = sorted[i]
            let last = merged[merged.count - 1]
            
            if current.startIndex <= last.endIndex {
                // 有重疊，合併
                let newEnd = max(last.endIndex, current.endIndex)
                let (high, low, hi, li) = findExtremesInRange(data: data, start: last.startIndex, end: newEnd)
                
                merged[merged.count - 1] = BlackPeriod(
                    startIndex: last.startIndex,
                    endIndex: newEnd,
                    startDate: data[last.startIndex].date,
                    endDate: data[newEnd].date,
                    highDate: data[hi].date,
                    lowDate: data[li].date,
                    change: ((low - high) / high) * 100
                )
            } else {
                merged.append(current)
            }
        }
        
        // 步驟3: 合併間隔較短的波段（< 45天視為同一趨勢）
        let gapThreshold = 45
        var finalMerged = [merged[0]]
        
        for i in 1..<merged.count {
            let current = merged[i]
            let last = finalMerged[finalMerged.count - 1]
            
            let lastEndDate = dateFromString(data[last.endIndex].date)
            let currentStartDate = dateFromString(data[current.startIndex].date)
            let gapDays = Calendar.current.dateComponents([.day], from: lastEndDate, to: currentStartDate).day ?? Int.max
            
            if gapDays <= gapThreshold {
                let (high, low, hi, li) = findExtremesInRange(data: data, start: last.startIndex, end: current.endIndex)
                
                finalMerged[finalMerged.count - 1] = BlackPeriod(
                    startIndex: last.startIndex,
                    endIndex: current.endIndex,
                    startDate: data[last.startIndex].date,
                    endDate: data[current.endIndex].date,
                    highDate: data[hi].date,
                    lowDate: data[li].date,
                    change: ((low - high) / high) * 100
                )
            } else {
                finalMerged.append(current)
            }
        }
        
        return finalMerged
    }
    
    /// 建立日期 → 波段資訊的快速查找表
    static func buildBlackDateMap(
        data: [TaiexRecord],
        periods: [BlackPeriod]
    ) -> [String: BlackPeriod] {
        var map: [String: BlackPeriod] = [:]
        for period in periods {
            let safeEnd = min(period.endIndex, data.count - 1)
            for i in period.startIndex...safeEnd {
                map[data[i].date] = period
            }
        }
        return map
    }
    
    // MARK: - Private Helpers
    
    private static func findExtremesInRange(
        data: [TaiexRecord],
        start: Int,
        end: Int
    ) -> (highPrice: Double, lowPrice: Double, highIndex: Int, lowIndex: Int) {
        var highestPrice = -Double.infinity
        var lowestPrice = Double.infinity
        var highIndex = start
        var lowIndex = start
        
        for idx in start...end {
            if data[idx].high > highestPrice {
                highestPrice = data[idx].high
                highIndex = idx
            }
            if data[idx].low < lowestPrice {
                lowestPrice = data[idx].low
                lowIndex = idx
            }
        }
        
        return (highestPrice, lowestPrice, highIndex, lowIndex)
    }
    
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()
    
    private static func dateFromString(_ s: String) -> Date {
        formatter.date(from: s) ?? Date()
    }
}
