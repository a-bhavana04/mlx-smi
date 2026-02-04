import Foundation
import Combine

final class TelemetryStore: ObservableObject {
    // MARK: - User settings / toggles

    @Published var enableProcessFiltering: Bool = true
    @Published var enableIOReportExperimental: Bool = false

    @Published var processSort: ProcessSort = .rss
    enum ProcessSort: String, CaseIterable, Identifiable {
        case rss = "RSS"
        case cpu = "CPU"
        var id: String { rawValue }
    }

    // MARK: - Current values

    @Published private(set) var lastSnapshot: TelemetrySnapshot?
    @Published private(set) var lastError: String?

    @Published private(set) var wiredGBHistory = RollingHistory<Double>(maxSeconds: 180, maxPoints: 180)
    @Published private(set) var pressureHistory = RollingHistory<Double>(maxSeconds: 180, maxPoints: 180)

    // MARK: - Internals

    private let publicCollector = PublicMetricsCollector()
    private var ioReportCollector: IOReportCollector?

    private var samplingTask: Task<Void, Never>?
    private var uiVisible: Bool = false

    func start() {
        if samplingTask != nil { return }
        samplingTask = Task { [weak self] in
            guard let self else { return }
            await self.runLoop()
        }
    }

    func stop() {
        samplingTask?.cancel()
        samplingTask = nil
    }

    @MainActor
    func setUIVisible(_ visible: Bool) {
        uiVisible = visible
        Task {
            await publicCollector.setProcessCollectionEnabled(visible)
        }
    }

    var filteredTopProcesses: [ProcessMetrics] {
        guard let processes = lastSnapshot?.processes else { return [] }
        let filtered = enableProcessFiltering ? processes.filter(matchesMLFilter(_:)) : processes
        let sorted: [ProcessMetrics]
        switch processSort {
        case .rss:
            sorted = filtered.sorted { ($0.rssBytes ?? 0) > ($1.rssBytes ?? 0) }
        case .cpu:
            sorted = filtered.sorted { ($0.cpuPercent ?? -1) > ($1.cpuPercent ?? -1) }
        }
        return Array(sorted.prefix(10))
    }

    // MARK: - Loop

    private func runLoop() async {
        // Default: conservative; only go to 1 Hz when the popover view is visible.
        while !Task.isCancelled {
            let now = Date()
            var snapshot = await publicCollector.collect(at: now)

            let enableIOReport = await MainActor.run { self.enableIOReportExperimental }
            if enableIOReport {
                if ioReportCollector == nil {
                    ioReportCollector = IOReportCollector()
                }
                if let io = ioReportCollector {
                    let adv = await io.collect(at: now).advanced
                    if snapshot.advanced == nil { snapshot.advanced = adv }
                    else {
                        snapshot.advanced?.ioReport = adv?.ioReport
                    }
                }
            } else {
                ioReportCollector = nil
            }

            await apply(snapshot: snapshot)
            await MainActor.run { self.lastError = nil }

            let interval: TimeInterval = await MainActor.run { self.uiVisible ? 1.0 : 5.0 }
            do {
                try await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            } catch {
                break
            }
        }
    }

    @MainActor
    private func apply(snapshot: TelemetrySnapshot) async {
        lastSnapshot = snapshot

        let wiredGB = ByteFormatting.gigabytes(snapshot.memory?.wiredBytes)
        wiredGBHistory.append(TimePoint(timestamp: snapshot.timestamp, value: wiredGB))

        pressureHistory.append(TimePoint(timestamp: snapshot.timestamp, value: snapshot.memory?.pressureProxy))
    }

    // MARK: - Filters

    private func matchesMLFilter(_ p: ProcessMetrics) -> Bool {
        let name = (p.name ?? "").lowercased()
        if name == "python" || name == "python3" || name == "swift" || name == "node" { return true }
        if name.contains("mlx") { return true }
        let path = (p.path ?? "").lowercased()
        if path.contains("mlx") { return true }
        return false
    }
}

