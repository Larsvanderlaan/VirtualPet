import AppKit

enum DogToy: String, CaseIterable, Identifiable {
    case tennisBall, rope, plush

    var id: String { rawValue }

    var label: String {
        switch self {
        case .tennisBall: return "Tennis ball"
        case .rope: return "Knotted rope"
        case .plush: return "Plush squirrel"
        }
    }

    var icon: String {
        switch self {
        case .tennisBall: return "tennisball"
        case .rope: return "link"
        case .plush: return "pawprint"
        }
    }

    var groundHeight: CGFloat {
        switch self {
        case .tennisBall: return 7
        case .rope: return 5
        case .plush: return 8
        }
    }

    func affinity(for pet: Pet) -> Double {
        let breed = pet.breed.temperament
        let personality = breed.applying(to: pet.startingTraits ?? pet.traits)
        let score: Double
        switch self {
        case .tennisBall:
            score = 0.21 + 0.56 * personality.playful + 0.16 * (breed.retrieving - 1)
                + 0.12 * (breed.chasing - 1)
        case .rope:
            score = 0.09 + 0.45 * personality.playful + 0.42 * personality.social
        case .plush:
            score = 0.08 + 0.48 * personality.curious + 0.41 * (1 - personality.playful)
                + 0.23 * (breed.chasing - 1)
        }
        return min(1, max(0, score))
    }

    func draw(in context: CGContext, at center: CGPoint, scale: CGFloat, angle: CGFloat = 0) {
        context.saveGState()
        context.translateBy(x: center.x, y: center.y)
        context.scaleBy(x: scale, y: scale)
        context.rotate(by: angle)
        context.setLineCap(.round)
        context.setLineJoin(.round)

        func oval(_ rect: CGRect, fill: UInt32, outline: UInt32? = nil) {
            context.setFillColor(PuppyArt.color(fill))
            context.fillEllipse(in: rect)
            if let outline {
                context.setStrokeColor(PuppyArt.color(outline))
                context.setLineWidth(1)
                context.strokeEllipse(in: rect)
            }
        }

        func line(_ start: CGPoint, _ end: CGPoint, color: UInt32, width: CGFloat) {
            context.setStrokeColor(PuppyArt.color(color))
            context.setLineWidth(width)
            context.move(to: start)
            context.addLine(to: end)
            context.strokePath()
        }

        switch self {
        case .tennisBall:
            oval(CGRect(x: -6.5, y: -6.5, width: 13, height: 13), fill: 0xBFD954, outline: 0x454D25)
            context.setStrokeColor(PuppyArt.color(0xFAF8DE))
            context.setLineWidth(1.2)
            context.move(to: CGPoint(x: -2.5, y: -5.7))
            context.addQuadCurve(to: CGPoint(x: 3.7, y: 4.8), control: CGPoint(x: -0.8, y: 2.8))
            context.strokePath()
        case .rope:
            line(CGPoint(x: -10, y: -1), CGPoint(x: 10, y: 1), color: 0x3C3D66, width: 6)
            line(CGPoint(x: -10, y: -1), CGPoint(x: 10, y: 1), color: 0x837DBA, width: 4.4)
            for x: CGFloat in [-5, -1, 3, 7] {
                line(CGPoint(x: x - 1, y: 1.5 + x / 10), CGPoint(x: x + 1, y: -1.5 + x / 10),
                     color: 0xCBC1E9, width: 0.9)
            }
            oval(CGRect(x: -12, y: -4.6, width: 7.5, height: 7), fill: 0xA499D0, outline: 0x3C3D66)
            oval(CGRect(x: 5.5, y: -2.6, width: 7.5, height: 7.2), fill: 0xA499D0, outline: 0x3C3D66)
        case .plush:
            let outline: UInt32 = 0x754C3E
            oval(CGRect(x: -13, y: -5, width: 12, height: 12), fill: 0xD89875, outline: outline)
            oval(CGRect(x: -7, y: -7, width: 16, height: 10.5), fill: 0xDFAB8E, outline: outline)
            oval(CGRect(x: 5, y: 1.4, width: 4, height: 6), fill: 0xDBA082, outline: outline)
            oval(CGRect(x: 3, y: -3.5, width: 9, height: 9), fill: 0xEDB99B, outline: outline)
            oval(CGRect(x: 8.2, y: 1.2, width: 1.5, height: 1.5), fill: outline)
            oval(CGRect(x: 10.8, y: -0.7, width: 2.4, height: 1.8), fill: outline)
            for x: CGFloat in [-3, 0] {
                line(CGPoint(x: x, y: -5), CGPoint(x: x + 0.8, y: -3.8), color: outline, width: 0.65)
            }
        }
        context.restoreGState()
    }
}

