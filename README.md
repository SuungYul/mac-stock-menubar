# mac-stock-menubar

네이버 증권 시세를 macOS 메뉴 막대에서 확인하는 SwiftUI 주식 티커입니다.

국내·미국 종목 검색, 관심 종목 관리, 자동 로테이션, 개인정보 보호 모드와 전역 단축키를 지원합니다. 국내 종목은 NXT 세션이 열려 있으면 NXT 시세를 우선 사용하고, 종료되거나 미지원 종목이면 KRX 시세로 자동 복귀합니다.

## 주요 기능

- 국내 및 미국 종목 검색·추가
- 관심 종목 삭제 및 순서 변경
- 선택 종목 자동 로테이션
- 메뉴 막대 종목명, 현재가, 등락률 표시
- 등락률 상승·하락 색상 구분
- 국내 KRX 당일 차트 및 미국 당일 차트
- NXT 프리·메인·애프터마켓 시세 자동 선택
- 메뉴 막대 시세 숨김 모드
- 로그인 시 자동 실행
- 관심 종목과 설정 자동 저장

## 지원 환경

- macOS 14 이상
- Apple Silicon Mac 기준
- Xcode 및 Swift 6.2 이상

## 설치 및 실행

저장소를 내려받은 뒤 프로젝트 디렉터리에서 실행합니다.

```bash
swift test
./scripts/package_app.sh ./dist
open ./dist/HynixTicker.app
```

`/Applications`에 설치하려면 다음 명령을 사용합니다.

```bash
ditto ./dist/HynixTicker.app /Applications/HynixTicker.app
open -a /Applications/HynixTicker.app
```

처음 실행하면 메뉴 막대에 차트 아이콘과 SK하이닉스 시세가 표시됩니다.

## 사용법

메뉴 막대의 텍스트 영역을 누르면 상세 팝오버가 열립니다.

### 시세

- 현재 종목의 가격, 등락률, 시가·고가·저가를 표시합니다.
- 좌우 버튼으로 관심 종목을 즉시 전환할 수 있습니다.
- 국내 종목 차트는 KRX 당일 차트입니다.
- 상세 팝오버가 열려 있는 동안 자동 로테이션은 일시 중지됩니다.

### 종목

1. `종목` 탭을 엽니다.
2. 종목명이나 종목 코드를 검색합니다.
3. 검색 결과에서 `추가`를 누릅니다.
4. 목록의 화살표로 순서를 바꾸거나 휴지통 버튼으로 삭제합니다.
5. 순환 아이콘으로 자동 로테이션 포함 여부를 설정합니다.

### 설정

- 자동 로테이션 사용 여부
- 5초, 10초, 30초, 60초 전환 간격
- 메뉴 막대 시세 숨김
- 로그인 시 자동 실행

## 전역 단축키

| 기능 | 외장 키보드 | MacBook 키보드 |
|---|---|---|
| 숨김/표시 | `Control + Option + End` | `Control + Option + Fn + →` |
| 이전 종목 | `Control + Option + Page Up` | `Control + Option + Fn + ↑` |
| 다음 종목 | `Control + Option + Page Down` | `Control + Option + Fn + ↓` |

숨김 상태에서는 이전·다음 종목 단축키가 동작하지 않습니다.

차트 아이콘을 클릭해도 숨김 모드를 전환할 수 있습니다.

## 국내 시세 선택 기준

네이버 국내 실시간 응답의 NXT 세션 상태를 확인합니다.

1. NXT 세션이 `OPEN`이고 가격 데이터가 유효하면 NXT 현재가를 표시합니다.
2. NXT가 닫혔거나 해당 종목이 NXT를 지원하지 않으면 KRX 시세를 표시합니다.
3. 메뉴 막대에는 현재 가격 출처를 `NXT`, `KRX`, `US`로 표시합니다.

NXT 운영 시간은 시장 정책에 따라 변경될 수 있습니다. 앱은 고정 시간표가 아니라 네이버 응답의 실제 세션 상태를 기준으로 전환합니다.

## 데이터 저장

관심 종목과 설정은 macOS `UserDefaults`에 저장됩니다.

- 번들 ID: `com.parksungyul.hynixticker`
- 저장 키: `ticker.snapshot.v2`

API 키나 별도 로그인 정보는 사용하지 않습니다.

## 프로젝트 구조

```text
Sources/HynixTicker/
├── ContentViews.swift
├── GlobalHotKeyController.swift
├── HynixTickerApp.swift
├── Models.swift
├── NaverFinanceClient.swift
├── StockTickerViewModel.swift
└── TickerStorage.swift

Tests/HynixTickerTests/
└── ModelsTests.swift
```

## 주의사항

- 이 프로젝트는 네이버가 공식 개발자 API로 문서화하지 않은 증권 웹 엔드포인트를 사용합니다.
- 네이버 응답 구조가 변경되면 시세 조회가 중단될 수 있습니다.
- 공개 배포나 상업적 사용 전에는 데이터 제공자의 이용약관과 시세 이용 권한을 확인해야 합니다.
- 표시되는 정보는 투자 참고용이며 거래 판단의 근거로 사용할 수 없습니다.

## 테스트

```bash
swift test
```

테스트에는 다음 항목이 포함됩니다.

- KRX 및 NXT 시세 변환
- NXT 종료 시 KRX 자동 복귀
- 미국 종목 시세 변환
- 당일 차트 데이터 필터링
- 관심 목록 저장·복원
- 숨김 상태의 종목 전환 단축키 제한
