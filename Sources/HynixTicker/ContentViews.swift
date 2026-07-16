import AppKit
import Charts
import SwiftUI

private enum TickerSection: String, CaseIterable, Identifiable {
    case quote = "시세"
    case watchlist = "종목"
    case settings = "설정"

    var id: String { rawValue }
}

struct StatusBarLabel: View {
    @ObservedObject var viewModel: StockTickerViewModel

    private var trendColor: Color {
        guard let quote = viewModel.activeQuote else { return .primary }
        if quote.change > 0 { return .red }
        if quote.change < 0 { return .blue }
        return .primary
    }

    var body: some View {
        HStack(spacing: 4) {
            Image(
                systemName: viewModel.isStale
                    ? "chart.line.downtrend.xyaxis"
                    : "chart.line.uptrend.xyaxis"
            )
            .foregroundStyle(.primary)

            if !viewModel.privacyModeEnabled {
                HStack(spacing: 4) {
                    Text(viewModel.activeItem.name)
                        .foregroundStyle(.primary)

                    if let quote = viewModel.activeQuote {
                        Text(quote.source.displayName)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(quote.formattedPrice)
                            .foregroundStyle(.primary)
                            .contentTransition(.numericText())
                        Text(quote.formattedChangeRate)
                            .foregroundStyle(trendColor)
                            .contentTransition(.numericText())
                    } else {
                        Text(viewModel.isLoading ? "조회 중" : "--")
                            .foregroundStyle(.primary)
                    }
                }
                    .id(viewModel.activeItemID)
                    .lineLimit(1)
                    .monospacedDigit()
                    .transition(
                        .asymmetric(
                            insertion: .move(edge: .bottom).combined(with: .opacity),
                            removal: .move(edge: .top).combined(with: .opacity)
                        )
                    )
            }
        }
        .padding(.horizontal, 4)
        .animation(.easeInOut(duration: 0.28), value: viewModel.activeItemID)
        .animation(.easeInOut(duration: 0.22), value: viewModel.privacyModeEnabled)
    }
}

struct TickerPopoverView: View {
    @ObservedObject var viewModel: StockTickerViewModel
    @State private var selectedSection: TickerSection = .quote

