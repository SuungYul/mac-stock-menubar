import Foundation
import XCTest
@testable import HynixTicker

final class ModelsTests: XCTestCase {
    // 2026-07-16 13:12:19 Park Sung-yul
    // 네이버 국내 현재가 응답이 공통 시세 모델로 정확히 변환되는지 검증한다.
    func testDomesticQuoteMapping() throws {
        let json = """
        {
          "pollingInterval": 7000,
          "datas": [{
            "itemCode": "000660",
            "stockName": "SK하이닉스",
            "closePriceRaw": "1847000",
            "compareToPreviousClosePriceRaw": "-235000",
            "fluctuationsRatioRaw": "-11.29",
            "openPriceRaw": "1902000",
            "highPriceRaw": "1919000",
            "lowPriceRaw": "1821000",
            "marketStatus": "OPEN",
            "localTradedAt": "2026-07-16T11:19:12+09:00"
          }]
        }
        """

        let response = try JSONDecoder().decode(
            NaverPollingResponse.self,
            from: Data(json.utf8)
        )
        let quote = try StockQuote(
            domestic: try XCTUnwrap(response.datas.first),
            item: .defaultHynix
        )

        XCTAssertEqual(response.pollingInterval, 7_000)
        XCTAssertEqual(quote.price, 1_847_000)
        XCTAssertEqual(quote.change, -235_000)
        XCTAssertEqual(quote.changeRate, -11.29)
        XCTAssertEqual(quote.formattedPrice, "1,847,000원")
        XCTAssertEqual(quote.source, .krx)
        XCTAssertEqual(quote.marketStatusText, "KRX 장중")
    }

    // 2026-07-16 16:02:00 Park Sung-yul
    // NXT 세션이 열려 있으면 KRX 종가 대신 NXT 현재가와 세션 정보를 사용하는지 검증한다.
    func testDomesticQuoteUsesOpenNXTSession() throws {
        let json = """
        {
          "itemCode": "000660",
          "stockName": "SK하이닉스",
          "closePriceRaw": "1842000",
          "compareToPreviousClosePriceRaw": "-240000",
          "fluctuationsRatioRaw": "-11.53",
          "openPriceRaw": "1902000",
          "highPriceRaw": "1919000",
          "lowPriceRaw": "1821000",
          "marketStatus": "CLOSE",
          "localTradedAt": "2026-07-16T15:30:00+09:00",
          "overMarketPriceInfo": {
            "tradingSessionType": "AFTER_MARKET",
            "overMarketStatus": "OPEN",
            "overPrice": "1,855,000",
            "openPrice": "1,987,000",
            "highPrice": "1,987,000",
            "lowPrice": "1,821,000",
            "compareToPreviousClosePrice": "-227,000",
            "fluctuationsRatio": "-10.90",
            "localTradedAt": "2026-07-16T15:48:20+09:00"
          }
        }
        """

        let dto = try JSONDecoder().decode(NaverDomesticQuoteDTO.self, from: Data(json.utf8))
        let quote = try StockQuote(domestic: dto, item: .defaultHynix)

        XCTAssertEqual(quote.source, .nxt)
        XCTAssertEqual(quote.price, 1_855_000)
        XCTAssertEqual(quote.change, -227_000)
        XCTAssertEqual(quote.changeRate, -10.90)
        XCTAssertEqual(quote.open, 1_987_000)
        XCTAssertEqual(quote.marketStatusText, "NXT 애프터마켓")
        XCTAssertEqual(quote.tradedAt, "2026-07-16T15:48:20+09:00")
    }

