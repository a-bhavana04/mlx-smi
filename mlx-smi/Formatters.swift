import Foundation

enum ByteFormatting {
    static func human(_ bytes: UInt64?) -> String {
        guard let bytes else { return "Unavailable" }
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .memory)
    }

    static func gigabytes(_ bytes: UInt64?) -> Double? {
        guard let bytes else { return nil }
        return Double(bytes) / 1_073_741_824.0
    }
}

enum PercentFormatting {
    static func human(_ value: Double?, digits: Int = 0) -> String {
        guard let value else { return "Unavailable" }
        return String(format: "%.\(digits)f%%", value)
    }
}

