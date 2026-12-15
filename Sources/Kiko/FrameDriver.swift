import AppKit
import QuartzCore

/// Drives Kiko's animation in step with the screen.
///
/// On macOS 14+ this uses the `CADisplayLink` vended by the pet's view, so it
/// follows the display the window is on (60 Hz, 120 Hz ProMotion, external
/// monitors) and suspends automatically when the view is off-screen.
/// macOS 13 falls back to a run-loop timer at the screen's refresh rate.
final class FrameDriver: NSObject {
    private var onFrame: ((CFTimeInterval) -> Void)?
    private var link: Any?
    private var timer: Timer?

    func start(for view: NSView, onFrame: @escaping (CFTimeInterval) -> Void) {
        stop()
        self.onFrame = onFrame

        if #available(macOS 14.0, *) {
            let link = view.displayLink(target: self, selector: #selector(step(_:)))
            link.add(to: .main, forMode: .common)
            self.link = link
        } else {
            let hz = max(60, view.window?.screen?.maximumFramesPerSecond ?? 60)
            let timer = Timer(timeInterval: 1.0 / Double(hz), repeats: true) { [weak self] _ in
                self?.onFrame?(CACurrentMediaTime())
            }
            timer.tolerance = 0
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
    }

    func stop() {
        if #available(macOS 14.0, *) {
            (link as? CADisplayLink)?.invalidate()
        }
        link = nil
        timer?.invalidate()
        timer = nil
        onFrame = nil
    }

    deinit { stop() }

    @available(macOS 14.0, *)
    @objc private func step(_ link: CADisplayLink) {
        // targetTimestamp is when this frame will actually be presented.
        onFrame?(link.targetTimestamp)
    }
}
