import AppKit
import CoreGraphics

enum FetchRound {
    case chasing(returnTo: CGFloat, facing: CGFloat)
    case reaching(returnTo: CGFloat, began: Double)
    case lifting(returnTo: CGFloat, began: Double)
    case turning(returnTo: CGFloat, began: Double)
    case returning
}

struct WindowLedge {
    let id: UInt32
    let left: CGFloat
    let right: CGFloat
    let height: CGFloat

    func hold(_ x: CGFloat) -> CGFloat { min(right, max(left, x)) }

    static func geometry(id: UInt32, bounds: CGRect, desktopTop: CGFloat, visible: CGRect) -> WindowLedge? {
        let height = desktopTop - bounds.minY
        let left = max(visible.minX + 60, bounds.minX + 42)
        let right = min(visible.maxX - 60, bounds.maxX - 42)
        guard bounds.height >= 120, right - left >= 85,
              height >= visible.minY + 72, height <= visible.maxY - 94 else { return nil }
        return WindowLedge(id: id, left: left, right: right, height: height)
    }

    @MainActor static func visible(on screen: NSScreen) -> [WindowLedge] {
        let primary = NSScreen.screens.first { screen in
            (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == CGMainDisplayID()
        }
        guard let primary, let items = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                                  kCGNullWindowID) as? [[String: Any]] else { return [] }
        return items.compactMap { item in
            guard (item[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let owner = item[kCGWindowOwnerPID as String] as? NSNumber,
                  owner.int32Value != ProcessInfo.processInfo.processIdentifier,
                  (item[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 0 >= 0.8,
                  let id = (item[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                  let raw = item[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: raw as CFDictionary) else { return nil }
            return geometry(id: id, bounds: bounds, desktopTop: primary.frame.maxY, visible: screen.visibleFrame)
        }
    }
}

@MainActor
final class TennisBall {
    let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 18, height: 18),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    private var start = CGFloat.zero
    private var end = CGFloat.zero
    private var began: Double?
    private var staysOnGround = false
    private var dropHeight: CGFloat?
    private var groundHeight: CGFloat = 9
    var flying: Bool { began != nil }

    init() {
        window.contentView = BallCanvas(frame: NSRect(x: 0, y: 0, width: 18, height: 18))
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hidesOnDeactivate = false
        window.hasShadow = false
        window.level = .floating
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenNone, .ignoresCycle]
    }

    func mark(at x: CGFloat, floor: CGFloat) {
        (window.contentView as? BallCanvas)?.toyScale = nil
        window.alphaValue = 0.55
        place(x: x, y: floor + 9)
    }

    func toss(from start: CGFloat, to end: CGFloat, at time: Double, staysOnGround: Bool = false,
              groundScale: CGFloat? = nil) {
        self.start = start
        self.end = end
        self.staysOnGround = staysOnGround
        groundHeight = groundScale.map { DogToy.tennisBall.groundHeight * $0 } ?? 9
        (window.contentView as? BallCanvas)?.toyScale = groundScale
        dropHeight = nil
        began = time
        window.alphaValue = 1
    }

    func drop(from start: CGFloat, height: CGFloat, to end: CGFloat, at time: Double) {
        toss(from: start, to: end, at: time, staysOnGround: true)
        dropHeight = max(9, height)
    }

    func step(at time: Double, floor: CGFloat) {
        guard let began else { return }
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let duration = dropHeight == nil ? 0.82 : 0.75
        let progress = reduced && staysOnGround ? 1 : min(1, max(0, (time - began) / duration))
        if progress == 1 {
            if staysOnGround {
                self.began = nil
                place(x: end, y: floor + groundHeight)
            } else {
                clear()
            }
            return
        }
        if reduced { return }
        if let dropHeight {
            let fall = min(1, progress / 0.45)
            let bounce = max(0, (progress - 0.45) / 0.55)
            let y = floor + 9 + (dropHeight - 9) * (1 - fall * fall) + 10 * sin(.pi * bounce)
            let travel = progress < 0.45 ? 0.12 * fall : 0.12 + 0.88 * bounce * (2 - bounce)
            let x = start + (end - start) * travel
            place(x: x, y: y)
        } else {
            let x = start + (end - start) * progress
            let y = floor + 17 + CGFloat(sin(.pi * progress)) * 87 - (staysOnGround ? (17 - groundHeight) * progress : 0)
            place(x: x, y: y)
        }
    }

    private func place(x: CGFloat, y: CGFloat) {
        window.setFrameOrigin(NSPoint(x: x - 9, y: y - 9))
        if !window.isVisible { window.orderFrontRegardless() }
    }

    func clear() {
        began = nil
        staysOnGround = false
        dropHeight = nil
        window.orderOut(nil)
    }
}

private final class BallCanvas: NSView {
    var toyScale: CGFloat? { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        if let toyScale, let context = NSGraphicsContext.current?.cgContext {
            DogToy.tennisBall.draw(in: context, at: CGPoint(x: bounds.midX, y: bounds.midY), scale: toyScale)
            return
        }
        let circle = NSBezierPath(ovalIn: bounds.insetBy(dx: 2, dy: 2))
        NSColor(srgbRed: 0.74, green: 0.85, blue: 0.33, alpha: 1).setFill()
        circle.fill()
        NSColor(srgbRed: 0.24, green: 0.29, blue: 0.14, alpha: 1).setStroke()
        circle.lineWidth = 1.4
        circle.stroke()
        NSColor(srgbRed: 0.99, green: 0.97, blue: 0.86, alpha: 1).setStroke()
        let seam = NSBezierPath()
        seam.move(to: CGPoint(x: 6, y: 15))
        seam.curve(to: CGPoint(x: 13, y: 4), controlPoint1: CGPoint(x: 5, y: 10), controlPoint2: CGPoint(x: 12, y: 9))
        seam.lineWidth = 1.5
        seam.stroke()
    }
}
