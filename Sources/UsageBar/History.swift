import Foundation

struct Sample: Codable, Hashable {
    let t: Date
    let series: String   // "<provider>/<window label>", e.g. "claude/주간 전체"
    let percent: Double

    var label: String { String(series.drop { $0 != "/" }.dropFirst()) }
}

enum HistoryRange: String, CaseIterable {
    case day, week

    var title: String { self == .day ? "24시간" : "7일" }
    var seconds: TimeInterval { self == .day ? 86_400 : 604_800 }
}

enum History {
    private static let retention: TimeInterval = 14 * 86_400
    /// Unchanged readings are only re-sampled this often, so flat stretches stay cheap.
    private static let minGap: TimeInterval = 600

    private static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("UsageBar")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("history.json")
    }

    static func load() -> [Sample] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return (try? decoder.decode([Sample].self, from: data)) ?? []
    }

    static func save(_ samples: [Sample]) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        guard let data = try? encoder.encode(samples) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    /// Returns the updated samples, or nil if nothing needed to change.
    static func recording(_ readings: [(series: String, percent: Double)], at now: Date, into samples: [Sample]) -> [Sample]? {
        var last: [String: Sample] = [:]
        for s in samples { last[s.series] = s }

        var result = samples
        for r in readings {
            if let l = last[r.series], l.percent == r.percent, now.timeIntervalSince(l.t) < minGap { continue }
            result.append(Sample(t: now, series: r.series, percent: r.percent))
        }

        let cutoff = now.addingTimeInterval(-retention)
        let pruned = result.first.map { $0.t < cutoff } ?? false
        if pruned { result.removeAll { $0.t < cutoff } }
        return result.count != samples.count || pruned ? result : nil
    }
}
