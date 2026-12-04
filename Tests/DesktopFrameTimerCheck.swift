import Foundation

@main
struct DesktopFrameTimerCheck {
    @MainActor
    static func main() {
        var frames = 0
        let timer = makeDesktopFrameTimer(interval: 0.01) {
            precondition(Thread.isMainThread)
            frames += 1
        }
        RunLoop.main.add(timer, forMode: .common)
        let deadline = Date().addingTimeInterval(2)
        while frames < 2 && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        precondition(frames >= 2, "The desktop frame timer did not repeat.")
        timer.invalidate()
        let framesAtStop = frames
        RunLoop.main.run(until: Date().addingTimeInterval(0.06))
        precondition(frames == framesAtStop, "The desktop frame timer did not stop.")
        print("Desktop frame timer repeats on the main thread and stops when invalidated.")
    }
}