    // 2026-07-16 16:02:00 Park Sung-yul
    // NXT 세션이 닫혀 있으면 제공된 NXT 값이 있어도 KRX 시세로 복귀하는지 검증한다.
    func testDomesticQuoteFallsBackToKRXWhenNXTClosed() throws {
        let json = """
        {
          "itemCode": "000660",
          "stockName": "SK하이닉스",
          "closePriceRaw": "1842000",
          "compareToPreviousClosePriceRaw": "-240000",
          "fluctuationsRatioRaw": "-11.53",
          "openPriceRaw": "1902000",
          "highPriceRaw": "1919000",
          "lowPriceRaw": "1821000",
          "marketStatus": "CLOSE",
          "localTradedAt": "2026-07-16T15:30:00+09:00",
          "overMarketPriceInfo": {
            "tradingSessionType": "AFTER_MARKET",
            "overMarketStatus": "CLOSE",
            "overPrice": "1,855,000",
            "openPrice": "1,987,000",
            "highPrice": "1,987,000",
            "lowPrice": "1,821,000",
            "compareToPreviousClosePrice": "-227,000",
            "fluctuationsRatio": "-10.90",
            "localTradedAt": "2026-07-16T20:00:00+09:00"
          }
        }
        """

        let dto = try JSONDecoder().decode(NaverDomesticQuoteDTO.self, from: Data(json.utf8))
        let quote = try StockQuote(domestic: dto, item: .defaultHynix)

        XCTAssertEqual(quote.source, .krx)
        XCTAssertEqual(quote.price, 1_842_000)
        XCTAssertEqual(quote.marketStatusText, "KRX 장 마감")
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 네이버 미국 시세 응답의 소수 가격과 주요 가격 정보 변환을 검증한다.
    func testWorldQuoteMapping() throws {
        let json = """
        {
          "reutersCode": "AAPL.O",
          "stockName": "애플",
          "symbolCode": "AAPL",
          "closePrice": "327.50",
          "compareToPreviousClosePrice": "12.64",
          "fluctuationsRatio": "4.01",
          "localTradedAt": "2026-07-15T16:00:00-04:00",
          "marketStatus": "CLOSE",
          "stockItemTotalInfos": [
            {"code": "openPrice", "value": "317.62"},
            {"code": "highPrice", "value": "328.73"},
            {"code": "lowPrice", "value": "317.32"}
          ]
        }
        """
        let dto = try JSONDecoder().decode(NaverWorldQuoteDTO.self, from: Data(json.utf8))
        let item = WatchlistItem(
            id: "AAPL.O",
            code: "AAPL",
            name: "애플",
            reutersCode: "AAPL.O",
            exchange: "나스닥 증권거래소",
            market: .unitedStates,
            rotationEnabled: true
        )
        let quote = try StockQuote(world: dto, item: item)

        XCTAssertEqual(quote.price, 327.50)
        XCTAssertEqual(quote.open, 317.62)
        XCTAssertEqual(quote.high, 328.73)
        XCTAssertEqual(quote.low, 317.32)
        XCTAssertEqual(quote.formattedPrice, "$327.50")
        XCTAssertEqual(quote.formattedChangeRate, "+4.01%")
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 당일 차트가 이전 거래일 데이터를 제외하고 순서를 재구성하는지 검증한다.
    func testCurrentSessionChartFiltering() throws {
        let json = """
        {
          "tradeBaseAt": "20260716",
          "priceInfos": [
            {"localDateTime": "20260716090000", "currentPrice": 1909000},
            {"localDateTime": "20260716090100", "currentPrice": 1892000},
            {"localDateTime": "20260715153000", "currentPrice": 2082000}
          ]
        }
        """

        let response = try JSONDecoder().decode(
            NaverIntradayResponse.self,
            from: Data(json.utf8)
        )

        XCTAssertEqual(response.currentSessionPoints.count, 2)
        XCTAssertEqual(response.currentSessionPoints.map(\.sequence), [0, 1])
        XCTAssertEqual(response.currentSessionPoints.map(\.price), [1_909_000, 1_892_000])
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 자동완성 결과가 지원 시장과 Reuters 종목 코드를 올바르게 식별하는지 검증한다.
    func testSearchResultMarketMapping() throws {
        let appleDTO = NaverSearchItemDTO(
            code: "AAPL",
            name: "애플",
            typeName: "나스닥 증권거래소",
            reutersCode: "AAPL.O",
            nationCode: "USA",
            category: "stock"
        )
        let unsupportedDTO = NaverSearchItemDTO(
            code: "7203",
            name: "도요타",
            typeName: "도쿄 거래소",
            reutersCode: "7203.T",
            nationCode: "JPN",
            category: "stock"
        )

        let apple = try XCTUnwrap(StockSearchResult(dto: appleDTO))
        XCTAssertEqual(apple.market, .unitedStates)
        XCTAssertEqual(apple.reutersCode, "AAPL.O")
        XCTAssertNil(StockSearchResult(dto: unsupportedDTO))
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 관심 목록과 로테이션 설정이 UserDefaults에 동일하게 저장·복원되는지 검증한다.
    func testTickerStorageRoundTrip() throws {
        let suiteName = "HynixTickerTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let storage = TickerStorage(defaults: defaults)
        let snapshot = TickerSnapshot(
            watchlist: [.defaultHynix],
            activeItemID: WatchlistItem.defaultHynix.id,
            rotationInterval: 30,
            autoRotationEnabled: true,
            privacyModeEnabled: true
        )

        storage.save(snapshot)

        XCTAssertEqual(storage.load(), snapshot)
    }

    // 2026-07-16 13:27:00 Park Sung-yul
    // 숨김 설정이 없던 2.0 저장 데이터도 손실 없이 복원되는지 검증한다.
    func testLegacySnapshotWithoutPrivacyMode() throws {
        let json = """
        {
          "watchlist": [{
            "id": "000660",
            "code": "000660",
            "name": "SK하이닉스",
            "reutersCode": "000660",
            "exchange": "KOSPI",
            "market": "domestic",
            "rotationEnabled": true
          }],
          "activeItemID": "000660",
          "rotationInterval": 10,
          "autoRotationEnabled": true
        }
        """

        let snapshot = try JSONDecoder().decode(TickerSnapshot.self, from: Data(json.utf8))

        XCTAssertNil(snapshot.privacyModeEnabled)
        XCTAssertEqual(snapshot.watchlist, [.defaultHynix])
    }

    // 2026-07-16 13:31:00 Park Sung-yul
    // 메뉴 막대 초기 문구가 종목코드 대신 사용자가 식별할 종목명을 표시하는지 검증한다.
    @MainActor
    func testMenuBarTextUsesStockName() throws {
        let suiteName = "HynixTickerMenuBarTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let viewModel = StockTickerViewModel(storage: TickerStorage(defaults: defaults))

        XCTAssertEqual(viewModel.menuBarText, "SK하이닉스 --")
        XCTAssertFalse(viewModel.menuBarText.contains("000660"))
    }

    // 2026-07-16 13:36:00 Park Sung-yul
    // 상세 팝오버 표시 상태가 자동 로테이션 일시 중지 상태에 반영되는지 검증한다.
    @MainActor
    func testRotationPauseState() throws {
        let suiteName = "HynixTickerRotationPauseTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let viewModel = StockTickerViewModel(storage: TickerStorage(defaults: defaults))

        viewModel.setRotationPaused(true)
        XCTAssertTrue(viewModel.isRotationPaused)

        viewModel.setRotationPaused(false)
        XCTAssertFalse(viewModel.isRotationPaused)
    }

    // 2026-07-16 14:06:00 Park Sung-yul
    // 종목 전환 단축키가 표시 상태에서만 동작하고 숨김 상태에서는 무시되는지 검증한다.
    @MainActor
    func testShortcutSelectionRespectsPrivacyMode() throws {
        let suiteName = "HynixTickerShortcutSelectionTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let samsung = WatchlistItem(
            id: "005930",
            code: "005930",
            name: "삼성전자",
            reutersCode: "005930",
            exchange: "KOSPI",
            market: .domestic,
            rotationEnabled: true
        )
        let storage = TickerStorage(defaults: defaults)
        storage.save(
            TickerSnapshot(
                watchlist: [.defaultHynix, samsung],
                activeItemID: WatchlistItem.defaultHynix.id,
                rotationInterval: 10,
                autoRotationEnabled: true,
                privacyModeEnabled: false
            )
        )
        let viewModel = StockTickerViewModel(storage: storage)

        viewModel.selectAdjacentItemFromShortcut(offset: 1)
        XCTAssertEqual(viewModel.activeItemID, samsung.id)

        viewModel.setPrivacyModeEnabled(true)
        viewModel.selectAdjacentItemFromShortcut(offset: -1)
        XCTAssertEqual(viewModel.activeItemID, samsung.id)
    }
}
