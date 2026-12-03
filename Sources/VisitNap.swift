import AppKit

struct VisitNap {
    enum Phase {
        case settling, asleep(until: Double), nudge(until: Double), waking(until: Double), leaving
    }

    let homeRest: DogRest
    let guestRest: DogRest
    let homeX: CGFloat
    let guestX: CGFloat
    let homeRise: CGFloat
    let guestRise: CGFloat
    let facing: CGFloat
    let bedX: CGFloat
    let bedWidth: CGFloat
    let earlyWakeAt: Double?
    let homeWakesFirst: Bool
    var phase = Phase.settling

    init(home: (Breed, Int, CGFloat), guest: (Breed, Int, CGFloat), visible: CGRect,
         playfulWake: Bool, homeWakesFirst: Bool, earlyWakeAt: Double? = nil) {
        let direction: CGFloat = home.2 <= guest.2 ? 1 : -1
        self.facing = direction
        self.homeWakesFirst = homeWakesFirst
        self.earlyWakeAt = playfulWake ? earlyWakeAt ?? Double.random(in: 15...19) : nil
        let host = Self.sleepingDog(home.0, stage: home.1)
        let visitor = Self.sleepingDog(guest.0, stage: guest.1)
        homeRest = DogRest(pose: host.pose)
        guestRest = DogRest(pose: visitor.pose)
        // Both dogs face the middle. Their illustrated silhouettes determine how closely they fit.
        let gap = host.nose + visitor.nose - 3
        let homeBehind = host.back + host.nose >= visitor.back + visitor.nose
        homeRise = homeBehind ? 12 : 9
        guestRise = homeBehind ? 9 : 12
        let width = gap + host.back + visitor.back + 43
        bedWidth = width
        let middle = (home.2 + guest.2) / 2
        bedX = min(visible.maxX - width / 2 - 4, max(visible.minX + width / 2 + 4, middle))
        let centerOfDogs = bedX + direction * (host.back - visitor.back) / 2
        homeX = centerOfDogs - direction * gap / 2
        guestX = centerOfDogs + direction * gap / 2
    }

    private static func sleepingDog(_ breed: Breed, stage: Int) ->
        (pose: DogSleepPose, back: CGFloat, nose: CGFloat) {
        let sprites = DogSprites.forPet(breed, stage: stage)
        let choices = DogSleepPose.weights(for: breed).sorted { $0.weight > $1.weight }.map(\.pose)
        let preferred = choices.first == .tightCurl ? DogSleepPose.tightCurl : .chinOnPaws
        var pose = DogSleepPose.looseCurl
        var silhouette = sprites?.silhouette(for: .sleep)
        for candidate in [preferred] + choices where candidate != .bellyUp {
            if let art = sprites?.sleepArt(candidate)?.silhouette {
                pose = candidate
                silhouette = art
                break
            }
        }
        let bounds = silhouette?.bounds ?? CGRect(x: 20, y: 0, width: 150, height: 192)
        let growth = PuppyArt.spriteGrowth(for: breed, stage: stage)
        return (pose, max(12, (96 - bounds.minX) * growth / 2),
                max(13, (bounds.maxX - 96) * growth / 2))
    }

    static func rise(at x: CGFloat, toward pillow: (x: CGFloat, rise: CGFloat)) -> CGFloat {
        let progress = min(1, max(0, (42 - abs(x - pillow.x)) / 27))
        return pillow.rise * progress * progress * (3 - 2 * progress)
    }
}

@MainActor
final class VisitBed {
    private let back: NSPanel
    private let front: NSPanel
    private var color = DecorColor.sage

    init() {
        back = Self.panel(front: false)
        front = Self.panel(front: true)
    }

    private static func panel(front: Bool) -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.contentView = VisitBedCanvas(front: front)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenNone, .ignoresCycle]
        return panel
    }

    func show(_ nap: VisitNap, floor: CGFloat, color: DecorColor, behind home: NSPanel, and guest: NSPanel) {
        let frame = CGRect(x: nap.bedX - nap.bedWidth / 2, y: floor, width: nap.bedWidth, height: 54).integral
        for panel in [back, front] {
            if panel.frame != frame { panel.setFrame(frame, display: true) }
            if self.color != color { (panel.contentView as? VisitBedCanvas)?.fabric = color.fabric }
        }
        self.color = color
        if !back.isVisible {
            let rear = nap.homeRise > nap.guestRise ? home : guest
            let near = rear === home ? guest : home
            back.order(.below, relativeTo: rear.windowNumber)
            near.order(.above, relativeTo: rear.windowNumber)
            front.order(.above, relativeTo: near.windowNumber)
        }
    }

    func clear() {
        if back.isVisible { back.orderOut(nil) }
        if front.isVisible { front.orderOut(nil) }
    }
}

final class VisitBedCanvas: NSView {
    let front: Bool
    var fabric = DecorColor.sage.fabric { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }

    init(front: Bool) {
        self.front = front
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: CGRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        let width = bounds.width
        func color(_ hex: UInt32) -> CGColor {
            CGColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                    blue: CGFloat(hex & 255) / 255, alpha: 1)
        }
        func oval(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat, fill: UInt32) {
            c.setFillColor(color(fill))
            c.fillEllipse(in: CGRect(x: x, y: y, width: width, height: height))
        }
        func cushion(y: CGFloat, inset: CGFloat, height: CGFloat, fill: UInt32) {
            let rect = CGRect(x: inset, y: y, width: width - 2 * inset, height: height)
            let path = CGPath(roundedRect: rect, cornerWidth: height / 2, cornerHeight: height / 2, transform: nil)
            c.addPath(path)
            c.setFillColor(color(fill))
            c.setStrokeColor(color(fabric.trim))
            c.setLineWidth(1.5)
            c.drawPath(using: .fillStroke)
        }
        if front {
            c.setFillColor(color(fabric.shade))
            c.setStrokeColor(color(fabric.trim))
            c.setLineWidth(1.5)
            c.move(to: CGPoint(x: 5, y: 39))
            c.addQuadCurve(to: CGPoint(x: width - 5, y: 39), control: CGPoint(x: width / 2, y: 50))
            c.addQuadCurve(to: CGPoint(x: width - 16, y: 47), control: CGPoint(x: width - 6, y: 45))
            c.addQuadCurve(to: CGPoint(x: 16, y: 47), control: CGPoint(x: width / 2, y: 57))
            c.addQuadCurve(to: CGPoint(x: 5, y: 39), control: CGPoint(x: 6, y: 45))
            c.closePath()
            c.drawPath(using: .fillStroke)
            c.setStrokeColor(color(fabric.mid))
            c.setLineWidth(1)
            c.setLineDash(phase: 0, lengths: [3, 3])
            c.move(to: CGPoint(x: 17, y: 45))
            c.addQuadCurve(to: CGPoint(x: width - 17, y: 45), control: CGPoint(x: width / 2, y: 55))
            c.strokePath()
        } else {
            c.saveGState()
            c.setAlpha(0.20)
            oval(x: 3, y: 43, width: width - 6, height: 10, fill: fabric.trim)
            c.restoreGState()
            cushion(y: 15, inset: 4, height: 33, fill: fabric.mid)
            cushion(y: 22, inset: 10, height: 23, fill: fabric.light)
            c.saveGState()
            c.setAlpha(0.36)
            for fraction in [0.22, 0.5, 0.78] {
                oval(x: width * fraction - 2, y: 35, width: 4, height: 2, fill: fabric.shade)
            }
            c.restoreGState()
        }
    }
}
