import Foundation
import Darwin

/// Optional, best-effort collector for IOReport (private API).
/// This collector must never be a hard dependency: it uses dlopen/dlsym and degrades gracefully.
actor IOReportCollector: TelemetryCollector {
    let id = "ioreport"
    let displayName = "IOReport (Experimental)"
    let isExperimental = true
    let isEnabledByDefault = false

    private var handle: UnsafeMutableRawPointer?
    private var availabilityChecked = false
    private var isUsableCached = false
    private var statusCached: String?

    deinit {
        if let handle {
            dlclose(handle)
        }
    }

    func isAvailable() async -> Bool {
        await ensureLoaded()
        return isUsableCached
    }

    func collect(at timestamp: Date) async -> TelemetrySnapshot {
        await ensureLoaded()
        var snapshot = TelemetrySnapshot(timestamp: timestamp)

        let metrics = IOReportMetrics(
            status: statusCached ?? (isUsableCached ? "Available" : "Unavailable"),
            gpuUtilizationPercent: nil,
            aneUtilizationPercent: nil,
            notes: isUsableCached
                ? "IOReport loaded dynamically. Counter enumeration is best-effort and may vary by macOS version/hardware."
                : "IOReport could not be loaded (private API missing/blocked)."
        )

        snapshot.advanced = AdvancedMetrics(
            ioReport: metrics,
            powerMetrics: nil
        )
        return snapshot
    }

    // MARK: - Private

    private func ensureLoaded() async {
        if availabilityChecked { return }
        availabilityChecked = true

        // Try common locations. On many systems it is in /usr/lib.
        let candidates = [
            "/usr/lib/libIOReport.dylib"
        ]

        for path in candidates {
            if let h = dlopen(path, RTLD_LAZY | RTLD_LOCAL) {
                handle = h
                break
            }
        }

        guard let handle else {
            isUsableCached = false
            statusCached = "Unavailable (libIOReport.dylib not found)"
            return
        }

        // Best-effort: verify at least one known symbol exists.
        // We intentionally don't hard-fail if symbols are renamed; we just report limited capability.
        let knownSymbols = [
            "IOReportCopyAllChannels",
            "IOReportCopyChannelsInGroup",
            "IOReportCreateSamples",
            "IOReportCreateSubscription"
        ]

        let resolved = knownSymbols.filter { dlsym(handle, $0) != nil }
        if resolved.isEmpty {
            isUsableCached = false
            statusCached = "Unavailable (IOReport symbols missing)"
        } else {
            isUsableCached = true
            statusCached = "Loaded (\(resolved.count) symbols resolved)"
        }
    }
}

