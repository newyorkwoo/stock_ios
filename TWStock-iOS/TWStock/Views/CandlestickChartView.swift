import SwiftUI

/// 自訂 K 線圖（蠟燭圖）— 使用 SwiftUI Canvas 繪製
struct CandlestickChartView: View {
    
    let data: [TaiexRecord]
    let ma20: [MAPoint]
    let ma60: [MAPoint]
    let blackPeriods: [BlackPeriod]
    var overlayData: [OverlayPoint]
    var overlayName: String?
    
    // MARK: - Layout Constants
    
    private let rightAxisWidth: CGFloat = 58
    private let leftAxisWidth: CGFloat = 58
    private let topPadding: CGFloat = 12
    private let bottomAxisHeight: CGFloat = 28
    private let minBarWidth: CGFloat = 2
    private let maxBarWidth: CGFloat = 20
    
    // MARK: - State
    
    @State private var barWidth: CGFloat = 6
    @State private var scrollOffset: CGFloat = 0
    @State private var lastDragOffset: CGFloat = 0
    @State private var lastScale: CGFloat = 1.0
    @State private var crosshairIndex: Int? = nil
    @State private var isCrosshairActive = false
    
    // MARK: - Body
    
    var body: some View {
        GeometryReader { geo in
            let chartArea = chartArea(in: geo.size)
            let visibleInfo = visibleRange(chartWidth: chartArea.width)
            
            ZStack(alignment: .topLeading) {
                // Canvas 繪圖區
                Canvas { context, size in
                    drawChart(
                        context: &context,
                        size: size,
                        chartArea: chartArea,
                        visible: visibleInfo
                    )
                }
                
                // 十字線 Tooltip
                if isCrosshairActive, let idx = crosshairIndex,
                   idx >= 0 && idx < data.count {
                    crosshairTooltip(for: idx, in: geo.size)
                }
            }
            .contentShape(Rectangle())
            .gesture(dragGesture(chartWidth: chartArea.width))
            .gesture(pinchGesture())
            .gesture(longPressAndDragGesture(chartArea: chartArea, visible: visibleInfo))
            .onTapGesture {
                isCrosshairActive = false
                crosshairIndex = nil
            }
        }
        .background(Color(white: 0.05))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
    
    // MARK: - Chart Area Calculation

    private func chartArea(in size: CGSize) -> CGRect {
        let hasOverlay = !overlayData.isEmpty
        let left: CGFloat = hasOverlay ? leftAxisWidth : 8
        let x = left
        let y = topPadding
        let w = size.width - left - rightAxisWidth
        let h = size.height - topPadding - bottomAxisHeight
        return CGRect(x: x, y: y, width: max(w, 0), height: max(h, 0))
    }
    
    private struct VisibleInfo {
        let startIndex: Int
        let endIndex: Int    // exclusive
        let count: Int
        let spacing: CGFloat // total bar slot width (bar + gap)
    }
    
    private func visibleRange(chartWidth: CGFloat) -> VisibleInfo {
        let spacing = barWidth * 1.5
        let count = max(1, Int(chartWidth / spacing))
        
        // 將 scrollOffset 轉成 index
        let offsetBars = Int(-scrollOffset / spacing)
        let maxStart = max(0, data.count - count)
        let startIndex = min(max(0, data.count - count + offsetBars), maxStart)
        let endIndex = min(startIndex + count, data.count)
        
        return VisibleInfo(
            startIndex: startIndex,
            endIndex: endIndex,
            count: endIndex - startIndex,
            spacing: spacing
        )
    }
    
    // MARK: - Drawing
    
    private func drawChart(
        context: inout GraphicsContext,
        size: CGSize,
        chartArea: CGRect,
        visible: VisibleInfo
    ) {
        guard visible.count > 0 else { return }
        
        let visibleSlice = Array(data[visible.startIndex..<visible.endIndex])
        
        // 計算價格範圍（含 MA 值）
        var priceLow = visibleSlice.map(\.low).min() ?? 0
        var priceHigh = visibleSlice.map(\.high).max() ?? 0
        
        // 包含 MA 的範圍
        for ma in ma20 where ma.index >= visible.startIndex && ma.index < visible.endIndex {
            priceLow = min(priceLow, ma.value)
            priceHigh = max(priceHigh, ma.value)
        }
        for ma in ma60 where ma.index >= visible.startIndex && ma.index < visible.endIndex {
            priceLow = min(priceLow, ma.value)
            priceHigh = max(priceHigh, ma.value)
        }
        
        let priceMargin = (priceHigh - priceLow) * 0.05
        priceLow -= priceMargin
        priceHigh += priceMargin
        let priceRange = priceHigh - priceLow
        guard priceRange > 0 else { return }
        
        // 繪製價格→Y 的轉換
        func priceToY(_ price: Double) -> CGFloat {
            let ratio = (price - priceLow) / priceRange
            return chartArea.maxY - CGFloat(ratio) * chartArea.height
        }
        
        func indexToX(_ i: Int) -> CGFloat {
            let localIndex = i - visible.startIndex
            return chartArea.minX + CGFloat(localIndex) * visible.spacing + visible.spacing / 2
        }
        
        // 建立黑色期間日期 map
        let blackDateMap = BlackPeriodDetector.buildBlackDateMap(data: data, periods: blackPeriods)
        
        // --- 繪製水平格線 ---
        drawGridLines(context: &context, chartArea: chartArea, priceLow: priceLow, priceHigh: priceHigh, priceToY: priceToY)
        
        // --- 繪製黑色期間背景 ---
        drawBlackPeriodBackground(context: &context, visible: visible, chartArea: chartArea, blackDateMap: blackDateMap, indexToX: indexToX)
        
        // --- 繪製 K 線 ---
        for i in visible.startIndex..<visible.endIndex {
            let record = data[i]
            let x = indexToX(i)
            let isUp = record.close >= record.open
            let isBlack = blackDateMap[record.date] != nil
            
            let color: Color
            if isBlack {
                color = .gray
            } else if isUp {
                color = Color(red: 0.9, green: 0.2, blue: 0.2) // 紅色（漲）
            } else {
                color = Color(red: 0.2, green: 0.8, blue: 0.2) // 綠色（跌）
            }
            
            // 上下影線
            let wickX = x
            let wickTop = priceToY(record.high)
            let wickBottom = priceToY(record.low)
            context.stroke(
                Path { p in
                    p.move(to: CGPoint(x: wickX, y: wickTop))
                    p.addLine(to: CGPoint(x: wickX, y: wickBottom))
                },
                with: .color(color),
                lineWidth: 1
            )
            
            // 實體
            let bodyTop = priceToY(max(record.open, record.close))
            let bodyBottom = priceToY(min(record.open, record.close))
            let bodyHeight = max(bodyBottom - bodyTop, 1)
            let bodyWidth = max(barWidth - 1, 1)
            let bodyRect = CGRect(
                x: x - bodyWidth / 2,
                y: bodyTop,
                width: bodyWidth,
                height: bodyHeight
            )
            
            if isUp {
                context.fill(Path(bodyRect), with: .color(color))
            } else {
                context.fill(Path(bodyRect), with: .color(color))
            }
        }
        
        // --- 繪製 MA 線 ---
        drawMALine(context: &context, maPoints: ma20, color: Color.orange, visible: visible, indexToX: indexToX, priceToY: priceToY)
        drawMALine(context: &context, maPoints: ma60, color: Color.purple, visible: visible, indexToX: indexToX, priceToY: priceToY)
        
        // --- 繪製覆疊股票線 ---
        if !overlayData.isEmpty {
            drawOverlayLine(context: &context, visible: visible, chartArea: chartArea, indexToX: indexToX)
        }
        
        // --- 繪製 Y 軸標籤 ---
        drawYAxis(context: &context, chartArea: chartArea, priceLow: priceLow, priceHigh: priceHigh, priceToY: priceToY)
        
        // --- 繪製 X 軸日期 ---
        drawXAxis(context: &context, visible: visible, chartArea: chartArea, indexToX: indexToX)
        
        // --- 繪製十字線 ---
        if isCrosshairActive, let idx = crosshairIndex,
           idx >= visible.startIndex && idx < visible.endIndex {
            drawCrosshair(context: &context, index: idx, chartArea: chartArea, indexToX: indexToX, priceToY: priceToY)
        }
    }
    
    // MARK: - Drawing Helpers
    
    private func drawGridLines(
        context: inout GraphicsContext,
        chartArea: CGRect,
        priceLow: Double,
        priceHigh: Double,
        priceToY: (Double) -> CGFloat
    ) {
        let gridColor = Color(white: 0.2)
        let range = priceHigh - priceLow
        let step = niceStep(range: range, targetSteps: 5)
        var price = (priceLow / step).rounded(.up) * step
        
        while price < priceHigh {
            let y = priceToY(price)
            context.stroke(
                Path { p in
                    p.move(to: CGPoint(x: chartArea.minX, y: y))
                    p.addLine(to: CGPoint(x: chartArea.maxX, y: y))
                },
                with: .color(gridColor),
                lineWidth: 0.5
            )
            price += step
        }
    }
    
    private func drawBlackPeriodBackground(
        context: inout GraphicsContext,
        visible: VisibleInfo,
        chartArea: CGRect,
        blackDateMap: [String: BlackPeriod],
        indexToX: (Int) -> CGFloat
    ) {
        for i in visible.startIndex..<visible.endIndex {
            if blackDateMap[data[i].date] != nil {
                let x = indexToX(i)
                let rect = CGRect(
                    x: x - visible.spacing / 2,
                    y: chartArea.minY,
                    width: visible.spacing,
                    height: chartArea.height
                )
                context.fill(Path(rect), with: .color(Color.black.opacity(0.3)))
            }
        }
    }
    
    private func drawMALine(
        context: inout GraphicsContext,
        maPoints: [MAPoint],
        color: Color,
        visible: VisibleInfo,
        indexToX: (Int) -> CGFloat,
        priceToY: (Double) -> CGFloat
    ) {
        let visibleMA = maPoints.filter { $0.index >= visible.startIndex && $0.index < visible.endIndex }
        guard visibleMA.count >= 2 else { return }
        
        var path = Path()
        for (i, ma) in visibleMA.enumerated() {
            let pt = CGPoint(x: indexToX(ma.index), y: priceToY(ma.value))
            if i == 0 {
                path.move(to: pt)
            } else {
                path.addLine(to: pt)
            }
        }
        
        context.stroke(path, with: .color(color), lineWidth: 1.5)
    }
    
    private func drawOverlayLine(
        context: inout GraphicsContext,
        visible: VisibleInfo,
        chartArea: CGRect,
        indexToX: (Int) -> CGFloat
    ) {
        // 建立 date → overlay close 的 map
        var overlayMap: [String: Double] = [:]
        for pt in overlayData {
            overlayMap[pt.date] = pt.close
        }
        
        // 找出可見範圍內與 overlay 匹配的點
        var points: [(x: CGFloat, value: Double)] = []
        for i in visible.startIndex..<visible.endIndex {
            if let val = overlayMap[data[i].date] {
                points.append((indexToX(i), val))
            }
        }
        
        guard points.count >= 2 else { return }
        
        // 計算 overlay 自己的 Y 軸範圍
        let oLow = points.map(\.value).min()!
        let oHigh = points.map(\.value).max()!
        let oRange = oHigh - oLow
        guard oRange > 0 else { return }
        
        let oMargin = oRange * 0.05
        let oMin = oLow - oMargin
        let oMax = oHigh + oMargin
        let oTotalRange = oMax - oMin
        
        func overlayToY(_ v: Double) -> CGFloat {
            let ratio = (v - oMin) / oTotalRange
            return chartArea.maxY - CGFloat(ratio) * chartArea.height
        }
        
        // 繪製覆疊線
        var path = Path()
        for (i, pt) in points.enumerated() {
            let y = overlayToY(pt.value)
            let point = CGPoint(x: pt.x, y: y)
            if i == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        context.stroke(path, with: .color(Color.cyan), lineWidth: 2)
        
        // 繪製左側 Y 軸標籤（覆疊股票的）
        let step = niceStep(range: oTotalRange, targetSteps: 4)
        var price = (oMin / step).rounded(.up) * step
        while price < oMax {
            let y = overlayToY(price)
            let text = Text(formatPrice(price))
                .font(.system(size: 9))
                .foregroundColor(.cyan)
            context.draw(context.resolve(text), at: CGPoint(x: 30, y: y), anchor: .trailing)
            price += step
        }
    }
    
    private func drawYAxis(
        context: inout GraphicsContext,
        chartArea: CGRect,
        priceLow: Double,
        priceHigh: Double,
        priceToY: (Double) -> CGFloat
    ) {
        let range = priceHigh - priceLow
        let step = niceStep(range: range, targetSteps: 5)
        var price = (priceLow / step).rounded(.up) * step
        
        while price < priceHigh {
            let y = priceToY(price)
            let text = Text(formatPrice(price))
                .font(.system(size: 9))
                .foregroundColor(Color(white: 0.6))
            context.draw(
                context.resolve(text),
                at: CGPoint(x: chartArea.maxX + 4, y: y),
                anchor: .leading
            )
            price += step
        }
    }
    
    private func drawXAxis(
        context: inout GraphicsContext,
        visible: VisibleInfo,
        chartArea: CGRect,
        indexToX: (Int) -> CGFloat
    ) {
        let labelInterval = max(1, visible.count / 6)
        
        for i in stride(from: visible.startIndex, to: visible.endIndex, by: labelInterval) {
            let record = data[i]
            let x = indexToX(i)
            let dateStr = String(record.date.suffix(5)) // "MM-DD"
            
            let text = Text(dateStr)
                .font(.system(size: 8))
                .foregroundColor(Color(white: 0.5))
            context.draw(
                context.resolve(text),
                at: CGPoint(x: x, y: chartArea.maxY + 4),
                anchor: .top
            )
        }
    }
    
    private func drawCrosshair(
        context: inout GraphicsContext,
        index: Int,
        chartArea: CGRect,
        indexToX: (Int) -> CGFloat,
        priceToY: (Double) -> CGFloat
    ) {
        let record = data[index]
        let x = indexToX(index)
        let y = priceToY(record.close)
        let dashStyle = StrokeStyle(lineWidth: 0.5, dash: [4, 4])
        let lineColor = Color(white: 0.6)
        
        // 垂直線
        context.stroke(
            Path { p in
                p.move(to: CGPoint(x: x, y: chartArea.minY))
                p.addLine(to: CGPoint(x: x, y: chartArea.maxY))
            },
            with: .color(lineColor),
            style: dashStyle
        )
        
        // 水平線
        context.stroke(
            Path { p in
                p.move(to: CGPoint(x: chartArea.minX, y: y))
                p.addLine(to: CGPoint(x: chartArea.maxX, y: y))
            },
            with: .color(lineColor),
            style: dashStyle
        )
    }
    
    // MARK: - Crosshair Tooltip
    
    @ViewBuilder
    private func crosshairTooltip(for index: Int, in size: CGSize) -> some View {
        let record = data[index]
        let isUp = record.close >= record.open
        
        VStack(alignment: .leading, spacing: 2) {
            Text(record.date)
                .foregroundColor(.white)
                .font(.caption2.bold())
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    tooltipRow("開", record.open, isUp)
                    tooltipRow("高", record.high, isUp)
                }
                VStack(alignment: .leading, spacing: 1) {
                    tooltipRow("低", record.low, isUp)
                    tooltipRow("收", record.close, isUp)
                }
            }
        }
        .padding(6)
        .background(Color.black.opacity(0.85))
        .cornerRadius(6)
        .offset(x: 12, y: 8)
    }
    
