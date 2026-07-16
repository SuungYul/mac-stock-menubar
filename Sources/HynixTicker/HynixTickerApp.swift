import AppKit
import Carbon
import Combine
import SwiftUI

@main
struct HynixTickerApp: App {
    @NSApplicationDelegateAdaptor(TickerAppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

@MainActor
final class TickerAppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let viewModel = StockTickerViewModel()
    private let popover = NSPopover()
    private var statusItem: NSStatusItem?
    private var statusHostingView: StatusHostingView?
    private var stateObserver: AnyCancellable?
    private var globalHotKeys: GlobalHotKeyController?

    // 2026-07-16 13:27:00 Park Sung-yul
    // 커스텀 메뉴 막대 항목과 기존 시세 팝오버를 연결해 앱을 시작한다.
    func applicationDidFinishLaunching(_ notification: Notification) {
        let statusItem = NSStatusBar.system.statusItem(withLength: 40)
        guard let statusButton = statusItem.button else { return }
        let statusHostingView = StatusHostingView(
            rootView: StatusBarLabel(viewModel: viewModel)
        )

        statusButton.target = self
        statusButton.action = #selector(statusItemClicked(_:))
        statusButton.toolTip = "차트 아이콘: 시세 숨기기 · 텍스트: 상세 보기"
        statusHostingView.frame = statusButton.bounds
        statusHostingView.autoresizingMask = [.width, .height]
        statusButton.addSubview(statusHostingView)

        self.statusItem = statusItem
        self.statusHostingView = statusHostingView

        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.contentSize = NSSize(width: 440, height: 600)
        popover.contentViewController = NSHostingController(
            rootView: TickerPopoverView(viewModel: viewModel)
        )

        stateObserver = viewModel.objectWillChange.sink { [weak self] in
            DispatchQueue.main.async {
                self?.resizeStatusItem()
            }
        }

        registerGlobalHotKeys()
        viewModel.start()
        resizeStatusItem()
    }

    // 2026-07-16 13:27:00 Park Sung-yul
    // 앱 종료 시 macOS 상태바에서 커스텀 항목을 안전하게 제거한다.
    func applicationWillTerminate(_ notification: Notification) {
        guard let statusItem else { return }
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    // 2026-07-16 13:36:00 Park Sung-yul
    // 상세 팝오버가 표시되기 직전에 자동 종목 전환을 일시 중지한다.
    func popoverWillShow(_ notification: Notification) {
        viewModel.setRotationPaused(true)
    }

    // 2026-07-16 13:36:00 Park Sung-yul
    // 상세 팝오버가 닫히면 설정된 전체 간격으로 자동 전환을 다시 시작한다.
    func popoverDidClose(_ notification: Notification) {
        viewModel.setRotationPaused(false)
    }

    // 2026-07-16 13:27:00 Park Sung-yul
    // 메뉴 막대 텍스트 영역 클릭에 따라 시세 팝오버를 열거나 닫는다.
    private func togglePopover() {
        guard let statusButton = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(
                relativeTo: statusButton.bounds,
                of: statusButton,
                preferredEdge: .minY
            )
        }
    }

    // 2026-07-16 14:06:00 Park Sung-yul
    // 숨김 전환과 표시 상태의 이전·다음 종목 선택 전역 단축키를 등록한다.
    private func registerGlobalHotKeys() {
        let modifiers = UInt32(controlKey | optionKey)
        do {
            globalHotKeys = try GlobalHotKeyController(
                bindings: [
                    GlobalHotKeyBinding(
                        id: 1,
                        keyCode: UInt32(kVK_End),
                        modifiers: modifiers
                    ) { [weak self] in
                        guard let self else { return }
                        viewModel.setPrivacyModeEnabled(!viewModel.privacyModeEnabled)
                    },
                    GlobalHotKeyBinding(
                        id: 2,
                        keyCode: UInt32(kVK_PageUp),
                        modifiers: modifiers
                    ) { [weak self] in
                        self?.viewModel.selectAdjacentItemFromShortcut(offset: -1)
                    },
                    GlobalHotKeyBinding(
                        id: 3,
                        keyCode: UInt32(kVK_PageDown),
                        modifiers: modifiers
                    ) { [weak self] in
                        self?.viewModel.selectAdjacentItemFromShortcut(offset: 1)
                    }
                ]
            )
        } catch {
            NSLog("HynixTicker global hotkey registration failed: %@", error.localizedDescription)
        }
    }

    // 2026-07-16 13:29:00 Park Sung-yul
    // 차트 아이콘 클릭은 숨김 전환으로, 텍스트 클릭은 팝오버 전환으로 분기한다.
    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else { return }
        let point = sender.convert(event.locationInWindow, from: nil)
        if viewModel.privacyModeEnabled || point.x <= 26 {
            viewModel.setPrivacyModeEnabled(!viewModel.privacyModeEnabled)
        } else {
            togglePopover()
        }
    }

    // 2026-07-16 13:27:00 Park Sung-yul
    // 종목 전환과 숨김 상태에 맞춰 메뉴 막대 항목 너비를 최소 크기로 조정한다.
    private func resizeStatusItem() {
        guard let statusItem, let statusHostingView else { return }
        statusHostingView.layoutSubtreeIfNeeded()
        let contentWidth = ceil(statusHostingView.fittingSize.width)
        statusItem.length = max(28, contentWidth)

        // SwiftUI 전환 애니메이션 완료 후 남은 공간을 한 번 더 정리한다.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard
                let self,
                let statusItem = self.statusItem,
                let statusHostingView = self.statusHostingView
            else {
                return
            }
            statusHostingView.layoutSubtreeIfNeeded()
            statusItem.length = max(28, ceil(statusHostingView.fittingSize.width))
        }
    }
}

@MainActor
final class StatusHostingView: NSHostingView<StatusBarLabel> {
    // 2026-07-16 13:29:00 Park Sung-yul
    // 표준 상태바 버튼이 모든 클릭을 받아 아이콘 좌표를 판별하도록 한다.
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}
