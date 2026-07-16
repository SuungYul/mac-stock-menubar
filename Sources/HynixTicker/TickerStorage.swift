import Foundation

struct TickerStorage {
    private let defaults: UserDefaults
    private let key = "ticker.snapshot.v2"

    // 2026-07-16 13:12:19 Park Sung-yul
    // 지정된 UserDefaults에 관심 목록과 로테이션 설정을 저장하도록 초기화한다.
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 저장된 앱 상태를 복원하고 손상된 데이터는 안전하게 무시한다.
    func load() -> TickerSnapshot? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(TickerSnapshot.self, from: data)
    }

    // 2026-07-16 13:12:19 Park Sung-yul
    // 현재 관심 목록과 로테이션 설정을 원자적으로 저장한다.
    func save(_ snapshot: TickerSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: key)
    }
}
