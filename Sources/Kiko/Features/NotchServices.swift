//  NotchServices.swift — Kiko
//
//  Live data for the notch: the real notch size, Now Playing, Bluetooth and
//  network events, and your next calendar event.
//
//  Contains code adapted from GPL-3.0 projects (see THIRD_PARTY_NOTICES):
//  - boring.notch (TheBoredTeam): NowPlayingController's MediaRemoteAdapter
//    stream handling and JSON-lines reading; CalendarManager's event fetching.
//  - DynamicNotch (jackson-storm): NSScreen.notchSize; Bluetooth/Wi-Fi event ideas.

import AppKit
import EventKit
import IOBluetooth
import Network

// MARK: - The real notch

extension NSScreen {
    /// The hardware notch's size, or nil on screens without one. (Adapted from DynamicNotch.)
    var notchSize: CGSize? {
        guard let left = auxiliaryTopLeftArea, let right = auxiliaryTopRightArea else { return nil }
        let w = frame.width - (left.width + right.width)
        guard w > 0 else { return nil }
        return CGSize(width: w, height: left.height)
    }

    var hasNotch: Bool { safeAreaInsets.top > 0 }

    /// The screen Kiko's always-on notch lives on: the built-in screen with a notch if there is one.
    static var kikoNotchScreen: NSScreen? {
        screens.first(where: { $0.hasNotch }) ?? main ?? screens.first
    }
}

// MARK: - Now Playing

/// What's playing anywhere on the Mac (Music, Spotify, browsers…), read through
/// MediaRemoteAdapter, which still works on macOS 15.4+ where the private
/// MediaRemote framework no longer talks to ordinary apps. (Adapted from boring.notch.)
final class NowPlaying {
    struct Track: Equatable {
        var title = ""
        var artist = ""
        var album = ""
        var duration: Double = 0
        var elapsed: Double = 0
        var rate: Double = 1
        var playing = false
        var artwork: NSImage?
        var bundleID = ""
        var updatedAt = Date()

        /// Where the song is now, moving on from the last update while it plays.
        var position: Double {
            guard playing else { return elapsed }
            return min(duration > 0 ? duration : .infinity, elapsed + rate * Date().timeIntervalSince(updatedAt))
        }
        var hasSong: Bool { !title.isEmpty }

        static func == (a: Track, b: Track) -> Bool {
            a.title == b.title && a.artist == b.artist && a.playing == b.playing
                && a.duration == b.duration && abs(a.elapsed - b.elapsed) < 0.5 && a.bundleID == b.bundleID
                && (a.artwork == nil) == (b.artwork == nil)
        }
    }

    private(set) var track = Track()
    /// Called on the main thread whenever the track or play state changes.
    var onChange: ((Track) -> Void)?
    /// True when the adapter is bundled and running (inside Kiko.app).
    private(set) var available = false

    private var process: Process?
    private var reader: JSONLinesReader?

    private let sendCommand: (@convention(c) (Int, AnyObject?) -> Void)?
    private let setElapsed: (@convention(c) (Double) -> Void)?

    init() {
        if let bundle = CFBundleCreate(kCFAllocatorDefault,
                                       NSURL(fileURLWithPath: "/System/Library/PrivateFrameworks/MediaRemote.framework")),
           let send = CFBundleGetFunctionPointerForName(bundle, "MRMediaRemoteSendCommand" as CFString),
           let seek = CFBundleGetFunctionPointerForName(bundle, "MRMediaRemoteSetElapsedTime" as CFString) {
            sendCommand = unsafeBitCast(send, to: (@convention(c) (Int, AnyObject?) -> Void).self)
            setElapsed = unsafeBitCast(seek, to: (@convention(c) (Double) -> Void).self)
        } else {
            sendCommand = nil
            setElapsed = nil
        }
    }

    deinit { stop() }

    // MARK: diagnostics (~/.kiko/nowplaying.log)