extension Pet {
    var favoriteToy: DogToy {
        DogToy.allCases.max { $0.affinity(for: self) < $1.affinity(for: self) } ?? .tennisBall
    }
}

enum ToyOfferStatus {
    case offered, playing, leftForLater
}

struct ToyInterest {
    private(set) var nextCheck: Double
    private var encounters = 0
    var isNewOffer: Bool { encounters == 0 }

    init(offeredAt time: Double, delay: Double = 1.1) { nextCheck = time + delay }

    mutating func investigate(at time: Double, affinity: Double, roll: Double = .random(in: 0..<1),
                              jitter: Double = .random(in: 0...1)) -> Bool {
        guard time >= nextCheck else { return false }
        let firstOffer = isNewOffer
        let chance = firstOffer ? 0.70 + 0.27 * affinity : (0.15 + 0.68 * affinity) / Double(encounters)
        let interested = roll < chance
        encounters += 1
        if firstOffer && !interested {
            nextCheck = time + (18 + 14 * jitter) * (1.10 - 0.36 * affinity)
        } else {
            deferUntil(at: time, affinity: affinity, jitter: jitter)
        }
        return interested
    }

    mutating func deferUntil(at time: Double, affinity: Double, jitter: Double = .random(in: 0...1)) {
        let boredom = Double(min(encounters, 5)) * 14
        nextCheck = time + (65 + 38 * jitter + boredom) * (1.10 - 0.36 * affinity)
    }
}

struct ToyGesture {
    let dip: CGFloat
    let shake: CGFloat
    let held: Bool
    let opensMouth: Bool

    init(dip: CGFloat = 0, shake: CGFloat = 0, held: Bool = false, opensMouth: Bool = false) {
        self.dip = dip
        self.shake = shake.rounded()
        self.held = held
        self.opensMouth = opensMouth
    }

    static func ease(_ amount: Double) -> CGFloat {
        let t = min(1, max(0, amount))
        return CGFloat(t * t * (3 - 2 * t))
    }
}

struct ToyMouthLayout {
    let standing: CGPoint
    let lowered: CGPoint
    let artScale: CGFloat
    let growth: CGFloat
    let heightGrowth: CGFloat

    var scale: CGFloat { min(1.20, max(0.70, artScale * growth)) }

    func contactHeight(for toy: DogToy) -> CGFloat { toy.groundHeight * scale }

    func mouthRow(for toy: DogToy) -> CGFloat {
        // Use the same standing baseline and paw line as PuppyArt.drawDog.
        (2 * (89 - (contactHeight(for: toy) / artScale - 7) / heightGrowth)).rounded()
    }

    func grip(for toy: DogToy, gesture: ToyGesture) -> CGPoint {
        let dip = (gesture.dip * 16).rounded() / 16
        let x = standing.x + (lowered.x - standing.x) * dip + gesture.shake
        let y = standing.y + (mouthRow(for: toy) - standing.y) * dip
        return CGPoint(x: x / 2 - 48, y: 96 - y / 2)
    }

    func desktopGrip(for toy: DogToy, gesture: ToyGesture) -> CGPoint {
        let point = grip(for: toy, gesture: gesture)
        return CGPoint(x: point.x * growth * artScale, y: (7 + (point.y - 7) * heightGrowth) * artScale)
    }
}

struct ToyRound {
    enum Phase { case approach, crouch, pounce, reach, lift, shake, parade, show, drop }

    var phase: Phase = .approach
    var began: Double
    let affinity: Double
    let stalking: Bool
    let dropAt: CGFloat
    let approachTo: CGFloat
    let facing: CGFloat
    let shouldShake: Bool
    let invitingPlay: Bool
    let chasingToss: Bool

    mutating func begin(_ phase: Phase, at time: Double) {
        self.phase = phase
        began = time
    }
}

struct ToyRelease {
    let point: CGPoint
    let landingX: CGFloat

    var isFlick: Bool { abs(landingX - point.x) >= 30 }
}

struct ToyWiggle {
    enum Reaction { case perk, follow }

    private var previous: CGPoint?
    private var lastMotion = -Double.infinity
    private var lowSince: Double?
    private(set) var perked = false
    private var followed = false

