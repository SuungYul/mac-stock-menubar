import Foundation

enum StockMarket: String, Codable, Sendable {
    case domestic
    case unitedStates

    var displayName: String {
        switch self {
        case .domestic: "한국"
        case .unitedStates: "미국"
        }
    }

    var currencyCode: String {
        switch self {
        case .domestic: "KRW"
        case .unitedStates: "USD"
        }
    }
}

enum QuoteSource: Equatable, Sendable {
    case krx
    case nxt
    case unitedStates

    var displayName: String {
        switch self {
        case .krx: "KRX"
        case .nxt: "NXT"
        case .unitedStates: "US"
        }
    }
}

struct WatchlistItem: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let code: String
    let name: String
    let reutersCode: String
    let exchange: String
    let market: StockMarket
    var rotationEnabled: Bool

    static let defaultHynix = WatchlistItem(
        id: "000660",
        code: "000660",
        name: "SK하이닉스",
        reutersCode: "000660",
        exchange: "KOSPI",
        market: .domestic,
        rotationEnabled: true
    )

    // 2026-07-16 13:12:19 Park Sung-yul
    // 검색 결과를 영구 저장 가능한 관심 종목으로 변환한다.
    init(searchResult: StockSearchResult) {
        self.id = searchResult.reutersCode
        self.code = searchResult.code
        self.name = searchResult.name
        self.reutersCode = searchResult.reutersCode
        self.exchange = searchResult.exchange
        self.market = searchResult.market
        self.rotationEnabled = true
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 저장 데이터 복원과 기본 종목 생성을 위한 전체 필드 초기화를 수행한다.
    init(
        id: String,
        code: String,
        name: String,
        reutersCode: String,
        exchange: String,
        market: StockMarket,
        rotationEnabled: Bool
    ) {
        self.id = id
        self.code = code
        self.name = name
        self.reutersCode = reutersCode
        self.exchange = exchange
        self.market = market
        self.rotationEnabled = rotationEnabled
    }
}

struct StockSearchResult: Identifiable, Equatable, Sendable {
    let id: String
    let code: String
    let name: String
    let reutersCode: String
    let exchange: String
    let market: StockMarket

    // 2026-07-16 13:12:19 Park Sung-yul
    // 네이버 자동완성 결과 중 지원하는 한국·미국 주식만 검색 모델로 변환한다.
    init?(dto: NaverSearchItemDTO) {
        let market: StockMarket
        switch dto.nationCode {
        case "KOR": market = .domestic
        case "USA": market = .unitedStates
        default: return nil
        }

        guard dto.category == "stock" else { return nil }
        let reutersCode = dto.reutersCode?.isEmpty == false ? dto.reutersCode! : dto.code
        self.id = reutersCode
        self.code = dto.code
        self.name = dto.name
        self.reutersCode = reutersCode
        self.exchange = dto.typeName
        self.market = market
    }
}

struct NaverSearchEnvelope: Decodable, Sendable {
    let result: NaverSearchPayload
}

struct NaverSearchPayload: Decodable, Sendable {
    let items: [NaverSearchItemDTO]
}

struct NaverSearchItemDTO: Decodable, Sendable {
    let code: String
    let name: String
    let typeName: String
    let reutersCode: String?
    let nationCode: String
    let category: String
}

struct NaverPollingResponse: Decodable, Sendable {
    let pollingInterval: Int
    let datas: [NaverDomesticQuoteDTO]
}

struct NaverDomesticQuoteDTO: Decodable, Sendable {
    let itemCode: String
    let stockName: String
    let closePriceRaw: String
    let compareToPreviousClosePriceRaw: String
    let fluctuationsRatioRaw: String
    let openPriceRaw: String
    let highPriceRaw: String
    let lowPriceRaw: String
    let marketStatus: String
    let localTradedAt: String
    let overMarketPriceInfo: NaverOverMarketPriceDTO?
}