    private static let logURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".kiko/nowplaying.log")
    private var loggedUpdates = 0
    private var loggedBadLines = 0

    /// Off unless turned on with `defaults write np.shreejan.kiko kiko.debugLog -bool true`.
    static func log(_ line: String) {
        guard UserDefaults.standard.bool(forKey: "kiko.debugLog") else { return }
        let stamp = ISO8601DateFormatter().string(from: Date())
        let text = "[\(stamp)] \(line)\n"
        try? FileManager.default.createDirectory(at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let h = try? FileHandle(forWritingTo: logURL) {
            h.seekToEndOfFile()
            h.write(text.data(using: .utf8) ?? Data())
            try? h.close()
        } else {
            try? text.data(using: .utf8)?.write(to: logURL)
        }
    }

    /// One line for the test lab: is the helper running, and what did it last report?
    var statusLine: String {
        if !available { return "Now Playing helper isn't running (see ~/.kiko/nowplaying.log)" }
        if !track.hasSong { return "Now Playing helper is running, but nothing is playing" }
        return "\(track.playing ? "▶︎" : "⏸") \(track.title) — \(track.artist) [\(track.bundleID)]"
    }

    func start() {
        guard process == nil else { return }
        try? FileManager.default.removeItem(at: Self.logURL)
        Self.log("starting; macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
        guard let script = Bundle.main.url(forResource: "mediaremote-adapter", withExtension: "pl") else {
            Self.log("mediaremote-adapter.pl not found in \(Bundle.main.bundlePath)"); return
        }
        guard let frameworks = Bundle.main.privateFrameworksPath else {
            Self.log("no Frameworks folder in \(Bundle.main.bundlePath)"); return
        }
        let framework = frameworks + "/MediaRemoteAdapter.framework"
        guard FileManager.default.fileExists(atPath: framework) else {
            Self.log("framework missing at \(framework)"); return
        }

        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = [script.path, framework, "stream"]
        let handler = JSONLinesReader()
        p.standardOutput = handler.pipe
        let errPipe = Pipe()
        p.standardError = errPipe
        errPipe.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil; return }
            NowPlaying.log("helper error: " + (String(data: d, encoding: .utf8) ?? "?").trimmingCharacters(in: .whitespacesAndNewlines))
        }
        p.terminationHandler = { proc in
            NowPlaying.log("helper exited with status \(proc.terminationStatus)")
            DispatchQueue.main.async { [weak self] in self?.available = false; self?.process = nil }
        }
        Self.log("launching: /usr/bin/perl \(script.path) \(framework) stream")
        do {
            try p.run()
        } catch {
            NSLog("Kiko: Now Playing helper failed to start: \(error.localizedDescription)")
            return
        }
        process = p
        reader = handler
        available = true
        handler.onBadLine = { [weak self] line in
            guard let self = self, self.loggedBadLines < 5 else { return }
            self.loggedBadLines += 1
            NowPlaying.log("couldn't read line: " + String(line.prefix(300)))
        }
        handler.start(NowPlayingUpdate.self) { [weak self] update in self?.apply(update) }
    }

    func stop() {
        if let p = process, p.isRunning { p.terminate() }
        process = nil
        reader?.close()
        reader = nil
        available = false
    }

    // Commands (MediaRemote command numbers: 2 toggle, 4 next, 5 previous).
    func togglePlay() { sendCommand?(2, nil) }
    func next() { sendCommand?(4, nil) }
    func previous() { sendCommand?(5, nil) }
    func seek(to seconds: Double) { setElapsed?(seconds) }

    private func apply(_ update: NowPlayingUpdate) {
        let p = update.payload
        let diff = update.diff ?? false
        var t = Track()
        t.title = p.title ?? (diff ? track.title : "")
        t.artist = p.artist ?? (diff ? track.artist : "")
        t.album = p.album ?? (diff ? track.album : "")
        t.duration = p.duration ?? (diff ? track.duration : 0)
        if let e = p.elapsedTime { t.elapsed = e } else { t.elapsed = diff ? track.position : 0 }
        t.rate = p.playbackRate ?? (diff ? track.rate : 1)
        t.playing = p.playing ?? (diff ? track.playing : false)
        t.bundleID = p.parentApplicationBundleIdentifier ?? p.bundleIdentifier ?? (diff ? track.bundleID : "")
        if let art = p.artworkData,
           let data = Data(base64Encoded: art.trimmingCharacters(in: .whitespacesAndNewlines)) {
            t.artwork = NSImage(data: data)
        } else {
            t.artwork = diff ? track.artwork : nil
        }
        if let s = p.timestamp, let d = ISO8601DateFormatter().date(from: s) { t.updatedAt = d } else { t.updatedAt = Date() }
        let changed = t != track
        track = t
        if loggedUpdates < 8 {
            loggedUpdates += 1
            Self.log("update: playing=\(t.playing) title=\"\(t.title)\" artist=\"\(t.artist)\" app=\(t.bundleID) diff=\(diff)")
        }
        if changed { onChange?(t) }
    }
}

