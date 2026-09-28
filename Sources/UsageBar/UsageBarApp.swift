import SwiftUI

@main
struct UsageBarApp: App {
    private let store = UsageStore()

    var body: some Scene {
        MenuBarExtra {
            PopoverView(store: store)
        } label: {
            MenuBarLabel(store: store)
        }
        .menuBarExtraStyle(.window)

        Window("모델 사용량", id: "dashboard") {
            DashboardView(store: store)
        }
        .defaultSize(width: 760, height: 660)
        .windowResizability(.contentMinSize)
    }
}
