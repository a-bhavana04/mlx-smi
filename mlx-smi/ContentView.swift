//
//  ContentView.swift
//  mlx-smi
//
//  Created by Bhavana Anand on 2/4/26.
//

import SwiftUI
import Charts
import AppKit

struct ContentView: View {
    @EnvironmentObject private var store: TelemetryStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            MemorySection(snapshot: store.lastSnapshot)

            Divider()

            ProcessSection(
                processes: store.filteredTopProcesses,
                enableFiltering: $store.enableProcessFiltering,
                sort: $store.processSort
            )

            Divider()

            ChartsSection(
                wiredGB: store.wiredGBHistory.points,
                pressure: store.pressureHistory.points
            )

            Divider()

            AdvancedSection(
                enableIOReport: $store.enableIOReportExperimental,
                snapshot: store.lastSnapshot
            )
        }
        .padding(12)
        .frame(width: 420)
        .onAppear {
            store.setUIVisible(true)
        }
        .onDisappear {
            store.setUIVisible(false)
        }
    }

    @ViewBuilder
    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("MLX-SMI")
                    .font(.headline)
                Text("Safe local telemetry (no sudo)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text("Thermal: \(store.lastSnapshot?.thermal?.state ?? "Unavailable")")
                    .font(.caption)
                if let ts = store.lastSnapshot?.timestamp {
                    Text("Updated: \(ts.formatted(date: .omitted, time: .standard))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - Memory

private struct MemorySection: View {
    let snapshot: TelemetrySnapshot?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Memory")
                .font(.subheadline)
                .fontWeight(.semibold)

            memoryCapsule

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Wired (GPU-locked / wired-like)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(ByteFormatting.human(snapshot?.memory?.wiredBytes))
                        .font(.body.monospacedDigit())
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text("Pressure proxy")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(PercentFormatting.human((snapshot?.memory?.pressureProxy).map { $0 * 100.0 }, digits: 0))
                        .font(.body.monospacedDigit())
                }
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Total")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(ByteFormatting.human(snapshot?.memory?.totalBytes))
                        .font(.caption.monospacedDigit())
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Process memory pressure")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(snapshot?.memory?.processMemoryPressure ?? "Unavailable")
                        .font(.caption.monospacedDigit())
                }
            }
        }
    }

    @ViewBuilder
    private var memoryCapsule: some View {
        let mem = snapshot?.memory

        let wired = mem?.wiredBytes
        let app = mem.flatMap { m -> UInt64? in
            guard let a = m.activeBytes, let i = m.inactiveBytes else { return nil }
            return a + i
        }
        let free = mem.flatMap { m -> UInt64? in
            guard let f = m.freeBytes, let s = m.speculativeBytes else { return nil }
            return f + s
        }

        let total = mem?.totalBytes ?? {
            if let wired, let app, let free { return wired + app + free }
            return nil
        }()

        if let wired, let app, let free, let total, total > 0 {
            let w = Double(wired) / Double(total)
            let a = Double(app) / Double(total)
            let f = Double(free) / Double(total)

            GeometryReader { geo in
                let width = geo.size.width
                HStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.orange.opacity(0.85))
                        .frame(width: max(4, width * w))
                    Rectangle()
                        .fill(Color.blue.opacity(0.75))
                        .frame(width: max(4, width * a))
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.green.opacity(0.75))
                        .frame(width: max(4, width * f))
                }
            }
            .frame(height: 14)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(.secondary.opacity(0.25))
            )
            .accessibilityLabel("Memory capsule")
        } else {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(.secondary.opacity(0.12))
                .frame(height: 14)
                .overlay(
                    Text("Unavailable")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                )
        }
    }
}

// MARK: - Processes

private struct ProcessSection: View {
    let processes: [ProcessMetrics]
    @Binding var enableFiltering: Bool
    @Binding var sort: TelemetryStore.ProcessSort

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Top Processes")
                    .font(.subheadline)
                    .fontWeight(.semibold)

