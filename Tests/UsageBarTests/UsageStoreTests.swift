import XCTest
@testable import UsageBar

final class UsageStoreTests: XCTestCase {
    private func defaults() -> UserDefaults {
        let suite = "UsageBarTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return defaults
    }

    @MainActor
    func testSelectionPersistsIncludingAllDisabled() async {
        let defaults = defaults()
        let store = UsageStore(defaults: defaults, startPolling: false)
        XCTAssertEqual(store.enabledProviders, [.claude, .codex])

        store.setEnabled(false, for: .claude)
        XCTAssertEqual(UsageStore(defaults: defaults, startPolling: false).enabledProviders, [.codex])
        store.setEnabled(false, for: .codex)
        XCTAssertEqual(UsageStore(defaults: defaults, startPolling: false).enabledProviders, [])
        store.setEnabled(true, for: .claude)
        XCTAssertEqual(UsageStore(defaults: defaults, startPolling: false).enabledProviders, [.claude])
    }

    @MainActor
    func testRefreshOnlyFetchesSelectedProviderAndSkipsWhenEmpty() async {
        let defaults = defaults()
        defaults.set(["codex"], forKey: "enabledProviders")
        var fetched: [ProviderKind] = []
        var notified: [ProviderKind] = []
        let store = UsageStore(defaults: defaults, startPolling: false, fetch: { kind in
            fetched.append(kind)
            return ProviderUsage(plan: "Test", windows: [])
        }, notify: { kind, _ in notified.append(kind) })
        await store.refresh()
        XCTAssertEqual(fetched, [.codex])
        XCTAssertEqual(notified, [.codex])
        XCTAssertEqual(store.codex.usage?.plan, "Test")
        XCTAssertNil(store.claude.usage)

        store.setEnabled(false, for: .codex)
        await store.refresh()
        XCTAssertEqual(fetched, [.codex])
        XCTAssertEqual(notified, [.codex])
        XCTAssertNil(store.codex.usage)
        XCTAssertNil(store.lastRefresh)
    }

    @MainActor
    func testSelectionChangeDuringFetchDiscardsOldResultAndRefreshesNewProvider() async {
        let defaults = defaults()
        defaults.set(["claude"], forKey: "enabledProviders")
        let started = expectation(description: "Claude request started")
        let switched = expectation(description: "Codex reading applied")
        var pending: CheckedContinuation<ProviderUsage, Never>?
        let store = UsageStore(defaults: defaults, startPolling: false, fetch: { kind in
            if kind == .claude {
                return await withCheckedContinuation { continuation in
                    pending = continuation
                    started.fulfill()
                }
            }
            return ProviderUsage(plan: "New selection", windows: [])
        }, notify: { kind, _ in
            XCTAssertEqual(kind, .codex)
            switched.fulfill()
        })
        let refresh = Task { await store.refresh() }
        await fulfillment(of: [started], timeout: 2)
        store.setEnabled(false, for: .claude)
        store.setEnabled(true, for: .codex)
        await store.refresh() // Coalesced with the pending request.
        pending?.resume(returning: ProviderUsage(plan: "Old selection", windows: []))
        await refresh.value
        await fulfillment(of: [switched], timeout: 2)
        XCTAssertNil(store.claude.usage)
        XCTAssertEqual(store.codex.usage?.plan, "New selection")
        XCTAssertEqual(store.enabledProviders, [.codex])
    }
}