    var body: some View {
        VStack(spacing: 14) {
            Picker("화면", selection: $selectedSection) {
                ForEach(TickerSection.allCases) { section in
                    Text(section.rawValue).tag(section)
                }
            }
            .pickerStyle(.segmented)

            Group {
                switch selectedSection {
                case .quote:
                    QuoteDetailView(viewModel: viewModel)
                case .watchlist:
                    WatchlistManagementView(viewModel: viewModel)
                case .settings:
                    TickerSettingsView(viewModel: viewModel)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()

            HStack(spacing: 10) {
                if let errorMessage = viewModel.errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .lineLimit(2)
                } else if let refreshedAt = viewModel.lastSuccessfulRefresh {
                    Text("마지막 갱신 \(refreshedAt.formatted(date: .omitted, time: .standard))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else {
                    Text("네이버 증권")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("종료") {
                    NSApplication.shared.terminate(nil)
                }
            }
        }
        .padding(16)
        .frame(width: 440, height: 600)
        .onAppear {
            viewModel.start()
        }
    }
}

private struct QuoteDetailView: View {
    @ObservedObject var viewModel: StockTickerViewModel

    private var quote: StockQuote? { viewModel.activeQuote }

    private var trendColor: Color {
        guard let quote else { return .secondary }
        if quote.change > 0 { return .red }
        if quote.change < 0 { return .blue }
        return .secondary
    }

    private var chartDomain: ClosedRange<Double> {
        let prices = viewModel.intradayPoints.map(\.price)
        guard let minimum = prices.min(), let maximum = prices.max() else {
            return 0...1
        }
        let padding = max((maximum - minimum) * 0.08, maximum * 0.002)
        return (minimum - padding)...(maximum + padding)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                Button {
                    viewModel.selectAdjacentItem(offset: -1)
                } label: {
                    Image(systemName: "chevron.left")
                }
                .buttonStyle(.borderless)
                .disabled(viewModel.watchlist.count < 2)

                VStack(alignment: .leading, spacing: 3) {
                    Text(viewModel.activeItem.name)
                        .font(.headline)
                        .lineLimit(1)
                    Text(
                        "\(viewModel.activeItem.code) · \(viewModel.activeItem.exchange) · \(viewModel.activeItem.market.displayName)"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }

                Spacer()

                if let quote {
                    Text(quote.marketStatusText)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.quaternary, in: Capsule())
                }

                Button {
                    viewModel.selectAdjacentItem(offset: 1)
                } label: {
                    Image(systemName: "chevron.right")
                }
                .buttonStyle(.borderless)
                .disabled(viewModel.watchlist.count < 2)
            }

            if let quote {
                VStack(alignment: .leading, spacing: 5) {
                    Text(quote.formattedPrice)
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .monospacedDigit()

                    Text("\(quote.formattedChange)  \(quote.formattedChangeRate)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(trendColor)
                        .monospacedDigit()
                }
            } else if viewModel.isLoading {
                ProgressView("시세를 불러오는 중…")
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ContentUnavailableView("시세 없음", systemImage: "chart.xyaxis.line")
            }

            GroupBox(quote?.market == .domestic ? "오늘 · KRX 차트" : "오늘") {
                if viewModel.intradayPoints.isEmpty {
                    ContentUnavailableView(
                        "차트 준비 중",
                        systemImage: "chart.xyaxis.line"
                    )
                    .frame(height: 190)
                } else {
                    Chart(viewModel.intradayPoints) { point in
                        AreaMark(
                            x: .value("순서", point.sequence),
                            yStart: .value("하단", chartDomain.lowerBound),
                            yEnd: .value("가격", point.price)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [trendColor.opacity(0.28), trendColor.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                        LineMark(
                            x: .value("순서", point.sequence),
                            y: .value("가격", point.price)
                        )
                        .foregroundStyle(trendColor)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                    }
                    .chartXAxis(.hidden)
                    .chartYAxis(.hidden)
                    .chartYScale(domain: chartDomain)
                    .frame(height: 190)
                    .padding(.top, 4)
                }
            }

            if let quote {
                HStack {
                    PriceMetric(title: "시가", value: quote.open, market: quote.market)
                    Spacer()
                    PriceMetric(title: "고가", value: quote.high, market: quote.market)
                    Spacer()
                    PriceMetric(title: "저가", value: quote.low, market: quote.market)
                }
            }

            Spacer()

            HStack {
                Button("지금 새로고침") {
                    viewModel.refreshNow()
                }

                Spacer()

                if let url = quote?.naverURL {
                    Link("네이버 증권에서 보기", destination: url)
                }
            }
        }
    }
}

private struct WatchlistManagementView: View {
    @ObservedObject var viewModel: StockTickerViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("종목 검색")
                    .font(.headline)

                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField(
                        "종목명·한글·영문·종목코드",
                        text: Binding(
                            get: { viewModel.searchQuery },
                            set: { viewModel.updateSearchQuery($0) }
                        )
                    )
                    .textFieldStyle(.plain)

                    if viewModel.isSearching {
                        ProgressView()
                            .controlSize(.small)
                    } else if !viewModel.searchQuery.isEmpty {
                        Button {
                            viewModel.updateSearchQuery("")
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                        }
                        .buttonStyle(.borderless)
                    }
                }
                .padding(8)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            }

            if !viewModel.searchQuery.isEmpty {
                GroupBox("검색 결과") {
                    if let searchErrorMessage = viewModel.searchErrorMessage {
                        Label(searchErrorMessage, systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .frame(maxWidth: .infinity, minHeight: 70)
                    } else if viewModel.searchResults.isEmpty, !viewModel.isSearching {
                        ContentUnavailableView(
                            "검색 결과 없음",
                            systemImage: "magnifyingglass"
                        )
                        .frame(height: 70)
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 2) {
                                ForEach(viewModel.searchResults) { result in
                                    SearchResultRow(
                                        result: result,
                                        isAdded: viewModel.isAdded(result),
                                        onAdd: { viewModel.addSearchResult(result) }
                                    )
                                }
                            }
                        }
                        .frame(maxHeight: 150)
                    }
                }
            }

            HStack {
                Text("관심 종목")
                    .font(.headline)
                Text("\(viewModel.watchlist.count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("순환 \(viewModel.rotationItemCount)개")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ScrollView {
                LazyVStack(spacing: 5) {
                    ForEach(Array(viewModel.watchlist.enumerated()), id: \.element.id) { index, item in
                        WatchlistRow(
                            item: item,
                            quote: viewModel.quotes[item.id],
                            isActive: item.id == viewModel.activeItemID,
                            canMoveUp: index > 0,
                            canMoveDown: index < viewModel.watchlist.count - 1,
                            onSelect: { viewModel.selectItem(id: item.id) },
                            onToggleRotation: { viewModel.toggleRotation(id: item.id) },
                            onMoveUp: { viewModel.moveItem(id: item.id, offset: -1) },
                            onMoveDown: { viewModel.moveItem(id: item.id, offset: 1) },
                            onDelete: { viewModel.removeItem(id: item.id) }
                        )
                    }
                }
            }
        }
    }
}

