import AppKit
import XCTest
@testable import UsageBar

final class StatusItemControllerTests: XCTestCase {
    @MainActor
    private func settleLayout() async {
        try? await Task.sleep(for: .milliseconds(50))
        for _ in 0..<3 {
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }
    }

    @MainActor
    func testNativePopoverResizesThroughRepeatedProviderSelectionsAndReopens() async {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        NSApp.finishLaunching()
        NSApp.activate(ignoringOtherApps: true)
        let suite = "StatusItemControllerTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UsageStore(defaults: defaults, startPolling: false,
                               fetch: { _ in ProviderUsage(plan: nil, windows: []) }, notify: { _, _ in })
        store.lastRefresh = Date().addingTimeInterval(3600)
        let controller = StatusItemController(store: store)
        defer { controller.invalidate() }
        await settleLayout()
        controller.togglePopover()
        await settleLayout()
        XCTAssertTrue(controller.popover.isShown)
        let selections: [[ProviderKind]] = [[], [.codex], [], [.codex], [.claude, .codex], [.claude], []]
        var heights = Set<Int>()
        for _ in 0..<10 {
            for selected in selections {
                let previousSelection = store.enabledProviders
                let previousImage = controller.statusItem.button?.image
                for kind in ProviderKind.allCases { store.setEnabled(selected.contains(kind), for: kind) }
                controller.hostingController.view.layoutSubtreeIfNeeded()
                await settleLayout()
                XCTAssertTrue(controller.popover.isShown, "Loading state must keep the popover open")
                XCTAssertEqual(controller.popover.contentSize.height,
                               controller.hostingController.preferredContentSize.height, accuracy: 1)
                if previousSelection != selected {
                    XCTAssertFalse(controller.statusItem.button?.image === previousImage,
                                   "The menu bar label must follow provider selection")
                }
                let loadingImage = controller.statusItem.button?.image
                let usage = ProviderUsage(plan: "Test", windows: [
                    UsageWindow(id: "week", label: "주간", percent: 14, resetsAt: nil)
                ])
                for kind in selected {
                    switch kind {
                    case .claude: store.claude = .loaded(usage)
                    case .codex: store.codex = .loaded(usage)
                    }
                }
                store.lastRefresh = Date().addingTimeInterval(3600)
                controller.hostingController.view.layoutSubtreeIfNeeded()
                await settleLayout()
                let size = controller.popover.contentSize
                heights.insert(Int(size.height))
                XCTAssertTrue(controller.popover.isShown)
                XCTAssertNotNil(controller.hostingController.view.window)
                XCTAssertEqual(size.width, 360, accuracy: 1)
                XCTAssertEqual(size.height, controller.hostingController.preferredContentSize.height, accuracy: 1)
                XCTAssertNotNil(controller.statusItem.button?.image)
                if !selected.isEmpty {
                    XCTAssertFalse(controller.statusItem.button?.image === loadingImage,
                                   "The menu bar label must update after usage loads")
                }
            }
            controller.togglePopover()
            XCTAssertFalse(controller.popover.isShown)
            controller.togglePopover()
            await settleLayout()
            XCTAssertTrue(controller.popover.isShown)
        }
        XCTAssertGreaterThanOrEqual(heights.count, 3)
    }
}
