import Foundation
import IOKit.ps

/// The Mac's battery: whether it's charging, plugged in, and how full it is.
struct PowerState: Equatable {
    var hasBattery = false
    var charging = false
    var plugged = true
    var percent = 100

    /// Kiko's look for this power state.
    var look: Look {
        if charging { return .charged }
        if hasBattery && !plugged && percent <= 20 { return .low }
        return .normal
    }

    static func read() -> PowerState {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let list = IOPSCopyPowerSourcesList(info).takeRetainedValue() as NSArray
        for ps in list {
            guard let raw = IOPSGetPowerSourceDescription(info, ps as CFTypeRef)?.takeUnretainedValue() else { continue }
            let desc = raw as NSDictionary
            guard (desc["Type"] as? String) == "InternalBattery" else { continue }
            let cur = (desc["Current Capacity"] as? Int) ?? 100
            let max = (desc["Max Capacity"] as? Int) ?? 100
            return PowerState(hasBattery: true,
                              charging: (desc["Is Charging"] as? Bool) ?? false,
                              plugged: (desc["Power Source State"] as? String) == "AC Power",
                              percent: max > 0 ? cur * 100 / max : cur)
        }
        return PowerState()   // a desktop Mac: no battery
    }
}
