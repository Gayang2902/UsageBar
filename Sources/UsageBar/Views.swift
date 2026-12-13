import Charts
import SwiftUI

// MARK: Style

private extension ProviderKind {
    var symbol: String {
        switch self {
        case .claude: "sparkle"
        case .codex: "chevron.left.forwardslash.chevron.right"
        }
    }

    var tint: Color {
        switch self {
        case .claude: Color(red: 0.85, green: 0.47, blue: 0.34)
        case .codex: Color(red: 0.20, green: 0.66, blue: 0.58)
        }
    }
}

private extension ProviderKind {
    var chartColors: [Color] {
        switch self {
        case .claude: [tint, Color(red: 0.95, green: 0.72, blue: 0.30), Color(red: 0.68, green: 0.45, blue: 0.62)]
        case .codex: [tint, Color(red: 0.35, green: 0.58, blue: 0.90)]
        }
    }
}

private extension View {
    func cardStyle() -> some View {
        padding(14)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(.white.opacity(0.22), lineWidth: 0.5)
            }
            .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
    }
}

private enum MenuBarLayout: String, CaseIterable {
    case vertical, horizontal

    var title: String { self == .vertical ? "세로 (2줄)" : "가로 (한 줄)" }
}

private func levelColor(_ percent: Double) -> Color {
    percent >= 85 ? .red : percent >= 60 ? .orange : .green
}

func resetText(_ date: Date, now: Date) -> String {
    let seconds = Int(date.timeIntervalSince(now))
    guard seconds > 0 else { return "곧 초기화" }
    let days = seconds / 86_400, hours = seconds % 86_400 / 3600, minutes = seconds % 3600 / 60
    let remaining = days > 0 ? "\(days)일 \(hours)시간" : hours > 0 ? "\(hours)시간 \(minutes)분" : "\(max(minutes, 1))분"
    return "\(remaining) 후 초기화 · \(date.formatted(.dateTime.weekday(.abbreviated).hour().minute()))"
}

// MARK: Components

private struct ProviderSelection: View {
    let store: UsageStore

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("추적할 제공사").font(.caption.weight(.medium)).foregroundStyle(.secondary)
            HStack(spacing: 8) {
                ForEach(ProviderKind.allCases, id: \.self) { kind in
                    let enabled = store.enabledProviders.contains(kind)
                    Button {
                        store.setEnabled(!enabled, for: kind)
                        Task { await store.refresh() }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: enabled ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(enabled ? kind.tint : .secondary)
                            Text(kind.selectionTitle)
                                .font(.caption.weight(.medium))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(kind.tint.opacity(enabled ? 0.14 : 0.03), in: Capsule())
                        .overlay { Capsule().strokeBorder(kind.tint.opacity(enabled ? 0.4 : 0.12), lineWidth: 1) }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(kind.selectionTitle)
                    .accessibilityValue(enabled ? "추적 켜짐" : "추적 꺼짐")
                    .help(enabled ? "\(kind.title) 추적 끄기" : "\(kind.title) 추적 켜기")
                }
            }
        }
    }
}

private struct NoProvidersView: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "gauge.with.dots.needle.0percent")
                .font(.largeTitle).foregroundStyle(.secondary)
            Text("추적할 제공사를 선택하세요").font(.headline)
            Text("위에서 제공사를 켜면 사용량과 추이를 확인할 수 있어요.")
                .font(.caption).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .cardStyle()
    }
}

private struct UsageBar: View {
    let percent: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.08))
                let color = levelColor(percent)
                Capsule()
                    .fill(LinearGradient(colors: [color.opacity(0.65), color], startPoint: .leading, endPoint: .trailing))
                    .frame(width: percent > 0 ? max(8, geo.size.width * min(percent, 100) / 100) : 0)
            }
        }
        .frame(height: 8)
        .animation(.smooth, value: percent)
    }
}

private struct WindowRow: View {
    let window: UsageWindow
    let dot: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                HStack(spacing: 6) {
                    Circle().fill(dot).frame(width: 7, height: 7)
                    Text(window.label).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(Int(window.percent.rounded()))%")
                    .font(.system(size: 22, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            UsageBar(percent: window.percent)
            if let resetsAt = window.resetsAt {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    Text(resetText(resetsAt, now: context.date)).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct ProviderCard: View {
    let kind: ProviderKind
    let state: LoadState

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: kind.symbol)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(kind.tint.gradient, in: RoundedRectangle(cornerRadius: 7))
                Text(kind.title).font(.headline)
                Spacer()
                if let plan = state.usage?.plan {
                    Text(plan)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(kind.tint)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(kind.tint.opacity(0.15), in: Capsule())
                }
            }
            switch state {
            case .loading:
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 56)
            case .failed(let message, let last):
                if let last { windowRows(last) }
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            case .loaded(let usage):
                windowRows(usage)
            }
        }
        .cardStyle()
    }