private struct SearchResultRow: View {
    let result: StockSearchResult
    let isAdded: Bool
    let onAdd: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: result.market == .domestic ? "building.columns" : "globe.americas")
                .foregroundStyle(.secondary)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 2) {
                Text(result.name)
                    .font(.subheadline.weight(.medium))
                Text("\(result.code) · \(result.exchange)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Button(isAdded ? "추가됨" : "추가", action: onAdd)
                .controlSize(.small)
                .disabled(isAdded)
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 4)
    }
}

private struct WatchlistRow: View {
    let item: WatchlistItem
    let quote: StockQuote?
    let isActive: Bool
    let canMoveUp: Bool
    let canMoveDown: Bool
    let onSelect: () -> Void
    let onToggleRotation: () -> Void
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onSelect) {
                HStack(spacing: 8) {
                    Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isActive ? Color.accentColor : Color.secondary)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                        Text("\(item.code) · \(item.market.displayName)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if let quote {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(quote.formattedPrice)
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                            Text(quote.formattedChangeRate)
                                .font(.caption2)
                                .foregroundStyle(quote.change >= 0 ? .red : .blue)
                                .monospacedDigit()
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onToggleRotation) {
                Image(
                    systemName: item.rotationEnabled
                        ? "arrow.triangle.2.circlepath.circle.fill"
                        : "arrow.triangle.2.circlepath.circle"
                )
            }
            .buttonStyle(.borderless)
            .help(item.rotationEnabled ? "자동 순환에서 제외" : "자동 순환에 포함")

            Button(action: onMoveUp) {
                Image(systemName: "chevron.up")
            }
            .buttonStyle(.borderless)
            .disabled(!canMoveUp)

            Button(action: onMoveDown) {
                Image(systemName: "chevron.down")
            }
            .buttonStyle(.borderless)
            .disabled(!canMoveDown)

            Button(action: onDelete) {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.red)
        }
        .padding(8)
        .background(isActive ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

private struct TickerSettingsView: View {
    @ObservedObject var viewModel: StockTickerViewModel

    var body: some View {
        Form {
            Section("자동 로테이션") {
                Toggle(
                    "관심 종목 자동 순환",
                    isOn: Binding(
                        get: { viewModel.autoRotationEnabled },
                        set: { viewModel.setAutoRotationEnabled($0) }
                    )
                )

                Picker(
                    "전환 간격",
                    selection: Binding(
                        get: { viewModel.rotationInterval },
                        set: { viewModel.setRotationInterval($0) }
                    )
                ) {
                    ForEach([5, 10, 30, 60], id: \.self) { seconds in
                        Text("\(seconds)초").tag(seconds)
                    }
                }

                LabeledContent("순환 대상", value: "\(viewModel.rotationItemCount)개")
            }

            Section("앱") {
                Toggle(
                    "메뉴 막대 시세 숨기기",
                    isOn: Binding(
                        get: { viewModel.privacyModeEnabled },
                        set: { viewModel.setPrivacyModeEnabled($0) }
                    )
                )

                Toggle(
                    "로그인 시 자동 실행",
                    isOn: Binding(
                        get: { viewModel.launchAtLoginEnabled },
                        set: { viewModel.setLaunchAtLogin($0) }
                    )
                )

                LabeledContent("시세 제공", value: "네이버 증권")
                LabeledContent("지원 시장", value: "한국 · 미국")
                LabeledContent("숨김 단축키", value: "⌃⌥ End")
                LabeledContent("이전 종목", value: "⌃⌥ Page Up")
                LabeledContent("다음 종목", value: "⌃⌥ Page Down")
                LabeledContent("버전", value: "2.4.0")
            }

            Section {
                Text("Control + Option + End로 숨김을 전환합니다. 표시 상태에서는 Page Up/Down으로 종목을 즉시 바꿉니다. MacBook에서는 Fn + 오른쪽/위/아래 화살표를 함께 누르세요.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct PriceMetric: View {
    let title: String
    let value: Double
    let market: StockMarket

    private var formattedValue: String {
        switch market {
        case .domestic:
            Int(value).formatted()
        case .unitedStates:
            "$\(value.formatted(.number.precision(.fractionLength(2))))"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(formattedValue)
                .font(.caption.weight(.semibold))
                .monospacedDigit()
        }
    }
}
