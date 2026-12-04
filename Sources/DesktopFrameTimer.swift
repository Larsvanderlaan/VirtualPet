import Foundation

// The desktop schedules this timer on RunLoop.main. A selector delivers each
// frame there synchronously without requiring Swift 5.9's assumeIsolated.
@MainActor
private final class DesktopFrameTimerTarget: NSObject {
    private let tick: @MainActor () -> Void

    init(tick: @escaping @MainActor () -> Void) {
        self.tick = tick
        super.init()
    }

    @objc func fire(_ timer: Timer) {
        tick()
    }
}

@MainActor
func makeDesktopFrameTimer(interval: TimeInterval, tick: @escaping @MainActor () -> Void) -> Timer {
    let target = DesktopFrameTimerTarget(tick: tick)
    return Timer(timeInterval: interval, target: target,
                 selector: #selector(DesktopFrameTimerTarget.fire(_:)), userInfo: nil, repeats: true)
}