    @ViewBuilder
    private func windowRows(_ usage: ProviderUsage) -> some View {
        ForEach(Array(usage.windows.enumerated()), id: \.element.id) { index, window in
            WindowRow(window: window, dot: kind.chartColors[index % kind.chartColors.count])
        }
    }
}

private extension HistoryRange {
    /// Short fixed formats (24h clock / m/d) so edge ticks don't get truncated.
    static func axisFormat(span: TimeInterval) -> Date.FormatStyle {
        span <= 36 * 3600
            ? Date.FormatStyle().locale(Locale(identifier: "en_GB")).hour().minute()
            : Date.FormatStyle().locale(Locale(identifier: "en_US")).month(.defaultDigits).day()
    }
}

private struct TrendCard: View {
    let kind: ProviderKind
    let history: [Sample]
    let labels: [String]
    let range: HistoryRange
    /// Popover variant: no title/legend (row dots carry the colors) and a shorter plot.
    var compact = false

    var body: some View {
        let now = Date()
        let rangeStart = now.addingTimeInterval(-range.seconds)
        let samples = history.filter { $0.t >= rangeStart && $0.series.hasPrefix(kind.rawValue + "/") && labels.contains($0.label) }
        // Fit the X axis to what's actually recorded: a young history would otherwise be a stub at the right edge.
        let span = max(now.timeIntervalSince(samples.map(\.t).min() ?? rangeStart), 600)
        let start = now.addingTimeInterval(-span)
        let colors = labels.indices.map { kind.chartColors[$0 % kind.chartColors.count] }

        VStack(alignment: .leading, spacing: 10) {
            if !compact { Text("사용량 추이").font(.subheadline.weight(.semibold)) }
            if samples.count < 2 {
                Text("앱이 실행되는 동안 사용량이 기록되고, 쌓이면 여기에 그래프가 그려져요.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: compact ? 50 : 120)
            } else {
                Chart(samples, id: \.self) { sample in
                    LineMark(x: .value("시간", sample.t), y: .value("사용량", sample.percent))
                        .foregroundStyle(by: .value("윈도우", sample.label))
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
                .chartXScale(domain: start...now, range: .plotDimension(padding: 20))
                .chartYScale(domain: 0...100)
                .chartForegroundStyleScale(domain: labels, range: colors)
                .chartXAxis {
                    // Ticks at 20/40/60/80% of the range: automatic ticks land on the plot edge and get truncated.
                    AxisMarks(values: (1...4).map { start.addingTimeInterval(span * Double($0) / 5) }) { _ in
                        AxisGridLine()
                        AxisValueLabel(format: HistoryRange.axisFormat(span: span))
                    }
                }
                .chartYAxis {
                    AxisMarks(values: [0, 50, 100]) { value in
                        AxisGridLine()
                        AxisValueLabel { Text("\(value.as(Int.self) ?? 0)%") }
                    }
                }
                .chartLegend(compact ? .hidden : .visible)
                .chartLegend(position: .bottom, alignment: .leading)
                .frame(height: compact ? 70 : 150)
            }
        }
        .cardStyle()
    }
}

private struct SettingsMenu: View {
    @AppStorage(Notifier.thresholdKey) private var threshold = Notifier.defaultThreshold
    @AppStorage("menuBarLayout") private var layout: MenuBarLayout = .vertical

    var body: some View {
        Menu {
            Toggle("로그인 시 자동 실행", isOn: Binding(get: { LoginItem.isEnabled }, set: { LoginItem.set($0) }))
            Picker("알림 임계치", selection: $threshold) {
                Text("끔").tag(0)
                ForEach([70, 80, 85, 90, 95], id: \.self) { Text("\($0)%").tag($0) }
            }
            Picker("메뉴바 배치", selection: $layout) {
                ForEach(MenuBarLayout.allCases, id: \.self) { Text($0.title).tag($0) }
            }
        } label: {
            Image(systemName: "gearshape")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("설정")
    }
}

private struct RefreshButton: View {
    let store: UsageStore

    var body: some View {
        Button {
            Task { await store.refresh() }
        } label: {
            Image(systemName: "arrow.clockwise")
                .rotationEffect(.degrees(store.isRefreshing ? 360 : 0))
                .animation(store.isRefreshing ? .linear(duration: 1).repeatForever(autoreverses: false) : .default, value: store.isRefreshing)
        }
        .buttonStyle(.borderless)
        .disabled(store.isRefreshing)
        .help("새로고침")
    }
}

private struct UpdatedLabel: View {
    let store: UsageStore

    var body: some View {
        if let last = store.lastRefresh {
            Text("업데이트 \(last.formatted(date: .omitted, time: .shortened))").font(.caption).foregroundStyle(.secondary)
        }
    }
}

// MARK: Screens

@MainActor
struct MenuBarLabel {
    let store: UsageStore
    @AppStorage("menuBarLayout") private var layout: MenuBarLayout = .vertical

    private func text(_ state: LoadState) -> String {
        state.usage.map { "\(Int($0.peak.rounded()))%" } ?? "–"
    }

    private func row(_ symbol: String, _ state: LoadState) -> some View {
        GridRow {
            Image(systemName: symbol)
            Text(text(state)).gridColumnAlignment(.trailing)
        }
    }

    @ViewBuilder private var labelContent: some View {
        if store.enabledProviders.isEmpty {
            Image(systemName: "gauge")
                .font(.system(size: 13))
        } else if store.enabledProviders.count == 1, let kind = store.enabledProviders.first {
            HStack(spacing: 4) {
                Image(systemName: kind.symbol)
                Text(text(store.state(for: kind)))
            }
            .font(.system(size: 13, weight: .medium))
        } else {
            switch layout {
            case .horizontal:
                HStack(spacing: 3) {
                    Image(systemName: "sparkle")
                    Text(text(store.claude))
                    Image(systemName: "chevron.left.forwardslash.chevron.right").padding(.leading, 4)
                    Text(text(store.codex))
                }
                .font(.system(size: 13, weight: .medium))
            case .vertical:
                Grid(alignment: .leading, horizontalSpacing: 4, verticalSpacing: 0) {
                    row("sparkle", store.claude)
                    row("chevron.left.forwardslash.chevron.right", store.codex)
                }
                .font(.system(size: 9.5, weight: .semibold))
            }
        }
    }

    /// Render both readings into a single template image for the native status item.
    func image() -> NSImage? {
        let renderer = ImageRenderer(content: labelContent.monospacedDigit().foregroundStyle(.black))
        renderer.scale = 2
        let image = renderer.nsImage
        image?.isTemplate = true
        return image
    }
}

struct PopoverView: View {
    let store: UsageStore
    var openDashboard: () -> Void = {}
    @AppStorage("chartRange") private var range: HistoryRange = .day

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("모델 사용량").font(.title3.weight(.semibold))
                Spacer()
                RefreshButton(store: store)
            }
            ProviderSelection(store: store)
            if store.enabledProviders.isEmpty { NoProvidersView() }
            ForEach(store.enabledProviders, id: \.self) { kind in
                let state = store.state(for: kind)
                ProviderCard(kind: kind, state: state)
                TrendCard(kind: kind, history: store.history, labels: state.usage?.windows.map(\.label) ?? [], range: range, compact: true)
            }
            HStack {
                UpdatedLabel(store: store)
                Spacer()
                SettingsMenu()
                Button("대시보드") {
                    openDashboard()
                }
                Button("종료") { NSApp.terminate(nil) }
            }
            .buttonStyle(.borderless)
            .font(.caption)
        }
        .padding(14)
        .frame(width: 360)
        .task { await store.refresh(minAge: 30) }
    }
}

struct DashboardView: View {
    let store: UsageStore
    @AppStorage("chartRange") private var range: HistoryRange = .day

    var body: some View {
        ScrollView {
            content
        }
        .frame(minWidth: 660, minHeight: 420)
        .background { GlassBackground() }
    }

    private var content: some View {
        VStack(spacing: 14) {
            HStack {
                Text("AI 사용량").font(.title3.weight(.semibold))
                Spacer()
                Picker("기간", selection: $range) {
                    ForEach(HistoryRange.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 150)
            }
            ProviderSelection(store: store)
            if store.enabledProviders.isEmpty { NoProvidersView() }
            HStack(alignment: .top, spacing: 14) {
                ForEach(store.enabledProviders, id: \.self) { kind in
                    let state = store.state(for: kind)
                    VStack(spacing: 14) {
                        ProviderCard(kind: kind, state: state)
                        TrendCard(kind: kind, history: store.history, labels: state.usage?.windows.map(\.label) ?? [], range: range)
                    }
                }
            }
            HStack {
                UpdatedLabel(store: store)
                Spacer()
                SettingsMenu()
                RefreshButton(store: store)
            }
        }
        .padding(20)
    }
}
