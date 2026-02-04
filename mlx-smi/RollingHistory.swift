import Foundation

struct TimePoint<Value: Sendable>: Identifiable, Sendable {
    var id: Date { timestamp }
    var timestamp: Date
    var value: Value?
}

/// A small rolling history buffer keyed by time, for charts.
struct RollingHistory<Value: Sendable>: Sendable {
    private(set) var points: [TimePoint<Value>] = []
    let maxSeconds: TimeInterval
    let maxPoints: Int

    init(maxSeconds: TimeInterval = 120, maxPoints: Int = 180) {
        self.maxSeconds = maxSeconds
        self.maxPoints = maxPoints
    }

    mutating func append(_ point: TimePoint<Value>) {
        points.append(point)

        // Trim by count first (cheap).
        if points.count > maxPoints {
            points.removeFirst(points.count - maxPoints)
        }

        // Trim by time window.
        let cutoff = point.timestamp.addingTimeInterval(-maxSeconds)
        if let idx = points.firstIndex(where: { $0.timestamp >= cutoff }) {
            if idx > 0 {
                points.removeFirst(idx)
            }
        } else {
            // Everything is older than cutoff; keep only the newest point.
            points = [point]
        }
    }
}

