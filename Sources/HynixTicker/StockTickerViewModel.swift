import Combine
import Foundation
import ServiceManagement

@MainActor
final class StockTickerViewModel: ObservableObject {
    @Published private(set) var watchlist: [WatchlistItem]
    @Published private(set) var activeItemID: String
    @Published private(set) var quotes: [String: StockQuote] = [:]
    @Published private(set) var intradayPoints: [IntradayPoint] = []
    @Published private(set) var lastSuccessfulRefresh: Date?
    @Published private(set) var errorMessage: String?
    @Published private(set) var isLoading = false
    @Published private(set) var searchQuery = ""
    @Published private(set) var searchResults: [StockSearchResult] = []
    @Published private(set) var searchErrorMessage: String?
    @Published private(set) var isSearching = false
    @Published private(set) var rotationInterval: Int
    @Published private(set) var autoRotationEnabled: Bool
    @Published private(set) var launchAtLoginEnabled: Bool
    @Published private(set) var privacyModeEnabled: Bool
    private(set) var isRotationPaused = false

    private let client: NaverFinanceClient
    private let storage: TickerStorage
    private var pollingInterval = 7
    private var refreshTask: Task<Void, Never>?
    private var rotationTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?
    private var refreshDates: [String: Date] = [:]

    // 2026-07-16 13:12:19 Park Sung-yul
    // 저장된 관심 목록과 설정을 복원해 다종목 시세 상태를 초기화한다.
    init(
        client: NaverFinanceClient = NaverFinanceClient(),
        storage: TickerStorage = TickerStorage()
    ) {
        self.client = client
        self.storage = storage

        let snapshot = storage.load()
        let restoredWatchlist = snapshot?.watchlist ?? [.defaultHynix]
        self.watchlist = restoredWatchlist.isEmpty ? [.defaultHynix] : restoredWatchlist
        self.activeItemID = snapshot?.activeItemID ?? WatchlistItem.defaultHynix.id
        self.rotationInterval = [5, 10, 30, 60].contains(snapshot?.rotationInterval ?? 10)
            ? snapshot?.rotationInterval ?? 10
            : 10
        self.autoRotationEnabled = snapshot?.autoRotationEnabled ?? true
        self.launchAtLoginEnabled = SMAppService.mainApp.status == .enabled
        self.privacyModeEnabled = snapshot?.privacyModeEnabled ?? false

        if !self.watchlist.contains(where: { $0.id == self.activeItemID }) {
            self.activeItemID = self.watchlist[0].id
        }
    }

    var activeItem: WatchlistItem {
        watchlist.first(where: { $0.id == activeItemID }) ?? watchlist[0]
    }

    var activeQuote: StockQuote? {
        quotes[activeItemID]
    }

    var rotationItemCount: Int {
        watchlist.filter(\.rotationEnabled).count
    }

    var menuBarText: String {
        guard let quote = activeQuote else {
            return isLoading ? "\(activeItem.name) 조회 중" : "\(activeItem.name) --"
        }
        return "\(activeItem.name) \(quote.formattedPrice) \(quote.formattedChangeRate)"
    }

