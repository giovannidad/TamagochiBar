import Foundation
import Darwin

/// Velocità di rete (download/upload) calcolata dai contatori delle interfacce en* (Wi-Fi/Ethernet).
/// Legge solo i contatori del kernel: costo trascurabile.
final class NetMonitor {
    private var last: [String: (rx: UInt32, tx: UInt32)] = [:]
    private var lastTime: Date?
    private(set) var down = 0.0   // byte/s
    private(set) var up = 0.0

    /// Da chiamare dopo una pausa, per non misurare il traffico accumulato nel frattempo.
    func reset() {
        last = [:]
        lastTime = nil
        down = 0
        up = 0
    }

    func sample() {
        var ifap: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifap) == 0, let first = ifap else { return }
        defer { freeifaddrs(ifap) }

        var now: [String: (rx: UInt32, tx: UInt32)] = [:]
        var p: UnsafeMutablePointer<ifaddrs>? = first
        while let node = p {
            let ifa = node.pointee
            p = ifa.ifa_next
            guard let addr = ifa.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK),
                  let data = ifa.ifa_data else { continue }
            let name = String(cString: ifa.ifa_name)
            guard name.hasPrefix("en") else { continue }
            let d = data.assumingMemoryBound(to: if_data.self).pointee
            now[name] = (d.ifi_ibytes, d.ifi_obytes)
        }

        let t = Date()
        if let lt = lastTime {
            let dt = t.timeIntervalSince(lt)
            if dt > 0 {
                var rx: UInt64 = 0, tx: UInt64 = 0
                for (name, v) in now {
                    // contatori a 32 bit: la sottrazione con wrap gestisce il giro completo
                    if let o = last[name] { rx += UInt64(v.rx &- o.rx); tx += UInt64(v.tx &- o.tx) }
                }
                down = Double(rx) / dt
                up = Double(tx) / dt
            }
        }
        last = now
        lastTime = t
    }

    static func format(_ bytesPerSecond: Double) -> String {
        if bytesPerSecond < 1_000 { return "\(Int(bytesPerSecond)) B/s" }
        if bytesPerSecond < 1_000_000 { return String(format: "%.0f KB/s", bytesPerSecond / 1_000) }
        if bytesPerSecond < 1_000_000_000 { return String(format: "%.1f MB/s", bytesPerSecond / 1_000_000) }
        return String(format: "%.1f GB/s", bytesPerSecond / 1_000_000_000)
    }
}
