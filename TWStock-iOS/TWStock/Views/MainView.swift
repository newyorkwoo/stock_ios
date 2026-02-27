import SwiftUI

/// 主畫面 — 包含圖表、日期選擇和相關股票列表
struct MainView: View {
    
    @StateObject private var viewModel = StockViewModel()
    @State private var showSettings = false
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // 圖表區域
                    chartSection
                    
                    Divider().background(Color(white: 0.2))
                    
                    // 控制區域 & 列表
                    controlAndListSection
                }
            }
            .navigationTitle("台股 K 線")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(Color(white: 0.08), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        Task { await viewModel.updateTaiexData() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(viewModel.isUpdating)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
            .sheet(isPresented: $showSettings) {
                settingsView
            }
        }
        .preferredColorScheme(.dark)
        .task {
            await viewModel.loadInitialData()
        }
    }
    
    // MARK: - Chart Section
    
    private var chartSection: some View {
        VStack(spacing: 4) {
            // 圖表標題列
            HStack {
                Text("加權指數")
                    .font(.caption.bold())
                    .foregroundColor(.white)
                
                if let name = viewModel.overlayStockName,
                   let id = viewModel.overlayStockId {
                    Text("vs \(id) \(name)")
                        .font(.caption)
                        .foregroundColor(.cyan)
                    
                    Button {
                        viewModel.clearOverlay()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.gray)
                            .font(.caption)
                    }
                }
                
                Spacer()
                
                // MA 圖例
                HStack(spacing: 8) {
                    legendDot(color: .orange, label: "MA20")
                    legendDot(color: .purple, label: "MA60")
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 6)
            
            // K 線圖
            CandlestickChartView(
                data: viewModel.filteredData,
                ma20: viewModel.ma20,
                ma60: viewModel.ma60,
                blackPeriods: viewModel.blackPeriods,
                overlayData: viewModel.overlayData,
                overlayName: viewModel.overlayStockName
            )
            .frame(height: UIScreen.main.bounds.height * 0.4)
            .padding(.horizontal, 4)
            
            // 狀態訊息
            if let msg = viewModel.statusMessage {
                Text(msg)
                    .font(.caption2)
                    .foregroundColor(Color(white: 0.5))
                    .padding(.horizontal, 12)
            }
        }
    }
    
    // MARK: - Control & List Section
    
    private var controlAndListSection: some View {
        ScrollView {
            VStack(spacing: 12) {
                // 日期選擇器
                datePickerSection
                
                // 相關度計算按鈕
                correlationSection
                
                // 相關股票列表
                if !viewModel.correlationResults.isEmpty {
                    correlationList
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
    }
    
    // MARK: - Date Pickers
    
    private var datePickerSection: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                // 快捷日期按鈕
                ForEach(quickDateOptions, id: \.label) { option in
                    Button(option.label) {
                        viewModel.startDate = option.getStartDate()
                        viewModel.endDate = Date()
                        viewModel.dateRangeChanged()
                    }
                    .font(.caption)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color(white: 0.15))
                    .foregroundColor(.white)
                    .cornerRadius(6)
                }
            }
            
            HStack(spacing: 12) {
                DatePicker("", selection: $viewModel.startDate, displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .scaleEffect(0.85)
                    .colorScheme(.dark)
                    .onChange(of: viewModel.startDate) { _ in
                        viewModel.dateRangeChanged()
                    }
                
                Text("—")
                    .foregroundColor(Color(white: 0.5))
                
                DatePicker("", selection: $viewModel.endDate, displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .scaleEffect(0.85)
                    .colorScheme(.dark)
                    .onChange(of: viewModel.endDate) { _ in
                        viewModel.dateRangeChanged()
                    }
            }
        }
    }
    
    // MARK: - Correlation Section
    
    private var correlationSection: some View {
        VStack(spacing: 8) {
            HStack {
                Button {
                    Task { await viewModel.calculateCorrelation() }
                } label: {
                    HStack {
                        if viewModel.isCalculatingCorrelation {
                            ProgressView()
                                .tint(.white)
                                .scaleEffect(0.8)
                        }
                        Text(viewModel.isCalculatingCorrelation ? "計算中..." : "計算相關度 ≥ 0.9")
                            .font(.subheadline.bold())
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(viewModel.hasStockData ? Color.blue : Color.gray)
                    .foregroundColor(.white)
                    .cornerRadius(8)
                }
                .disabled(viewModel.isCalculatingCorrelation || !viewModel.hasStockData)
            }
            
            if !viewModel.hasStockData {
                Button {
                    Task { await viewModel.downloadStockData() }
                } label: {
                    HStack {
                        if viewModel.isLoading {
                            ProgressView()
                                .tint(.white)
                                .scaleEffect(0.8)
                        }
                        Text(viewModel.isLoading ? "下載中..." : "📥 下載股票歷史資料")
                            .font(.caption)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(Color(white: 0.15))
                    .foregroundColor(.orange)
                    .cornerRadius(8)
                }
                .disabled(viewModel.isLoading)
            }
        }
    }
    
    // MARK: - Correlation List
    
    private var correlationList: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("高相關度股票")
                    .font(.caption.bold())
                    .foregroundColor(Color(white: 0.6))
                
                Spacer()
                
                Text("共 \(viewModel.correlationResults.count) 支")
                    .font(.caption2)
                    .foregroundColor(Color(white: 0.4))
            }
            .padding(.horizontal, 4)
            
            LazyVStack(spacing: 2) {
                ForEach(viewModel.correlationResults) { result in
                    CorrelationResultRow(
                        result: result,
                        isSelected: viewModel.overlayStockId == result.stockId,
                        onTap: {
                            viewModel.selectOverlayStock(
                                result.stockId,
                                name: result.stockName
                            )
                        }
                    )
                }
            }
        }
    }
    
    // MARK: - Settings
    
    private var settingsView: some View {
        NavigationStack {
            Form {
                Section("伺服器設定") {
                    TextField("伺服器 URL", text: $viewModel.serverURL)
                        .textContentType(.URL)
                        .autocapitalization(.none)
                        .keyboardType(.URL)
                    
                    Text("用於下載股票歷史資料")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Section("資料狀態") {
                    HStack {
                        Text("TAIEX 資料")
                        Spacer()
                        Text("\(viewModel.taiexData.count) 筆")
                            .foregroundColor(.secondary)
                    }
                    
                    HStack {
                        Text("股票歷史資料")
                        Spacer()
                        Text(viewModel.hasStockData ? "已下載" : "未下載")
                            .foregroundColor(viewModel.hasStockData ? .green : .orange)
                    }
                    
                    if let last = viewModel.taiexData.last {
                        HStack {
                            Text("最新日期")
                            Spacer()
                            Text(last.date)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                Section {
                    Button("強制更新 TAIEX") {
                        Task {
                            showSettings = false
                            await viewModel.updateTaiexData()
                        }
                    }
                    
                    Button("重新下載股票資料") {
                        Task {
                            showSettings = false
                            await viewModel.downloadStockData()
                        }
                    }
                }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") {
                        showSettings = false
                    }
                }
            }
        }
    }
    
    // MARK: - Helpers
    
    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 9))
                .foregroundColor(Color(white: 0.5))
        }
    }
    
    private struct QuickDateOption {
        let label: String
        let getStartDate: () -> Date
    }
    
    private var quickDateOptions: [QuickDateOption] {
        let cal = Calendar.current
        let now = Date()
        return [
            QuickDateOption(label: "3M") { cal.date(byAdding: .month, value: -3, to: now)! },
            QuickDateOption(label: "6M") { cal.date(byAdding: .month, value: -6, to: now)! },
            QuickDateOption(label: "1Y") { cal.date(byAdding: .year, value: -1, to: now)! },
            QuickDateOption(label: "3Y") { cal.date(byAdding: .year, value: -3, to: now)! },
            QuickDateOption(label: "5Y") { cal.date(byAdding: .year, value: -5, to: now)! },
            QuickDateOption(label: "全部") { cal.date(from: DateComponents(year: 2000))! },
        ]
    }
}

#Preview {
    MainView()
}