                Spacer()

                Picker("Sort", selection: $sort) {
                    ForEach(TelemetryStore.ProcessSort.allCases) { s in
                        Text(s.rawValue).tag(s)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 150)
            }

            Toggle("Filter: python/swift/node + names containing “mlx”", isOn: $enableFiltering)
                .font(.caption)

            if processes.isEmpty {
                Text("Unavailable")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 6) {
                    ForEach(processes) { p in
                        ProcessRow(p: p)
                    }
                }
            }
        }
    }
}

private struct ProcessRow: View {
    let p: ProcessMetrics

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(p.name ?? "pid \(p.pid)")
                    .font(.body)
                    .lineLimit(1)
                Text("pid \(p.pid)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 1) {
                Text(ByteFormatting.human(p.rssBytes))
                    .font(.caption.monospacedDigit())
                Text(PercentFormatting.human(p.cpuPercent, digits: 0))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 8)
        .background(.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

// MARK: - Charts

private struct ChartsSection: View {
    let wiredGB: [TimePoint<Double>]
    let pressure: [TimePoint<Double>]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Rolling (last ~3 min)")
                .font(.subheadline)
                .fontWeight(.semibold)

            HStack(spacing: 12) {
                chartCard(
                    title: "Wired (GB)",
                    points: wiredGB.compactMap { p in
                        guard let v = p.value else { return nil }
                        return (p.timestamp, v)
                    },
                    yDomain: nil
                )

                chartCard(
                    title: "Pressure proxy",
                    points: pressure.compactMap { p in
                        guard let v = p.value else { return nil }
                        return (p.timestamp, v)
                    },
                    yDomain: 0...1
                )
            }
        }
    }

    @ViewBuilder
    private func chartCard(
        title: String,
        points: [(Date, Double)],
        yDomain: ClosedRange<Double>?
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)

            if points.isEmpty {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(.secondary.opacity(0.08))
                    Text("Unavailable")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(height: 90)
            } else {
                Chart(points, id: \.0) { (t, v) in
                    LineMark(
                        x: .value("Time", t),
                        y: .value("Value", v)
                    )
                    .interpolationMethod(.catmullRom)
                }
                .chartXAxis(.hidden)
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 3))
                }
                .ifLet(yDomain) { view, domain in
                    view.chartYScale(domain: domain)
                }
                .frame(height: 90)
            }
        }
        .padding(10)
        .background(.secondary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

// MARK: - Advanced

private struct AdvancedSection: View {
    @Binding var enableIOReport: Bool
    let snapshot: TelemetrySnapshot?

    private let powermetricsCommand = "sudo powermetrics --samplers smc -i 1000"

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Advanced Telemetry (Experimental)")
                .font(.subheadline)
                .fontWeight(.semibold)

            Toggle("Enable IOReport (private API, best-effort; no sudo)", isOn: $enableIOReport)
                .font(.caption)

            VStack(alignment: .leading, spacing: 4) {
                Text("IOReport status")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(snapshot?.advanced?.ioReport?.status ?? "Unavailable")
                    .font(.caption.monospacedDigit())
                if let notes = snapshot?.advanced?.ioReport?.notes {
                    Text(notes)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text("powermetrics (requires sudo; opt-in)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("This app will not prompt for admin privileges or run sudo. To opt in, run the following in Terminal:")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(powermetricsCommand)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .padding(6)
                        .background(.secondary.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                    Button("Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(powermetricsCommand, forType: .string)
                    }
                    .font(.caption)
                }

                Text("MVP: UI + instructions only (no auto-run).")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Small helpers

private extension View {
    @ViewBuilder
    func ifLet<T, Content: View>(_ value: T?, transform: (Self, T) -> Content) -> some View {
        if let value {
            transform(self, value)
        } else {
            self
        }
    }
}
