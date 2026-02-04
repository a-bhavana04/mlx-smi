import Foundation

protocol TelemetryCollector: Sendable {
    var id: String { get }
    var displayName: String { get }
    var isExperimental: Bool { get }
    var isEnabledByDefault: Bool { get }

    /// Best-effort readiness. Collectors must still return partial/optional data without throwing.
    func isAvailable() async -> Bool

    /// Collect a single snapshot. Never throw; return optional fields as nil if unavailable.
    func collect(at timestamp: Date) async -> TelemetrySnapshot
}

