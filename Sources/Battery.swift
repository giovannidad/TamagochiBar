import Foundation
import IOKit.ps

/// Livello della batteria. Si aggiorna con le notifiche del sistema (nessun polling).
final class BatteryMonitor {
    var onChange: (() -> Void)?
    private var source: CFRunLoopSource?
    private(set) var percent: Int?        // nil se il Mac non ha batteria
    private(set) var charging = false
    private(set) var onAC = false

    func start() {
        guard source == nil else { return }
        read()
        let context = Unmanaged.passUnretained(self).toOpaque()
        let callback: IOPowerSourceCallbackType = { ctx in
            guard let ctx else { return }
            let monitor = Unmanaged<BatteryMonitor>.fromOpaque(ctx).takeUnretainedValue()
            monitor.read()
            monitor.onChange?()
        }
        guard let src = IOPSNotificationCreateRunLoopSource(callback, context)?.takeRetainedValue() else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        source = src
    }

    func stop() {
        if let src = source { CFRunLoopRemoveSource(CFRunLoopGetMain(), src, .commonModes) }
        source = nil
    }

    func read() {
        percent = nil
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            if let cur = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 {
                percent = min(100, cur * 100 / max)
            }
            charging = d[kIOPSIsChargingKey] as? Bool ?? false
            onAC = d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
        }
    }
}
