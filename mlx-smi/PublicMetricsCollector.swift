import Foundation
import Darwin
import Darwin.Mach
// (No Dispatch-based memory pressure source; keep public + crash-proof.)

actor PublicMetricsCollector: TelemetryCollector {
    let id = "public"
    let displayName = "Public Metrics"
    let isExperimental = false
    let isEnabledByDefault = true

    nonisolated init() {}

    private var includeProcesses: Bool = true
    private var lastCPUSampleAt: Date?
    private var lastCPUTimeNsByPID: [Int32: UInt64] = [:]

    func isAvailable() async -> Bool { true }

    func setProcessCollectionEnabled(_ enabled: Bool) {
        includeProcesses = enabled
    }

    func collect(at timestamp: Date) async -> TelemetrySnapshot {
        var snapshot = TelemetrySnapshot(timestamp: timestamp)

        snapshot.memory = await collectMemory()
        snapshot.thermal = collectThermal()
        if includeProcesses {
            snapshot.processes = await collectProcesses(at: timestamp)
        } else {
            snapshot.processes = nil
        }

        return snapshot
    }

    // MARK: - Memory

    private func collectMemory() async -> MemoryMetrics {
        var m = MemoryMetrics()

        m.totalBytes = sysctlUInt64("hw.memsize")
        m.processMemoryPressure = nil

        guard let (vm, pageSize) = readVMStats() else { return m }

        func bytes(_ pages: UInt64) -> UInt64 { pages &* pageSize }

        m.activeBytes = bytes(UInt64(vm.active_count))
        m.inactiveBytes = bytes(UInt64(vm.inactive_count))
        m.wiredBytes = bytes(UInt64(vm.wire_count))
        m.freeBytes = bytes(UInt64(vm.free_count))
        m.speculativeBytes = bytes(UInt64(vm.speculative_count))

        let freeishPages = UInt64(vm.free_count) + UInt64(vm.speculative_count)
        let totalPages =
            UInt64(vm.active_count) +
            UInt64(vm.inactive_count) +
            UInt64(vm.wire_count) +
            UInt64(vm.free_count) +
            UInt64(vm.speculative_count)

        if totalPages > 0 {
            let freeish = Double(freeishPages) / Double(totalPages)
            m.pressureProxy = max(0, min(1, 1.0 - freeish))
        }

        return m
    }

    private func readVMStats() -> (vm_statistics64_data_t, UInt64)? {
        var pageSize: vm_size_t = 0
        let hostPort = mach_host_self()
        guard host_page_size(hostPort, &pageSize) == KERN_SUCCESS else { return nil }

        var vmStats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result: kern_return_t = withUnsafeMutablePointer(to: &vmStats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(hostPort, HOST_VM_INFO64, intPtr, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return (vmStats, UInt64(pageSize))
    }

    private func sysctlUInt64(_ name: String) -> UInt64? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var value: UInt64 = 0
        var valueSize = size
        guard sysctlbyname(name, &value, &valueSize, nil, 0) == 0 else { return nil }
        return value
    }

    // MARK: - Thermal

    private func collectThermal() -> ThermalMetrics {
        let state: String
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: state = "Nominal"
        case .fair: state = "Fair"
        case .serious: state = "Serious"
        case .critical: state = "Critical"
        @unknown default: state = "Unknown"
        }
        return ThermalMetrics(state: state)
    }

    // MARK: - Processes

    private func collectProcesses(at timestamp: Date) async -> [ProcessMetrics] {
        let pids = listPIDs()
        if pids.isEmpty { return [] }

        let interval = updateAndGetIntervalSeconds(now: timestamp)
        let coreCount = max(1, ProcessInfo.processInfo.activeProcessorCount)

        var out: [ProcessMetrics] = []
        out.reserveCapacity(min(pids.count, 256))

        for pid in pids {
            if pid <= 0 { continue }

            let name = procName(pid)
            let path = procPath(pid)
            let taskInfo = procTaskInfo(pid)
            let rss = taskInfo?.pti_resident_size

            let cpu: Double?
            if let totalCPUTimeNs = taskInfo.map({ $0.pti_total_user + $0.pti_total_system }), interval > 0 {
                cpu = cpuPercentSingleCore(
                    pid: pid,
                    totalCPUTimeNs: totalCPUTimeNs,
                    intervalSeconds: interval,
                    coreCount: coreCount
                )
            } else {
                cpu = nil
            }

            out.append(ProcessMetrics(
                pid: pid,
                name: name,
                path: path,
                rssBytes: rss,
                cpuPercent: cpu
            ))
        }

        // Keep payload small but preserve "top by RSS" and "top by CPU".
        let topByRSS = out.sorted { ($0.rssBytes ?? 0) > ($1.rssBytes ?? 0) }.prefix(50)
        let topByCPU = out.sorted { ($0.cpuPercent ?? -1) > ($1.cpuPercent ?? -1) }.prefix(50)

        var byPID: [Int32: ProcessMetrics] = [:]
        byPID.reserveCapacity(100)
        for p in topByRSS { byPID[p.pid] = p }
        for p in topByCPU { byPID[p.pid] = p }

        return Array(byPID.values)
    }

    private func listPIDs() -> [Int32] {
        let bytes = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0)
        if bytes <= 0 { return [] }
        let count = Int(bytes) / MemoryLayout<pid_t>.stride
        var buffer = Array<pid_t>(repeating: 0, count: count)
        let bytes2 = buffer.withUnsafeMutableBytes { raw in
            proc_listpids(UInt32(PROC_ALL_PIDS), 0, raw.baseAddress, Int32(raw.count))
        }
        if bytes2 <= 0 { return [] }
        return buffer.map { Int32($0) }
    }

    private func procName(_ pid: Int32) -> String? {
        var buf = Array<CChar>(repeating: 0, count: 256)
        let len = proc_name(pid, &buf, UInt32(buf.count))
        if len <= 0 { return nil }
        return String(cString: buf)
    }

    private func procPath(_ pid: Int32) -> String? {
        var buf = Array<CChar>(repeating: 0, count: Int(MAXPATHLEN))
        let len = proc_pidpath(pid, &buf, UInt32(buf.count))
        if len <= 0 { return nil }
        return String(cString: buf)
    }

    private func procTaskInfo(_ pid: Int32) -> proc_taskinfo? {
        var info = proc_taskinfo()
        let size = Int32(MemoryLayout<proc_taskinfo>.stride)
        let ret = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, size)
        guard ret == size else { return nil }
        return info
    }

    // MARK: - CPU sampling (actor-local state)

    private func updateAndGetIntervalSeconds(now: Date) -> Double {
        defer { lastCPUSampleAt = now }
        guard let lastCPUSampleAt else { return 0 }
        return max(0, now.timeIntervalSince(lastCPUSampleAt))
    }

    private func cpuPercentSingleCore(
        pid: Int32,
        totalCPUTimeNs: UInt64,
        intervalSeconds: Double,
        coreCount: Int
    ) -> Double? {
        let last = lastCPUTimeNsByPID[pid]
        lastCPUTimeNsByPID[pid] = totalCPUTimeNs
        guard let last else { return nil }

        let deltaNs = totalCPUTimeNs >= last ? (totalCPUTimeNs - last) : 0
        let intervalNs = intervalSeconds * 1_000_000_000.0
        guard intervalNs > 0 else { return nil }

        let pct = (Double(deltaNs) / intervalNs) * 100.0
        if pct.isNaN || pct.isInfinite || pct > Double(coreCount) * 1000.0 { return nil }
        return pct
    }
}

// MARK: - Helpers

