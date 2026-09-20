import Foundation
import Observation

@MainActor
@Observable
final class UsageStore {
    var claude: LoadState = .loading
    var codex: LoadState = .loading
    var isRefreshing = false
    var lastRefresh: Date?
    var history: [Sample] = History.load()

    private static let pollInterval: Duration = .seconds(120)

    init() {
        UserDefaults.standard.register(defaults: [Notifier.thresholdKey: Notifier.defaultThreshold])
        Notifier.shared.start()
        Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: Self.pollInterval)
            }
        }
    }

    func state(for kind: ProviderKind) -> LoadState {
        switch kind {
        case .claude: claude
        case .codex: codex
        }
    }

    /// Skips the network call if the data is younger than `minAge` seconds.
    func refresh(minAge: TimeInterval = 0) async {
        if isRefreshing { return }
        if let last = lastRefresh, Date().timeIntervalSince(last) < minAge { return }
        isRefreshing = true
        defer { isRefreshing = false }

        async let claudeResult = Self.load(Providers.fetchClaude)
        async let codexResult = Self.load(Providers.fetchCodex)
        claude = await claudeResult
        codex = await codexResult
        lastRefresh = Date()

        record()
        for kind in ProviderKind.allCases {
            if let usage = state(for: kind).usage { await Notifier.shared.check(kind: kind, usage: usage) }
        }
    }

    private func record() {
        let readings = ProviderKind.allCases.flatMap { kind in
            (state(for: kind).usage?.windows ?? []).map { (series: "\(kind.rawValue)/\($0.label)", percent: $0.percent) }
        }
        if let updated = History.recording(readings, at: Date(), into: history) {
            history = updated
            History.save(updated)
        }
    }

    private static func load(_ fetch: () async throws -> ProviderUsage) async -> LoadState {
        do { return .loaded(try await fetch()) }
        catch { return .failed(error.localizedDescription) }
    }
}