struct NaverOverMarketPriceDTO: Decodable, Sendable {
    let tradingSessionType: String?
    let overMarketStatus: String?
    let overPrice: String?
    let openPrice: String?
    let highPrice: String?
    let lowPrice: String?
    let compareToPreviousClosePrice: String?
    let fluctuationsRatio: String?
    let localTradedAt: String?
}

struct NaverWorldQuoteDTO: Decodable, Sendable {
    let reutersCode: String
    let stockName: String
    let symbolCode: String
    let closePrice: String
    let compareToPreviousClosePrice: String
    let fluctuationsRatio: String
    let localTradedAt: String
    let marketStatus: String
    let stockItemTotalInfos: [NaverStockTotalInfoDTO]
}

struct NaverStockTotalInfoDTO: Decodable, Sendable {
    let code: String
    let value: String
}

struct NaverIntradayResponse: Decodable, Sendable {
    let tradeBaseAt: String
    let priceInfos: [NaverIntradayPointDTO]

    var currentSessionPoints: [IntradayPoint] {
        priceInfos
            .filter { $0.localDateTime.hasPrefix(tradeBaseAt) }
            .enumerated()
            .map {
                IntradayPoint(
                    id: $0.element.localDateTime,
                    sequence: $0.offset,
                    price: $0.element.currentPrice
                )
            }
    }
}

struct NaverIntradayPointDTO: Decodable, Sendable {
    let localDateTime: String
    let currentPrice: Double
}

struct IntradayPoint: Identifiable, Equatable, Sendable {
    let id: String
    let sequence: Int
    let price: Double
}

struct StockQuote: Equatable, Sendable {
    let itemID: String
    let code: String
    let name: String
    let exchange: String
    let market: StockMarket
    let source: QuoteSource
    let tradingSessionType: String?
    let price: Double
    let change: Double
    let changeRate: Double
    let open: Double
    let high: Double
    let low: Double
    let marketStatus: String
    let tradedAt: String