    mutating func update(to toy: CGPoint, near dog: CGPoint, at time: Double,
                         ready: Bool, reduced: Bool) -> Reaction? {
        if previous.map({ hypot(toy.x - $0.x, toy.y - $0.y) >= 4 }) ?? true {
            previous = toy
            lastMotion = time
        }
        let low = canFollow(toy, near: dog, at: time)
        lowSince = low ? lowSince ?? time : nil
        let distance = abs(toy.x - dog.x)
        guard ready, time - lastMotion < 0.36, distance <= 175,
              (0...125).contains(toy.y - dog.y) else { return nil }
        if !perked {
            perked = true
            return .perk
        }
        guard !followed, !reduced, distance >= 38, let lowSince, time - lowSince >= 0.25 else { return nil }
        followed = true
        return .follow
    }

    func canFollow(_ toy: CGPoint, near dog: CGPoint, at time: Double) -> Bool {
        time - lastMotion < 0.48 && abs(toy.x - dog.x) <= 190 && (0...44).contains(toy.y - dog.y)
    }
}

@MainActor
final class ToyWindow {
    private let panel: NSPanel
    private let canvas: ToyCanvas
    private struct Drag {
        let pointerStart: CGPoint
        let offset: CGPoint
        var pointer: CGPoint
        var point: CGPoint
        var lastMotion: Double
        var velocity: CGFloat = 0
        var moved = false
    }

    private var landing: (from: CGPoint, to: CGFloat, at: Double, lift: CGFloat)?
    private var drag: Drag?
    private var playground: CGRect?
    private var onGrab: (() -> Void)?
    private var onRelease: ((ToyRelease) -> Void)?
    private var restAngle: CGFloat = 0
    private(set) var x: CGFloat = 0
    var isBeingDragged: Bool { drag != nil }
    var isParked: Bool { landing == nil && !isBeingDragged && panel.isVisible }
    var heldPosition: CGPoint? { drag.flatMap { $0.moved ? $0.point : nil } }

