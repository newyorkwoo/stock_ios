import SwiftUI

/// 相關股票結果列表的單行元件
struct CorrelationResultRow: View {
    let result: CorrelationResult
    let isSelected: Bool
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                // 排名或選取狀態
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.cyan)
                        .font(.body)
                } else {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .foregroundColor(Color(white: 0.4))
                        .font(.body)
                }
                
                // 股票代號 & 名稱
                VStack(alignment: .leading, spacing: 2) {
                    Text(result.stockId)
                        .font(.subheadline.bold())
                        .foregroundColor(.white)
                    Text(result.stockName)
                        .font(.caption)
                        .foregroundColor(Color(white: 0.6))
                }
                
                Spacer()
                
                // 資料點數
                Text("\(result.dataPoints)日")
                    .font(.caption2)
                    .foregroundColor(Color(white: 0.5))
                
                // 相關度
                Text(String(format: "%.4f", result.correlation))
                    .font(.subheadline.monospacedDigit().bold())
                    .foregroundColor(correlationColor)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(isSelected ? Color.cyan.opacity(0.1) : Color.clear)
            .cornerRadius(6)
        }
        .buttonStyle(.plain)
    }
    
    private var correlationColor: Color {
        if result.correlation >= 0.98 {
            return Color(red: 0.0, green: 1.0, blue: 0.5)
        } else if result.correlation >= 0.95 {
            return Color(red: 0.5, green: 1.0, blue: 0.3)
        } else {
            return Color(red: 0.8, green: 0.8, blue: 0.2)
        }
    }
}
