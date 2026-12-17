import Foundation
import Darwin
import CoreAudio
import CoreMediaIO

/// What the Mac is doing right now: playing audio, using the microphone, or using a camera.
///
/// Everything here is read-only and needs no permissions. CoreAudio lists the processes
/// doing audio IO (macOS 14.2+), and CoreMediaIO tells us whether a camera is in use.
/// On older systems we fall back to the default device's "is running" flag.
enum MediaUse {
    /// Processes currently playing audio. On macOS 13 a single placeholder pid (-1)
    /// means "the default output device is running".
    static func outputUsers() -> Set<pid_t> {
        if #available(macOS 14.2, *) {
            return processUsers(input: false)
        }
        return deviceRunning(kAudioHardwarePropertyDefaultOutputDevice) ? [-1] : []
    }

    /// Processes currently reading the microphone.
    static func inputUsers() -> Set<pid_t> {
        if #available(macOS 14.2, *) {
            return processUsers(input: true)
        }
        return deviceRunning(kAudioHardwarePropertyDefaultInputDevice) ? [-1] : []
    }

    /// True when any camera is in use by any app.
    static func cameraRunning() -> Bool {
        var address = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
                                                 mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                                 mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &address, 0, nil, &size) == noErr,
              size > 0 else { return false }
        var devices = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        guard CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &address, 0, nil, size, &size, &devices) == noErr else { return false }
        return devices.contains { cmioUInt($0, kCMIODevicePropertyDeviceIsRunningSomewhere) == 1 ||
                                  cmioUInt($0, kCMIODevicePropertyDeviceIsRunning) == 1 }
    }

    /// The executable path of a process, for telling which app a pid belongs to.
    static func path(of pid: pid_t) -> String? {
        guard pid > 0 else { return nil }
        var buf = [CChar](repeating: 0, count: 4096)
        let n = proc_pidpath(pid, &buf, UInt32(buf.count))
        return n > 0 ? String(cString: buf) : nil
    }

    /// Short names for a set of pids (for the log).
    static func names(_ pids: Set<pid_t>) -> String {
        pids.map { pid in path(of: pid).map { ($0 as NSString).lastPathComponent } ?? "pid \(pid)" }
            .sorted().joined(separator: ", ")
    }

    // MARK: CoreAudio

    /// Pids of processes doing the given kind of audio IO. Our own pid is left out:
    /// Kiko's reminder chime should never make her think music started.
    @available(macOS 14.2, *)
    private static func processUsers(input: Bool) -> Set<pid_t> {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr,
              size > 0 else { return [] }
        var objects = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &objects) == noErr else { return [] }

        let me = getpid()
        let selector = input ? kAudioProcessPropertyIsRunningInput : kAudioProcessPropertyIsRunningOutput
        var users = Set<pid_t>()
        for object in objects {
            var value: UInt32 = 0
            var valueSize = UInt32(MemoryLayout<UInt32>.size)
            var valueAddress = AudioObjectPropertyAddress(mSelector: selector,
                                                          mScope: kAudioObjectPropertyScopeGlobal,
                                                          mElement: kAudioObjectPropertyElementMain)
            guard AudioObjectGetPropertyData(object, &valueAddress, 0, nil, &valueSize, &value) == noErr,
                  value != 0 else { continue }
            var pid: pid_t = 0
            var pidSize = UInt32(MemoryLayout<pid_t>.size)
            var pidAddress = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyPID,
                                                        mScope: kAudioObjectPropertyScopeGlobal,
                                                        mElement: kAudioObjectPropertyElementMain)
            guard AudioObjectGetPropertyData(object, &pidAddress, 0, nil, &pidSize, &pid) == noErr,
                  pid > 0, pid != me else { continue }
            users.insert(pid)
        }
        return users
    }

    /// macOS 13 fallback: is the default output/input device doing IO?
    private static func deviceRunning(_ selector: AudioObjectPropertySelector) -> Bool {
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(mSelector: selector,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr,
              device != kAudioObjectUnknown else { return false }
        var running: UInt32 = 0
        var runningSize = UInt32(MemoryLayout<UInt32>.size)
        var runningAddress = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
                                                        mScope: kAudioObjectPropertyScopeGlobal,
                                                        mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(device, &runningAddress, 0, nil, &runningSize, &running) == noErr else { return false }
        return running != 0
    }

    // MARK: CoreMediaIO

    private static func cmioUInt(_ object: CMIOObjectID, _ selector: Int) -> UInt32? {
        var address = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(selector),
                                                 mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                                 mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        guard CMIOObjectHasProperty(object, &address) else { return nil }
        var value: UInt32 = 0
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(object, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &used, &value) == noErr else { return nil }
        return value
    }
}

/// What Kiko should do when the microphone or camera comes on.
enum CallBehavior: String, CaseIterable {
    case quiet, hide, off

    var title: String {
        switch self {
        case .quiet: return "Sit quietly 🤫"
        case .hide: return "Hide completely"
        case .off: return "Ignore calls"
        }
    }

    var hint: String {
        switch self {
        case .quiet: return "She stops playing and sits still until the call ends."
        case .hide: return "She disappears while the mic or camera is in use."
        case .off: return "She carries on as usual."
        }
    }
}