    // 2026-07-16 13:12:19 Park Sung-yul
    // NXT 운영 중에는 NXT 시세를 우선하고 그 외에는 KRX 시세로 변환한다.
    init(domestic dto: NaverDomesticQuoteDTO, item: WatchlistItem) throws {
        if
            let overMarket = dto.overMarketPriceInfo,
            overMarket.overMarketStatus == "OPEN",
            let price = overMarket.overPrice?.naverNumber,
            let change = overMarket.compareToPreviousClosePrice?.naverNumber,
            let changeRate = overMarket.fluctuationsRatio?.naverNumber,
            let open = overMarket.openPrice?.naverNumber,
            let high = overMarket.highPrice?.naverNumber,
            let low = overMarket.lowPrice?.naverNumber,
            let tradedAt = overMarket.localTradedAt
        {
            self.itemID = item.id
            self.code = item.code
            self.name = dto.stockName
            self.exchange = item.exchange
            self.market = .domestic
            self.source = .nxt
            self.tradingSessionType = overMarket.tradingSessionType
            self.price = price
            self.change = change
            self.changeRate = changeRate
            self.open = open
            self.high = high
            self.low = low
            self.marketStatus = "OPEN"
            self.tradedAt = tradedAt
            return
        }

        guard
            let price = dto.closePriceRaw.naverNumber,
            let change = dto.compareToPreviousClosePriceRaw.naverNumber,
            let changeRate = dto.fluctuationsRatioRaw.naverNumber,
            let open = dto.openPriceRaw.naverNumber,
            let high = dto.highPriceRaw.naverNumber,
            let low = dto.lowPriceRaw.naverNumber
        else {
            throw NaverFinanceError.invalidPayload
        }

        self.itemID = item.id
        self.code = item.code
        self.name = dto.stockName
        self.exchange = item.exchange
        self.market = .domestic
        self.source = .krx
        self.tradingSessionType = nil
        self.price = price
        self.change = change
        self.changeRate = changeRate
        self.open = open
        self.high = high
        self.low = low
        self.marketStatus = dto.marketStatus
        self.tradedAt = dto.localTradedAt
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 네이버 미국 시세 응답을 공통 시세 모델로 변환한다.
    init(world dto: NaverWorldQuoteDTO, item: WatchlistItem) throws {
        let totalValues = Dictionary(
            uniqueKeysWithValues: dto.stockItemTotalInfos.map { ($0.code, $0.value.naverNumber) }
        )
        guard
            let price = dto.closePrice.naverNumber,
            let change = dto.compareToPreviousClosePrice.naverNumber,
            let changeRate = dto.fluctuationsRatio.naverNumber,
            let open = totalValues["openPrice"] ?? nil,
            let high = totalValues["highPrice"] ?? nil,
            let low = totalValues["lowPrice"] ?? nil
        else {
            throw NaverFinanceError.invalidPayload
        }

        self.itemID = item.id
        self.code = item.code
        self.name = dto.stockName
        self.exchange = item.exchange
        self.market = .unitedStates
        self.source = .unitedStates
        self.tradingSessionType = nil
        self.price = price
        self.change = change
        self.changeRate = changeRate
        self.open = open
        self.high = high
        self.low = low
        self.marketStatus = dto.marketStatus
        self.tradedAt = dto.localTradedAt
    }

    var formattedPrice: String {
        switch market {
        case .domestic:
            "\(Int(price).formatted())원"
        case .unitedStates:
            "$\(price.formatted(.number.precision(.fractionLength(2))))"
        }
    }

    var formattedChange: String {
        let sign = change > 0 ? "+" : ""
        switch market {
        case .domestic:
            return "\(sign)\(Int(change).formatted())원"
        case .unitedStates:
            return "\(sign)$\(change.formatted(.number.precision(.fractionLength(2))))"
        }
    }

    var formattedChangeRate: String {
        let sign = changeRate > 0 ? "+" : ""
        return "\(sign)\(changeRate.formatted(.number.precision(.fractionLength(2))))%"
    }

    var marketStatusText: String {
        if source == .nxt {
            let sessionName: String
            switch tradingSessionType {
            case "PRE_MARKET": sessionName = "프리마켓"
            case "MAIN_MARKET", "REGULAR_MARKET": sessionName = "메인마켓"
            case "AFTER_MARKET": sessionName = "애프터마켓"
            default: sessionName = "거래"
            }
            return "NXT \(sessionName)"
        }

        let statusText: String
        switch marketStatus {
        case "OPEN": statusText = "장중"
        case "CLOSE": statusText = "장 마감"
        case "BEFORE": statusText = "장 시작 전"
        default: statusText = marketStatus
        }
        return source == .krx ? "KRX \(statusText)" : statusText
    }

    var naverURL: URL? {
        let path = market == .domestic
            ? "domestic/stock/\(itemID)"
            : "worldstock/stock/\(itemID)"
        return URL(string: "https://m.stock.naver.com/\(path)")
    }
}

struct TickerSnapshot: Codable, Equatable, Sendable {
    let watchlist: [WatchlistItem]
    let activeItemID: String
    let rotationInterval: Int
    let autoRotationEnabled: Bool
    var privacyModeEnabled: Bool? = nil
}

enum NaverFinanceError: LocalizedError, Sendable {
    case invalidURL
    case invalidResponse
    case invalidPayload
    case emptyData

    var errorDescription: String? {
        switch self {
        case .invalidURL: "네이버 증권 URL을 만들 수 없습니다."
        case .invalidResponse: "네이버 증권 서버 응답이 올바르지 않습니다."
        case .invalidPayload: "네이버 증권 응답 형식이 변경되었습니다."
        case .emptyData: "요청한 종목의 시세 데이터가 비어 있습니다."
        }
    }
}

private extension String {
    var naverNumber: Double? {
        Double(replacingOccurrences(of: ",", with: ""))
    }
}