private struct NowPlayingUpdate: Codable {
    let payload: NowPlayingPayload
    let diff: Bool?
}

private struct NowPlayingPayload: Codable {
    let title: String?
    let artist: String?
    let album: String?
    let duration: Double?
    let elapsedTime: Double?
    let artworkData: String?
    let timestamp: String?
    let playbackRate: Double?
    let playing: Bool?
    let parentApplicationBundleIdentifier: String?
    let bundleIdentifier: String?
}

/// Reads newline-separated JSON from a pipe on a background queue and hands each
/// decoded line to the main thread. (Simplified from boring.notch's JSONLinesPipeHandler.)
final class JSONLinesReader {
    let pipe = Pipe()
    private var buffer = Data()
    var onBadLine: ((String) -> Void)?

    func start<T: Decodable>(_ type: T.Type, onLine: @escaping (T) -> Void) {
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil; return }
            self?.consume(data, type, onLine)
        }
    }

    private func consume<T: Decodable>(_ data: Data, _ type: T.Type, _ onLine: @escaping (T) -> Void) {
        buffer.append(data)
        while let nl = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<nl]
            buffer.removeSubrange(buffer.startIndex...nl)
            guard !line.isEmpty else { continue }
            guard let obj = try? JSONDecoder().decode(T.self, from: Data(line)) else {
                let text = String(data: Data(line), encoding: .utf8) ?? ""
                DispatchQueue.main.async { [weak self] in self?.onBadLine?(text) }
                continue
            }
            DispatchQueue.main.async { onLine(obj) }
        }
    }

    func close() {
        pipe.fileHandleForReading.readabilityHandler = nil
        try? pipe.fileHandleForReading.close()
        try? pipe.fileHandleForWriting.close()
    }
}

// MARK: - Bluetooth and network

/// Tells Kiko when headphones and other Bluetooth devices connect or disconnect,
/// and when the internet drops or comes back.
final class SystemEvents: NSObject {
    enum Event {
        case bluetoothConnected(name: String, isHeadphones: Bool)
        case bluetoothDisconnected(name: String, isHeadphones: Bool)
        case offline
        case online
    }

    var onEvent: ((Event) -> Void)?

    private var connectNote: IOBluetoothUserNotification?
    private var disconnectNotes: [IOBluetoothUserNotification] = []
    private let monitor = NWPathMonitor()
    private var wasOnline: Bool?
    private var startedAt = Date()

    private var networkOn = false

