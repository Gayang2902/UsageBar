import Observation
import SwiftUI

@MainActor
final class StatusItemController: NSObject {
    let statusItem: NSStatusItem
    let popover = NSPopover()
    let hostingController: NSHostingController<PopoverView>
    private let store: UsageStore
    private var dashboard: NSWindow?
    private var sizeObservation: NSKeyValueObservation?
    private var labelGeneration = 0
    private var menuLayout = UserDefaults.standard.string(forKey: "menuBarLayout")

    init(store: UsageStore) {
        self.store = store
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        hostingController = NSHostingController(rootView: PopoverView(store: store))
        super.init()

        hostingController.rootView = PopoverView(store: store, openDashboard: { [weak self] in self?.openDashboard() })
        hostingController.sizingOptions = [.preferredContentSize]
        popover.behavior = .transient
        popover.animates = false
        popover.contentViewController = hostingController
        popover.contentSize = hostingController.view.fittingSize
        sizeObservation = hostingController.observe(\.preferredContentSize, options: [.new]) { [weak self] host, _ in
            let size = host.preferredContentSize
            DispatchQueue.main.async {
                guard let self, size.width > 0, size.height > 0, self.popover.contentSize != size else { return }
                self.popover.contentSize = size
            }
        }

        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePopover)
        statusItem.button?.toolTip = "UsageBar · 모델 사용량"
        updateLabel()
        NotificationCenter.default.addObserver(self, selector: #selector(defaultsChanged),
                                               name: UserDefaults.didChangeNotification, object: nil)
    }

    @objc func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
        } else if let button = statusItem.button {
            popover.contentSize = hostingController.view.fittingSize
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            hostingController.view.window?.makeKey()
        }
    }

    func openDashboard() {
        popover.performClose(nil)
        if dashboard == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 660),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered, defer: false)
            window.title = "모델 사용량"
            window.isReleasedWhenClosed = false
            window.contentViewController = NSHostingController(rootView: DashboardView(store: store))
            window.contentMinSize = NSSize(width: 660, height: 420)
            window.center()
            dashboard = window
        }
        dashboard?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func invalidate() {
        popover.performClose(nil)
        dashboard?.orderOut(nil)
        sizeObservation?.invalidate()
        NotificationCenter.default.removeObserver(self)
        NSStatusBar.system.removeStatusItem(statusItem)
        labelGeneration += 1
    }

    private func updateLabel() {
        labelGeneration += 1
        let generation = labelGeneration
        withObservationTracking {
            statusItem.button?.image = MenuBarLabel(store: store).image()
                ?? NSImage(systemSymbolName: "gauge", accessibilityDescription: "모델 사용량")
        } onChange: { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.labelGeneration == generation else { return }
                self.updateLabel()
            }
        }
    }

    @objc private func defaultsChanged() {
        let layout = UserDefaults.standard.string(forKey: "menuBarLayout")
        guard layout != menuLayout else { return }
        menuLayout = layout
        updateLabel()
    }
}