    var isStale: Bool {
        guard let lastSuccessfulRefresh else { return true }
        return Date().timeIntervalSince(lastSuccessfulRefresh) > Double(pollingInterval * 3)
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 중복 실행 없이 현재 종목 시세 조회와 자동 로테이션을 시작한다.
    func start() {
        guard refreshTask == nil else { return }

        refreshTask = Task { [weak self] in
            guard let self else { return }
            var nextChartRefresh = Date.distantPast

            while !Task.isCancelled {
                await refreshActiveQuote()
                if Date() >= nextChartRefresh {
                    await refreshActiveChart()
                    nextChartRefresh = Date().addingTimeInterval(60)
                }
                try? await Task.sleep(for: .seconds(pollingInterval))
            }
        }
        restartRotationTask()
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 사용자의 요청으로 현재 종목 시세와 차트를 즉시 갱신한다.
    func refreshNow() {
        refreshActiveContent()
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 지정한 관심 종목을 메뉴 막대와 상세 화면의 현재 종목으로 전환한다.
    func selectItem(id: String) {
        guard watchlist.contains(where: { $0.id == id }), activeItemID != id else { return }
        activeItemID = id
        lastSuccessfulRefresh = refreshDates[id]
        intradayPoints = []
        errorMessage = nil
        persistState()
        refreshActiveContent()
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 관심 목록 순서를 기준으로 이전 또는 다음 종목을 선택한다.
    func selectAdjacentItem(offset: Int) {
        guard let currentIndex = watchlist.firstIndex(where: { $0.id == activeItemID }) else { return }
        let nextIndex = (currentIndex + offset + watchlist.count) % watchlist.count
        selectItem(id: watchlist[nextIndex].id)
    }

    // 2026-07-16 14:06:00 Park Sung-yul
    // 시세 표시 상태에서만 전역 단축키를 통한 이전·다음 종목 전환을 허용한다.
    func selectAdjacentItemFromShortcut(offset: Int) {
        guard !privacyModeEnabled else { return }
        selectAdjacentItem(offset: offset)
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 검색 결과를 중복 없이 관심 목록에 추가하고 즉시 선택한다.
    func addSearchResult(_ result: StockSearchResult) {
        if watchlist.contains(where: { $0.id == result.id }) {
            selectItem(id: result.id)
        } else {
            watchlist.append(WatchlistItem(searchResult: result))
            activeItemID = result.id
            lastSuccessfulRefresh = nil
            intradayPoints = []
            persistState()
            restartRotationTask()
            refreshActiveContent()
        }
        updateSearchQuery("")
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 최소 한 종목을 유지하면서 관심 목록에서 지정 종목을 제거한다.
    func removeItem(id: String) {
        guard watchlist.count > 1 else {
            errorMessage = "관심 목록에는 최소 한 종목이 필요합니다."
            return
        }
        guard let removedIndex = watchlist.firstIndex(where: { $0.id == id }) else { return }

        watchlist.remove(at: removedIndex)
        quotes[id] = nil
        refreshDates[id] = nil
        if activeItemID == id {
            activeItemID = watchlist[min(removedIndex, watchlist.count - 1)].id
            lastSuccessfulRefresh = refreshDates[activeItemID]
            intradayPoints = []
            refreshActiveContent()
        }
        persistState()
        restartRotationTask()
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 관심 목록에서 종목을 한 칸 위나 아래로 이동한다.
    func moveItem(id: String, offset: Int) {
        guard let currentIndex = watchlist.firstIndex(where: { $0.id == id }) else { return }
        let destination = currentIndex + offset
        guard watchlist.indices.contains(destination) else { return }
        watchlist.swapAt(currentIndex, destination)
        persistState()
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 지정 종목의 자동 로테이션 포함 여부를 변경한다.
    func toggleRotation(id: String) {
        guard let index = watchlist.firstIndex(where: { $0.id == id }) else { return }
        watchlist[index].rotationEnabled.toggle()
        persistState()
        restartRotationTask()
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 자동 로테이션 사용 여부를 변경하고 실행 태스크를 재구성한다.
    func setAutoRotationEnabled(_ enabled: Bool) {
        autoRotationEnabled = enabled
        persistState()
        restartRotationTask()
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 허용된 범위에서 종목 로테이션 간격을 변경한다.
    func setRotationInterval(_ seconds: Int) {
        guard [5, 10, 30, 60].contains(seconds) else { return }
        rotationInterval = seconds
        persistState()
        restartRotationTask()
    }

    // 2026-07-16 13:27:00 Park Sung-yul
    // 메뉴 막대의 종목명과 시세를 숨기는 개인정보 보호 모드를 저장한다.
    func setPrivacyModeEnabled(_ enabled: Bool) {
        guard privacyModeEnabled != enabled else { return }
        privacyModeEnabled = enabled
        persistState()
    }

    // 2026-07-16 13:36:00 Park Sung-yul
    // 상세 팝오버 표시 중 자동 종목 전환을 중단하고 닫힌 뒤 새 주기로 재개한다.
    func setRotationPaused(_ paused: Bool) {
        guard isRotationPaused != paused else { return }
        isRotationPaused = paused
        restartRotationTask()
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 검색어 변경을 반영하고 짧은 디바운스 후 네이버 종목 검색을 실행한다.
    func updateSearchQuery(_ query: String) {
        searchQuery = query
        searchTask?.cancel()
        searchErrorMessage = nil

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            searchResults = []
            isSearching = false
            return
        }

        searchTask = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            isSearching = true
            defer { isSearching = false }

            do {
                searchResults = try await client.searchStocks(query: trimmed)
            } catch {
                searchResults = []
                searchErrorMessage = error.localizedDescription
            }
        }
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 검색 결과가 이미 관심 목록에 포함되어 있는지 확인한다.
    func isAdded(_ result: StockSearchResult) -> Bool {
        watchlist.contains(where: { $0.id == result.id })
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 사용자가 선택한 로그인 자동 실행 상태를 macOS에 등록한다.
    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginEnabled = SMAppService.mainApp.status == .enabled
        } catch {
            launchAtLoginEnabled = SMAppService.mainApp.status == .enabled
            errorMessage = "로그인 자동 실행 설정 실패: \(error.localizedDescription)"
        }
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 현재 종목의 시세와 차트를 별도 태스크에서 함께 갱신한다.
    private func refreshActiveContent() {
        Task {
            await refreshActiveQuote()
            await refreshActiveChart()
        }
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 현재 종목의 최신 시세를 캐시에 반영하고 조회 주기를 조정한다.
    private func refreshActiveQuote() async {
        let requestedItem = activeItem
        isLoading = quotes[requestedItem.id] == nil
        defer { isLoading = false }

        do {
            let result = try await client.fetchQuote(for: requestedItem)
            quotes[requestedItem.id] = result.quote
            pollingInterval = result.pollingInterval
            let refreshedAt = Date()
            refreshDates[requestedItem.id] = refreshedAt
            if activeItemID == requestedItem.id {
                lastSuccessfulRefresh = refreshedAt
                errorMessage = nil
            }
        } catch {
            if activeItemID == requestedItem.id {
                errorMessage = error.localizedDescription
            }
        }
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 현재 종목이 유지되는 경우에만 조회된 당일 차트를 화면에 반영한다.
    private func refreshActiveChart() async {
        let requestedItem = activeItem
        do {
            let points = try await client.fetchIntradayPoints(for: requestedItem)
            if activeItemID == requestedItem.id {
                intradayPoints = points
            }
        } catch {
            if activeItemID == requestedItem.id, errorMessage == nil {
                errorMessage = "차트 갱신 실패: \(error.localizedDescription)"
            }
        }
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 활성화된 로테이션 종목 중 다음 종목으로 순환한다.
    private func rotateToNextItem() {
        let candidates = watchlist.filter(\.rotationEnabled)
        guard candidates.count > 1 else { return }
        let currentIndex = candidates.firstIndex(where: { $0.id == activeItemID }) ?? -1
        let nextIndex = (currentIndex + 1) % candidates.count
        selectItem(id: candidates[nextIndex].id)
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 현재 설정과 관심 목록에 맞춰 자동 로테이션 태스크를 다시 시작한다.
    private func restartRotationTask() {
        rotationTask?.cancel()
        rotationTask = nil

        guard autoRotationEnabled, rotationItemCount > 1, !isRotationPaused else { return }
        rotationTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(rotationInterval))
                guard !Task.isCancelled else { return }
                rotateToNextItem()
            }
        }
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 관심 목록과 현재 로테이션 설정을 로컬 저장소에 기록한다.
    private func persistState() {
        storage.save(
            TickerSnapshot(
                watchlist: watchlist,
                activeItemID: activeItemID,
                rotationInterval: rotationInterval,
                autoRotationEnabled: autoRotationEnabled,
                privacyModeEnabled: privacyModeEnabled
            )
        )
    }
}
