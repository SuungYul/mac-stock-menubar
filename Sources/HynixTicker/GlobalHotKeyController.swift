import Carbon
import Foundation

struct GlobalHotKeyBinding: @unchecked Sendable {
    let id: UInt32
    let keyCode: UInt32
    let modifiers: UInt32
    let action: @MainActor @Sendable () -> Void
}

enum GlobalHotKeyError: LocalizedError {
    case emptyBindings
    case duplicatedIdentifier(UInt32)
    case handlerInstallationFailed(OSStatus)
    case registrationFailed(identifier: UInt32, status: OSStatus)

    var errorDescription: String? {
        switch self {
        case .emptyBindings:
            "등록할 전역 단축키가 없습니다."
        case let .duplicatedIdentifier(identifier):
            "전역 단축키 식별자가 중복되었습니다. (\(identifier))"
        case let .handlerInstallationFailed(status):
            "전역 단축키 이벤트 처리기를 등록하지 못했습니다. (\(status))"
        case let .registrationFailed(identifier, status):
            "전역 단축키가 다른 앱에서 사용 중이거나 등록할 수 없습니다. (\(identifier), \(status))"
        }
    }
}

final class GlobalHotKeyController: @unchecked Sendable {
    private static let signature: OSType = 0x4859_544B

    private let actions: [UInt32: @MainActor @Sendable () -> Void]
    private var hotKeyReferences: [EventHotKeyRef] = []
    private var eventHandlerReference: EventHandlerRef?

    // 2026-07-16 14:06:00 Park Sung-yul
    // 접근성 권한 없이 여러 키 조합을 하나의 macOS 전역 단축키 처리기로 등록한다.
    init(bindings: [GlobalHotKeyBinding]) throws {
        guard !bindings.isEmpty else { throw GlobalHotKeyError.emptyBindings }
        var seenIdentifiers = Set<UInt32>()
        let duplicated = bindings
            .map(\.id)
            .first { !seenIdentifiers.insert($0).inserted }
        if let duplicated {
            throw GlobalHotKeyError.duplicatedIdentifier(duplicated)
        }
        self.actions = Dictionary(
            uniqueKeysWithValues: bindings.map { ($0.id, $0.action) }
        )

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let handlerStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData in
                guard let event, let userData else { return OSStatus(eventNotHandledErr) }
                let controller = Unmanaged<GlobalHotKeyController>
                    .fromOpaque(userData)
                    .takeUnretainedValue()

                var hotKeyID = EventHotKeyID(signature: 0, id: 0)
                let parameterStatus = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard
                    parameterStatus == noErr,
                    hotKeyID.signature == GlobalHotKeyController.signature
                else {
                    return OSStatus(eventNotHandledErr)
                }

                let identifier = hotKeyID.id
                Task { @MainActor in
                    controller.performAction(identifier: identifier)
                }
                return noErr
            },
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandlerReference
        )
        guard handlerStatus == noErr else {
            throw GlobalHotKeyError.handlerInstallationFailed(handlerStatus)
        }

        do {
            for binding in bindings {
                try register(binding)
            }
        } catch {
            unregisterAll()
            if let eventHandlerReference {
                RemoveEventHandler(eventHandlerReference)
                self.eventHandlerReference = nil
            }
            throw error
        }
    }

    // 2026-07-16 14:06:00 Park Sung-yul
    // 앱 종료 시 등록한 모든 전역 단축키와 이벤트 처리기를 해제한다.
    deinit {
        unregisterAll()
        if let eventHandlerReference {
            RemoveEventHandler(eventHandlerReference)
        }
    }

    // 2026-07-16 14:06:00 Park Sung-yul
    // 단축키 정의 하나를 고유 식별자와 함께 시스템에 등록한다.
    private func register(_ binding: GlobalHotKeyBinding) throws {
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: binding.id)
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(
            binding.keyCode,
            binding.modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &reference
        )
        guard status == noErr, let reference else {
            throw GlobalHotKeyError.registrationFailed(
                identifier: binding.id,
                status: status
            )
        }
        hotKeyReferences.append(reference)
    }

    // 2026-07-16 14:06:00 Park Sung-yul
    // 부분 등록 실패와 앱 종료 시 현재 등록된 단축키를 모두 해제한다.
    private func unregisterAll() {
        hotKeyReferences.forEach { UnregisterEventHotKey($0) }
        hotKeyReferences.removeAll(keepingCapacity: false)
    }

    // 2026-07-16 14:06:00 Park Sung-yul
    // 전역 키 식별자에 연결된 동작을 메인 액터에서 실행한다.
    @MainActor
    private func performAction(identifier: UInt32) {
        actions[identifier]?()
    }
}