    init() {
        let frame = NSRect(x: 0, y: 0, width: 38, height: 27)
        canvas = ToyCanvas(frame: frame)
        panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.contentView = canvas
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenNone, .ignoresCycle]
    }

    func offer(_ toy: DogToy, at x: CGFloat, floor: CGFloat, scale: CGFloat, playground: CGRect,
               onGrab: (() -> Void)? = nil, onRelease: ((ToyRelease) -> Void)? = nil) {
        self.x = x
        drag = nil
        self.playground = playground
        self.onGrab = onGrab
        self.onRelease = onRelease
        restAngle = 0
        canvas.toy = toy
        canvas.scale = scale
        canvas.startDrag = { [weak self] point, time in self?.beginDrag(at: point, time: time) }
        canvas.updateDrag = { [weak self] point, time in self?.moveDrag(to: point, time: time) }
        canvas.endDrag = { [weak self] point, time in self?.endDrag(at: point, time: time) }
        canvas.toolTip = "Drag to move or toss"
        canvas.setAccessibilityElement(true)
        canvas.setAccessibilityRole(.image)
        canvas.setAccessibilityLabel(toy.label)
        park(floor: floor)
    }

    func park(at spot: CGFloat? = nil, floor: CGFloat) {
        landing = nil
        if let spot { x = spot }
        panel.ignoresMouseEvents = false
        draw(x: x, y: floor + canvas.toy.groundHeight * canvas.scale, angle: restAngle, shadow: true)
    }

    func hold() { panel.orderOut(nil) }

    func drop(from point: CGPoint, to x: CGFloat, at time: Double, lift: CGFloat = 0) {
        self.x = x
        landing = (point, x, time, lift)
        restAngle = canvas.toy == .tennisBall ? (point.x - x) / (7 * canvas.scale) : 0
        panel.ignoresMouseEvents = true
    }

    /// Returns true once the toy is back on the floor.
    func stepDrop(at time: Double, floor: CGFloat, reduced: Bool) -> Bool {
        guard let landing else { return true }
        let ball = canvas.toy == .tennisBall
        let t = min(1, max(0, (time - landing.at) / (ball ? 0.78 : 0.46)))
        if reduced || t >= 1 {
            park(floor: floor)
            return true
        }
        let rest = floor + canvas.toy.groundHeight * canvas.scale
        let fall = min(1, t / 0.6)
        let bounce = max(0, (t - 0.6) / 0.4)
        let roll = ball ? sin(.pi * bounce) * 7 : sin(.pi * bounce) * 1.1
        let y = rest + max(0, landing.from.y - rest) * (1 - fall * fall)
            + roll + landing.lift * sin(.pi * t)
        let traveled = CGFloat(1 - pow(1 - t, 2))
        draw(x: landing.from.x + (landing.to - landing.from.x) * traveled, y: y,
             angle: ball ? restAngle * traveled : -0.27 * sin(.pi * t), shadow: false)
        return false
    }

    func clear() {
        landing = nil
        drag = nil
        onGrab = nil
        onRelease = nil
        panel.orderOut(nil)
    }

    private func beginDrag(at pointer: CGPoint, time: Double) {
        guard isParked else { return }
        let center = CGPoint(x: panel.frame.midX, y: panel.frame.midY)
        let offset = CGPoint(x: center.x - pointer.x, y: center.y - pointer.y)
        drag = Drag(pointerStart: pointer, offset: offset, pointer: pointer, point: center, lastMotion: time)
        onGrab?()
    }

    private func moveDrag(to pointer: CGPoint, time: Double) {
        guard var drag, let playground, pointer != drag.pointer else { return }
        guard drag.moved || hypot(pointer.x - drag.pointerStart.x, pointer.y - drag.pointerStart.y) >= 5 else { return }
        let center = CGPoint(x: boundedX(pointer.x + drag.offset.x, in: playground),
                             y: max(playground.minY + 3 + canvas.toy.groundHeight * canvas.scale,
                                    min(playground.maxY - 18, pointer.y + drag.offset.y)))
        let delta = max(1.0 / 120, time - drag.lastMotion)
        drag.velocity = min(740, max(-740, (center.x - drag.point.x) / delta))
        drag.moved = true
        drag.lastMotion = time
        drag.pointer = pointer
        drag.point = center
        self.drag = drag
        draw(x: center.x, y: center.y, angle: -drag.velocity / 2300, shadow: false)
    }

    private func endDrag(at pointer: CGPoint, time: Double) {
        // A fast gesture can reach mouse-up without an intermediate drag event.
        moveDrag(to: pointer, time: time)
        guard let drag else { return }
        self.drag = nil
        guard drag.moved, let playground else { return }
        let velocity = time - drag.lastMotion <= 0.14 ? drag.velocity : 0
        let landing = boundedX(drag.point.x + 0.23 * velocity, in: playground)
        drop(from: drag.point, to: landing, at: time, lift: min(25, abs(velocity) / 24))
        onRelease?(ToyRelease(point: drag.point, landingX: landing))
    }

    private func boundedX(_ x: CGFloat, in frame: CGRect) -> CGFloat {
        let inset = min(60, frame.width * 0.5)
        return min(frame.maxX - inset, max(frame.minX + inset, x))
    }

    private func draw(x: CGFloat, y: CGFloat, angle: CGFloat, shadow: Bool) {
        canvas.angle = angle
        canvas.showsGroundShadow = shadow
        canvas.needsDisplay = true
        panel.setFrameOrigin(NSPoint(x: x - canvas.bounds.midX, y: y - canvas.bounds.midY))
        if !panel.isVisible { panel.orderFrontRegardless() }
    }
}

private final class ToyCanvas: NSView {
    var toy = DogToy.tennisBall
    var scale: CGFloat = 1
    var angle: CGFloat = 0
    var showsGroundShadow = true
    var startDrag: ((CGPoint, Double) -> Void)?
    var updateDrag: ((CGPoint, Double) -> Void)?
    var endDrag: ((CGPoint, Double) -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { startDrag?(screenPoint(for: event), event.timestamp) }
    override func mouseDragged(with event: NSEvent) { updateDrag?(screenPoint(for: event), event.timestamp) }
    override func mouseUp(with event: NSEvent) { endDrag?(screenPoint(for: event), event.timestamp) }

    private func screenPoint(for event: NSEvent) -> CGPoint {
        window?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        if showsGroundShadow {
            context.setFillColor(NSColor.black.withAlphaComponent(0.16).cgColor)
            let width: CGFloat = toy == .tennisBall ? 12 : 24
            context.fillEllipse(in: CGRect(x: center.x - width * scale / 2,
                                           y: center.y - toy.groundHeight * scale - 1.4,
                                           width: width * scale, height: 3.4))
        }
        toy.draw(in: context, at: center, scale: scale, angle: angle)
    }
}