    /// Bluetooth greetings. Registering asks macOS for Bluetooth permission, so it's opt-in.
    func setBluetooth(_ on: Bool) {
        if on, connectNote == nil {
            startedAt = Date()
            connectNote = IOBluetoothDevice.register(forConnectNotifications: self,
                                                     selector: #selector(deviceConnected(_:device:)))
        } else if !on, let n = connectNote {
            n.unregister()
            connectNote = nil
            disconnectNotes.forEach { $0.unregister() }
            disconnectNotes.removeAll()
        }
    }

    /// Internet dropped / back. (A monitor can't be restarted once cancelled, so it just stays on.)
    func setNetwork(_ on: Bool) {
        networkOn = on
        guard on, monitor.pathUpdateHandler == nil else { return }
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            DispatchQueue.main.async {
                guard let self = self else { return }
                defer { self.wasOnline = online }
                guard self.networkOn, let was = self.wasOnline, was != online else { return }
                self.onEvent?(online ? .online : .offline)
            }
        }
        monitor.start(queue: DispatchQueue(label: "kiko.network"))
    }

    func stop() {
        setBluetooth(false)
        networkOn = false
        monitor.cancel()
    }

    @objc private func deviceConnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        if let n = device.register(forDisconnectNotification: self, selector: #selector(deviceDisconnected(_:device:))) {
            disconnectNotes.append(n)
        }
        // Already-connected devices report in at launch; only greet new ones.
        guard Date().timeIntervalSince(startedAt) > 5 else { return }
        onEvent?(.bluetoothConnected(name: device.name ?? "Bluetooth device", isHeadphones: Self.isHeadphones(device)))
    }

    @objc private func deviceDisconnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        note.unregister()
        disconnectNotes.removeAll { $0 === note }
        onEvent?(.bluetoothDisconnected(name: device.name ?? "Bluetooth device", isHeadphones: Self.isHeadphones(device)))
    }

    private static func isHeadphones(_ d: IOBluetoothDevice) -> Bool {
        // Audio/video major class (0x04); also go by name for AirPods and friends.
        if d.deviceClassMajor == 0x04 { return true }
        let n = (d.name ?? "").lowercased()
        return ["airpods", "beats", "headphone", "buds", "earbud", "wh-", "wf-"].contains { n.contains($0) }
    }
}

// MARK: - Calendar

/// Your next event today, for the notch. Asks for calendar access only when you turn
/// it on in Settings. (Event fetching adapted from boring.notch's CalendarManager.)
final class KikoCalendar {
    struct Event: Equatable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let color: NSColor
    }

    private let store = EKEventStore()
    private(set) var next: Event?
    private var observer: NSObjectProtocol?
    var onChange: ((Event?) -> Void)?

    static var authorized: Bool {
        let s = EKEventStore.authorizationStatus(for: .event)
        if #available(macOS 14.0, *) { return s == .fullAccess }
        return s == .authorized
    }

    func requestAccess(_ done: @escaping (Bool) -> Void) {
        let finish: (Bool) -> Void = { ok in DispatchQueue.main.async { done(ok) } }
        if #available(macOS 14.0, *) {
            store.requestFullAccessToEvents { ok, _ in finish(ok) }
        } else {
            store.requestAccess(to: .event) { ok, _ in finish(ok) }
        }
    }

    func start() {
        guard observer == nil else { refresh(); return }
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            self?.refresh()
        }
        refresh()
    }

    func stop() {
        if let o = observer { NotificationCenter.default.removeObserver(o) }
        observer = nil
        next = nil
    }

    /// Looks for the next timed event in the coming 12 hours.
    func refresh() {
        guard Self.authorized else { setNext(nil); return }
        let now = Date()
        let predicate = store.predicateForEvents(withStart: now.addingTimeInterval(-60),
                                                 end: now.addingTimeInterval(12 * 3600), calendars: nil)
        let e = store.events(matching: predicate)
            .filter { !$0.isAllDay && $0.endDate > now && $0.status != .canceled }
            .sorted { $0.startDate < $1.startDate }
            .first
        setNext(e.map {
            Event(id: $0.eventIdentifier ?? UUID().uuidString, title: $0.title ?? "Event",
                  start: $0.startDate, end: $0.endDate, color: $0.calendar.color ?? .systemOrange)
        })
    }

    private func setNext(_ e: Event?) {
        guard e != next else { return }
        next = e
        onChange?(e)
    }
}