    private func tooltipRow(_ label: String, _ value: Double, _ isUp: Bool) -> some View {
        HStack(spacing: 2) {
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(Color(white: 0.6))
            Text(formatPrice(value))
                .font(.system(size: 10).monospacedDigit())
                .foregroundColor(isUp ? .red : .green)
        }
    }
    
    // MARK: - Gestures
    
    private func dragGesture(chartWidth: CGFloat) -> some Gesture {
        DragGesture()
            .onChanged { value in
                guard !isCrosshairActive else { return }
                let dx = value.translation.width - lastDragOffset
                scrollOffset += dx
                lastDragOffset = value.translation.width
                clampScroll(chartWidth: chartWidth)
            }
            .onEnded { _ in
                lastDragOffset = 0
            }
    }
    
    private func pinchGesture() -> some Gesture {
        MagnificationGesture()
            .onChanged { scale in
                let delta = scale / lastScale
                lastScale = scale
                barWidth = min(maxBarWidth, max(minBarWidth, barWidth * delta))
            }
            .onEnded { _ in
                lastScale = 1.0
            }
    }
    
    private func longPressAndDragGesture(chartArea: CGRect, visible: VisibleInfo) -> some Gesture {
        LongPressGesture(minimumDuration: 0.3)
            .sequenced(before: DragGesture(minimumDistance: 0))
            .onChanged { value in
                switch value {
                case .second(true, let drag):
                    guard let drag = drag else { return }
                    isCrosshairActive = true
                    let x = drag.location.x - chartArea.minX
                    let idx = visible.startIndex + Int(x / visible.spacing)
                    crosshairIndex = min(max(idx, 0), data.count - 1)
                default:
                    break
                }
            }
            .onEnded { _ in
                // 十字線保持直到下次 tap
            }
    }
    
    private func clampScroll(chartWidth: CGFloat) {
        let spacing = barWidth * 1.5
        let maxScroll = max(0, CGFloat(data.count) * spacing - chartWidth)
        scrollOffset = min(maxScroll, max(-maxScroll, scrollOffset))
    }
    
    // MARK: - Utility
    
    private func niceStep(range: Double, targetSteps: Int) -> Double {
        let rawStep = range / Double(targetSteps)
        let magnitude = pow(10, floor(log10(rawStep)))
        let residual = rawStep / magnitude
        
        if residual <= 1.5 { return magnitude }
        if residual <= 3 { return 2 * magnitude }
        if residual <= 7 { return 5 * magnitude }
        return 10 * magnitude
    }
    
    private func formatPrice(_ price: Double) -> String {
        if price >= 10000 {
            return String(format: "%.0f", price)
        } else if price >= 100 {
            return String(format: "%.1f", price)
        } else {
            return String(format: "%.2f", price)
        }
    }
}

// MARK: - Preview

#Preview {
    CandlestickChartView(
        data: [],
        ma20: [],
        ma60: [],
        blackPeriods: [],
        overlayData: [],
        overlayName: nil
    )
    .frame(height: 400)
}
