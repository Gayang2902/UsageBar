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
    private(set) var enabledProviders: [ProviderKind]

    private static let pollInterval: Duration = .seconds(120)
    private let defaults: UserDefaults
    private let fetch: (ProviderKind) async throws -> ProviderUsage
    private let notify: (ProviderKind, ProviderUsage) async -> Void
    private var selectionRevision = 0

    init(defaults: UserDefaults = .standard, startPolling: Bool = true,
         fetch: @escaping (ProviderKind) async throws -> ProviderUsage = Providers.fetch,
         notify: @escaping (ProviderKind, ProviderUsage) async -> Void = { await Notifier.shared.check(kind: $0, usage: $1) }) {
        self.defaults = defaults
        self.fetch = fetch
        self.notify = notify
        defaults.register(defaults: [Notifier.thresholdKey: Notifier.defaultThreshold])
        let saved = defaults.stringArray(forKey: "enabledProviders")
        enabledProviders = ProviderKind.allCases.filter { saved?.contains($0.rawValue) ?? true }
        guard startPolling else { return }
        Notifier.shared.start()
        Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: Self.pollInterval)
            }
        }
    }

    func setEnabled(_ enabled: Bool, for kind: ProviderKind) {
        guard enabledProviders.contains(kind) != enabled else { return }
        enabledProviders = ProviderKind.allCases.filter { $0 == kind ? enabled : enabledProviders.contains($0) }
        defaults.set(enabledProviders.map(\.rawValue), forKey: "enabledProviders")
        selectionRevision += 1
        setState(.loading, for: kind)
        lastRefresh = nil
    }

    private func setState(_ state: LoadState, for kind: ProviderKind) {
        switch kind {
        case .claude: claude = state
        case .codex: codex = state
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
        guard !enabledProviders.isEmpty else { return }
        if let last = lastRefresh, Date().timeIntervalSince(last) < minAge { return }
        let revision = selectionRevision
        isRefreshing = true
        defer {
            isRefreshing = false
            // A selection made during an in-flight request needs its own fresh readings.
            if revision != selectionRevision {
                Task { await self.refresh() }
            }
        }

        let results = await withTaskGroup(of: (ProviderKind, LoadState).self) { group in
            for kind in enabledProviders {
                group.addTask { [fetch] in
                    (kind, await Self.load { try await fetch(kind) })
                }
            }
            var results: [(ProviderKind, LoadState)] = []
            for await result in group { results.append(result) }
            return results
        }
        guard revision == selectionRevision else { return }
        for (kind, result) in results {
            setState(Self.keepingLast(result, previous: state(for: kind)), for: kind)
        }
        lastRefresh = Date()

        record()
        for kind in enabledProviders {
            guard revision == selectionRevision else { return }
            if let usage = state(for: kind).fresh { await notify(kind, usage) }
        }
    }

    private func record() {
        let readings = enabledProviders.flatMap { kind in
            (state(for: kind).fresh?.windows ?? []).map { (series: "\(kind.rawValue)/\($0.label)", percent: $0.percent) }
        }
        guard !readings.isEmpty else { return }
        if let updated = History.recording(readings, at: Date(), into: history) {
            history = updated
            History.save(updated)
        }
    }

    private static func load(_ fetch: () async throws -> ProviderUsage) async -> LoadState {
        do { return .loaded(try await fetch()) }
        catch { return .failed(error.localizedDescription, last: nil) }
    }

    private static func keepingLast(_ new: LoadState, previous: LoadState) -> LoadState {
        if case .failed(let message, _) = new { return .failed(message, last: previous.usage) }
        return new
    }
}
