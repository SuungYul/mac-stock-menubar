import Foundation

struct QuoteResult: Sendable {
    let quote: StockQuote
    let pollingInterval: Int
}

struct NaverFinanceClient: Sendable {
    private let session: URLSession
    private let decoder = JSONDecoder()

    // 2026-07-16 13:12:19 Park Sung-yul
    // 테스트 가능한 네이버 증권 클라이언트를 생성한다.
    init(session: URLSession = .shared) {
        self.session = session
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 네이버 자동완성에서 한국·미국 주식 검색 결과를 조회한다.
    func searchStocks(query: String) async throws -> [StockSearchResult] {
        var components = URLComponents(
            string: "https://m.stock.naver.com/front-api/search/autoComplete"
        )
        components?.queryItems = [
            URLQueryItem(name: "query", value: query),
            URLQueryItem(name: "target", value: "stock")
        ]
        guard let url = components?.url else {
            throw NaverFinanceError.invalidURL
        }

        let data = try await requestData(from: url)
        let response = try decoder.decode(NaverSearchEnvelope.self, from: data)
        return response.result.items.compactMap(StockSearchResult.init(dto:))
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 종목 시장에 맞는 네이버 시세 API를 호출한다.
    func fetchQuote(for item: WatchlistItem) async throws -> QuoteResult {
        switch item.market {
        case .domestic:
            return try await fetchDomesticQuote(for: item)
        case .unitedStates:
            return try await fetchWorldQuote(for: item)
        }
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 종목 시장에 맞는 당일 1분봉 데이터를 조회한다.
    func fetchIntradayPoints(for item: WatchlistItem) async throws -> [IntradayPoint] {
        let marketPath = item.market == .domestic ? "domestic" : "foreign"
        guard let url = URL(
            string: "https://api.stock.naver.com/chart/\(marketPath)/item/\(item.reutersCode)?periodType=day"
        ) else {
            throw NaverFinanceError.invalidURL
        }

        let data = try await requestData(from: url)
        let response = try decoder.decode(NaverIntradayResponse.self, from: data)
        let points = response.currentSessionPoints
        guard !points.isEmpty else {
            throw NaverFinanceError.emptyData
        }
        return points
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 국내 종목의 실시간 시세와 서버 권장 조회 주기를 가져온다.
    private func fetchDomesticQuote(for item: WatchlistItem) async throws -> QuoteResult {
        guard let url = URL(
            string: "https://polling.finance.naver.com/api/realtime/domestic/stock/\(item.code)"
        ) else {
            throw NaverFinanceError.invalidURL
        }

        let data = try await requestData(from: url)
        let response = try decoder.decode(NaverPollingResponse.self, from: data)
        guard let dto = response.datas.first(where: { $0.itemCode == item.code }) else {
            throw NaverFinanceError.emptyData
        }
        return QuoteResult(
            quote: try StockQuote(domestic: dto, item: item),
            pollingInterval: max(response.pollingInterval / 1_000, 5)
        )
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 미국 종목의 실시간 기본 시세를 가져온다.
    private func fetchWorldQuote(for item: WatchlistItem) async throws -> QuoteResult {
        guard let url = URL(
            string: "https://api.stock.naver.com/stock/\(item.reutersCode)/basic"
        ) else {
            throw NaverFinanceError.invalidURL
        }

        let data = try await requestData(from: url)
        let response = try decoder.decode(NaverWorldQuoteDTO.self, from: data)
        return QuoteResult(
            quote: try StockQuote(world: response, item: item),
            pollingInterval: 7
        )
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 공통 헤더와 HTTP 상태 검증을 적용해 네이버 증권 데이터를 가져온다.
    private func requestData(from url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("https://m.stock.naver.com/", forHTTPHeaderField: "Referer")
        request.setValue(
            "Mozilla/5.0 (Macintosh; Apple Silicon Mac OS X) HynixTicker/2.0",
            forHTTPHeaderField: "User-Agent"
        )

        let (data, response) = try await session.data(for: request)
        guard
            let httpResponse = response as? HTTPURLResponse,
            (200..<300).contains(httpResponse.statusCode)
        else {
            throw NaverFinanceError.invalidResponse
        }
        return data
    }
}
