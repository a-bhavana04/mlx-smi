import Foundation

struct TelemetrySnapshot: Sendable {
    var timestamp: Date

    var memory: MemoryMetrics?
    var thermal: ThermalMetrics?
    var processes: [ProcessMetrics]?

    var advanced: AdvancedMetrics?
}

// MARK: - Memory

struct MemoryMetrics: Sendable {
    /// Total physical memory (bytes) if available.
    var totalBytes: UInt64?

    /// vm_statistics64-derived buckets (bytes).
    var activeBytes: UInt64?
    var inactiveBytes: UInt64?
    var wiredBytes: UInt64?
    var freeBytes: UInt64?
    var speculativeBytes: UInt64?

    /// A best-effort, public-signal pressure indicator for the *current process*.
    /// Values: "Normal" | "Warning" | "Critical"
    var processMemoryPressure: String?

    /// A simple proxy derived from vm stats (0 = low pressure, 1 = high pressure).
    var pressureProxy: Double?
}

// MARK: - Thermal

struct ThermalMetrics: Sendable {
    var state: String?
}

// MARK: - Processes

struct ProcessMetrics: Identifiable, Sendable {
    var id: Int32 { pid }
    var pid: Int32

    var name: String?
    var path: String?

    /// Resident set size (bytes)
    var rssBytes: UInt64?

    /// CPU usage as % of a single core over the sampling interval.
    var cpuPercent: Double?
}

// MARK: - Advanced (Experimental)

struct AdvancedMetrics: Sendable {
    var ioReport: IOReportMetrics?
    var powerMetrics: PowerMetrics?
}

struct IOReportMetrics: Sendable {
    var status: String?
    var gpuUtilizationPercent: Double?
    var aneUtilizationPercent: Double?
    var notes: String?
}

struct PowerMetrics: Sendable {
    var status: String?
}

