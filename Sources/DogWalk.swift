import AppKit

/// A walk owns its movement and grass actions, so ambient games cannot interrupt a stop.
struct LeashWalk {
    enum Stop: String { case sniff, dig, bathroom }
    enum Stage { case attaching, following, stopping(Stop), finishing }
    private(set) var stage = Stage.attaching
    private(set) var x: CGFloat
    private(set) var velocity: CGFloat = 0
    private(set) var facing: CGFloat
    private(set) var hand: CGPoint
    private(set) var cycle = 0.0
    private(set) var stopStarted = 0.0
    private(set) var stopDuration = 0.0
    private(set) var motion: GrassMotion?
    private(set) var wasteX: CGFloat?
    private(set) var wasteAt = 0.0
    private(set) var finished = false
    let grassX: CGFloat
    private(set) var startedAt: Double
    private var waitingForGround: Bool
    let breed: Breed
    let stageOfLife: Int
    private let curiosity: Double
    private let playfulness: Double
    private var nextStop: Double
    private var nextSpecial: Double
    private var bathroomTried = false
    private var stops = 0
    private var lastTime: Double
    private var random: WalkRandom
    private var lastPointer: CGPoint
    private var lastMovedAt: Double
    private(set) var wantsToFinish = false

    init(x: CGFloat, facing: CGFloat, grassX: CGFloat, pointer: CGPoint, at time: Double,
         breed: Breed, stage: Int, temperament: Temperament, waitingForGround: Bool = false,
         seed: UInt64 = .random(in: 1...UInt64.max)) {
        self.x = x
        self.facing = facing
        self.grassX = grassX
        hand = pointer
        lastPointer = pointer
        lastMovedAt = time
        startedAt = time
        lastTime = time
        self.waitingForGround = waitingForGround
        self.breed = breed
        stageOfLife = stage
        curiosity = temperament.curious
        playfulness = temperament.playful
        nextStop = time + 2
        nextSpecial = time + 12
        random = WalkRandom(state: seed)
    }

    var pace: CGFloat {
        let stride = breed.walkStride(stage: stageOfLife) * PuppyArt.spriteGrowth(for: breed, stage: stageOfLife)
        // Keep short-legged dogs in a four-beat walk rather than a disguised run.
        return min(breed.largeDogGait?.walkPace ?? (breed == .boxer ? 50 : 80),
                   stride * CGFloat(1.65 + 0.4 * playfulness))
    }

    var opacity: CGFloat {
        if case .finishing = stage { return 1 - CGFloat(walkSmooth((lastTime - stopStarted) / 0.45)) }
        return CGFloat(walkSmooth((lastTime - startedAt) / 0.50))
    }

    mutating func end() { wantsToFinish = true }
    mutating func cleanUp() { wasteX = nil }

    mutating func advance(pointer: CGPoint, visible: CGRect, limits: ClosedRange<CGFloat>, at time: Double,
                          reducedMotion: Bool = false) {
        if waitingForGround {
            let delay = max(0, time - startedAt)
            startedAt += delay
            lastTime += delay
            lastMovedAt += delay
            nextStop += delay
            nextSpecial += delay
            waitingForGround = false
        }
        let dt = CGFloat(min(0.05, max(0, time - lastTime)))
        lastTime = time
        let pointerHere = visible.contains(pointer)
        if pointerHere {
            if hypot(pointer.x - lastPointer.x, pointer.y - lastPointer.y) > 2 { lastMovedAt = time }
            lastPointer = pointer
            // The handle stays at the cursor. Following never exerts vertical force on the dog.
            hand = pointer
        }
        if time - startedAt >= 180 { wantsToFinish = true }
        if wasteX != nil && time - wasteAt >= 18 { cleanUp() }
        switch stage {
        case .attaching:
            if time - startedAt >= 0.65 { stage = .following }
        case .finishing:
            if time - stopStarted >= 0.45 { finished = true }
        case .stopping(let kind):
            motion = GrassMotion(kind: kind, elapsed: time - stopStarted, duration: stopDuration,
                                 reduced: reducedMotion)
            if kind == .bathroom && time - stopStarted >= 2.5 && wasteX == nil && wasteAt == 0 {
                wasteX = x - facing * 28 * PuppyArt.spriteGrowth(for: breed, stage: stageOfLife)
                wasteAt = time
            }
            if time - stopStarted >= stopDuration {
                motion = nil
                stage = .following
                nextStop = time + random.value(9, 17) / (0.8 + 0.4 * curiosity)
            }
        case .following:
            if wantsToFinish {
                velocity = walkApproach(velocity, 0, by: 220 * dt)
                if abs(velocity) < 0.5 {
                    velocity = 0
                    stage = .finishing
                    stopStarted = time
                }
            } else {
                let offset = pointer.x - x
                // Start outside 55pt, stop within 38pt: hysteresis avoids fidgeting beside the hand.
                let deadZone: CGFloat = abs(velocity) > 0.5 ? 38 : 55
                let follows = pointerHere && time - lastMovedAt < 20 && abs(offset) > deadZone
                let distance = max(0, abs(offset) - 38)
                let speed = min(pace, sqrt(2 * 135 * distance))
                let goal = follows ? (offset < 0 ? -speed : speed) : 0
                velocity = walkApproach(velocity, goal, by: 150 * dt)
                if abs(velocity) > 2 { facing = velocity < 0 ? -1 : 1 }
                if abs(velocity) < 3 && abs(x - grassX) < 68 && time >= nextStop && pointerHere {
                    let kind = chooseStop(at: time)
                    beginStop(kind, at: time)
                }
            }
        }
        let oldX = x
        x = min(limits.upperBound, max(limits.lowerBound, x + velocity * dt))
        if x == limits.lowerBound && velocity < 0 || x == limits.upperBound && velocity > 0 { velocity = 0 }
        let stride = breed.walkStride(stage: stageOfLife) * PuppyArt.spriteGrowth(for: breed, stage: stageOfLife)
        cycle = (cycle + Double(abs(x - oldX) / max(1, stride))).truncatingRemainder(dividingBy: 1)
    }

    private mutating func chooseStop(at time: Double) -> Stop {
        stops += 1
        // Every first visit is a sniff. Bathroom eligibility is rolled only once per walk.
        if stops > 1, time - startedAt > 25, !bathroomTried {
            bathroomTried = true
            if random.value(0, 1) < 0.06 { return .bathroom }
        }
        if stops > 1, time >= nextSpecial {
            nextSpecial = time + random.value(38, 65)
            let digger = breed == .dachshund || breed == .yorkie
            if random.value(0, 1) < (digger ? 0.30 : 0.12) * (0.65 + curiosity) { return .dig }
        }
        return .sniff
    }

    private mutating func beginStop(_ kind: Stop, at time: Double) {
        stage = .stopping(kind)
        velocity = 0
        stopStarted = time
        stopDuration = kind == .sniff ? random.value(3.4, 5.2) : kind == .dig ? 3.7 : 4.6
        motion = GrassMotion(kind: kind, elapsed: 0, duration: stopDuration, reduced: false)
    }
}

struct GrassMotion {
    let kind: LeashWalk.Stop
    let elapsed: Double
    let duration: Double
    let reduced: Bool
    var amount: CGFloat { CGFloat(min(walkSmooth(elapsed / 0.65), walkSmooth((duration - elapsed) / 0.65))) }
    var scrape: CGFloat {
        kind == .dig && !reduced ? sin(CGFloat(max(0, elapsed - 0.65)) * .pi * 6) * amount : 0
    }
    var lowering: CGFloat { kind == .bathroom ? 0 : amount }
}

private struct WalkRandom {
    var state: UInt64
    mutating func value(_ low: Double, _ high: Double) -> Double {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        z ^= z >> 31
        return low + (high - low) * Double(z >> 11) / 9007199254740992
    }
}

func walkSmooth(_ t: Double) -> Double { let x = min(1, max(0, t)); return x * x * (3 - 2 * x) }
private func walkApproach(_ x: CGFloat, _ goal: CGFloat, by step: CGFloat) -> CGFloat {
    x + min(step, max(-step, goal - x))
}

/// The leash is an overlay: only the grass's End walk and cleanup controls receive clicks.
@MainActor
final class WalkScenery {
    private let grass = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 218, height: 63),
                                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    private let leash = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
    private let grassArt = WalkGrassCanvas(frame: CGRect(x: 0, y: 0, width: 218, height: 63))
    private let leashArt = WalkLeashCanvas(frame: .zero)
    var end: (() -> Void)? { didSet { grassArt.end = end } }
    var clean: (() -> Void)? { didSet { grassArt.clean = clean } }

    init() {
        for panel in [grass, leash] {
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.hidesOnDeactivate = false
            panel.level = .floating
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenNone, .ignoresCycle]
            panel.ignoresMouseEvents = true
            panel.isReleasedWhenClosed = false
        }
        grass.contentView = grassArt
        leash.contentView = leashArt
    }

    func draw(_ walk: LeashWalk, anchor: CGPoint, floor: CGFloat, below dog: NSWindow) {
        grass.setFrameOrigin(CGPoint(x: walk.grassX - 109, y: floor - 1))
        grassArt.opacity = walk.opacity
        grassArt.motion = walk.motion
        grassArt.facing = walk.facing
        grassArt.pawX = walk.x - walk.grassX + 109 + walk.facing * 17
        grassArt.waste = walk.wasteX.map { CGPoint(x: $0 - walk.grassX + 109, y: 13) }
        grassArt.needsDisplay = true
        let local = CGPoint(x: NSEvent.mouseLocation.x - grass.frame.minX, y: NSEvent.mouseLocation.y - grass.frame.minY)
        grass.ignoresMouseEvents = !grassArt.isControl(local)
        let frame = CGRect(x: min(anchor.x, walk.hand.x) - 18, y: min(anchor.y, walk.hand.y) - 70,
                           width: abs(anchor.x - walk.hand.x) + 36, height: abs(anchor.y - walk.hand.y) + 90)
        leash.setFrame(frame, display: false)
        leashArt.anchor = CGPoint(x: anchor.x - frame.minX, y: anchor.y - frame.minY)
        leashArt.hand = CGPoint(x: walk.hand.x - frame.minX, y: walk.hand.y - frame.minY)
        leashArt.opacity = walk.opacity
        leashArt.needsDisplay = true
        if !grass.isVisible { grass.order(.below, relativeTo: dog.windowNumber) }
        if !leash.isVisible { leash.order(.above, relativeTo: dog.windowNumber) }
    }

    func clear() { grass.orderOut(nil); leash.orderOut(nil) }
}

final class WalkLeashCanvas: NSView {
    var anchor = CGPoint.zero
    var hand = CGPoint.zero
    var opacity: CGFloat = 1
    override func draw(_ dirtyRect: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        Self.paint(in: c, anchor: anchor, hand: hand, opacity: opacity)
    }
    static func paint(in c: CGContext, anchor: CGPoint, hand: CGPoint, opacity: CGFloat) {
        c.saveGState()
        c.setAlpha(opacity)
        let distance = hypot(hand.x - anchor.x, hand.y - anchor.y)
        let sag = max(5, 52 * (1 - min(1, distance / 240)))
        let p = CGMutablePath()
        p.move(to: anchor)
        p.addCurve(to: hand, control1: CGPoint(x: anchor.x + (hand.x - anchor.x) * 0.32, y: anchor.y - sag),
                   control2: CGPoint(x: hand.x - (hand.x - anchor.x) * 0.26, y: hand.y - sag))
        c.addPath(p); c.setLineCap(.round)
        c.setStrokeColor(NSColor(srgbRed: 0.17, green: 0.30, blue: 0.25, alpha: 1).cgColor)
        c.setLineWidth(3.2); c.strokePath()
        c.addPath(p); c.setLineWidth(1.4)
        c.setStrokeColor(NSColor(srgbRed: 0.51, green: 0.71, blue: 0.55, alpha: 1).cgColor); c.strokePath()
        c.setLineWidth(1.8)
        c.strokeEllipse(in: CGRect(x: hand.x - 5, y: hand.y - 7, width: 10, height: 14))
        c.setStrokeColor(NSColor(srgbRed: 0.78, green: 0.70, blue: 0.48, alpha: 1).cgColor)
        c.setLineWidth(1.3)
        c.strokeEllipse(in: CGRect(x: anchor.x - 2.4, y: anchor.y - 2.4, width: 4.8, height: 4.8))
        c.restoreGState()
    }
}

final class WalkGrassCanvas: NSView {
    var opacity: CGFloat = 1
    var motion: GrassMotion?
    var pawX: CGFloat = 109
    var facing: CGFloat = 1
    var waste: CGPoint?
    var end: (() -> Void)?
    var clean: (() -> Void)?
    private let endRect = CGRect(x: 151, y: 34, width: 64, height: 24)
    func isControl(_ p: CGPoint) -> Bool {
        endRect.contains(p) || waste.map { CGRect(x: $0.x - 12, y: $0.y - 7, width: 24, height: 22).contains(p) } == true
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if endRect.contains(p) { end?() }
        else if isControl(p) { clean?() }
    }
    override func draw(_ dirtyRect: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        Self.paint(in: c, motion: motion, pawX: pawX, facing: facing, waste: waste, opacity: opacity)
        c.saveGState(); c.setAlpha(opacity)
        NSColor(srgbRed: 0.98, green: 0.97, blue: 0.90, alpha: 0.97).setFill()
        NSBezierPath(roundedRect: endRect, xRadius: 10, yRadius: 10).fill()
        ("End walk" as NSString).draw(at: CGPoint(x: 160, y: 40), withAttributes: [
            .font: NSFont.systemFont(ofSize: 9, weight: .medium), .foregroundColor: NSColor.darkGray])
        c.restoreGState()
    }
    static func paint(in c: CGContext, motion: GrassMotion?, pawX: CGFloat, facing: CGFloat,
                      waste: CGPoint?, opacity: CGFloat = 1) {
        c.saveGState(); c.setAlpha(opacity)
        c.setFillColor(NSColor(srgbRed: 0.27, green: 0.42, blue: 0.25, alpha: 0.20).cgColor)
        c.fillEllipse(in: CGRect(x: 10, y: 1, width: 196, height: 16))
        c.setFillColor(NSColor(srgbRed: 0.49, green: 0.66, blue: 0.37, alpha: 1).cgColor)
        c.fillEllipse(in: CGRect(x: 5, y: 5, width: 202, height: 23))
        c.setFillColor(NSColor(srgbRed: 0.61, green: 0.76, blue: 0.46, alpha: 1).cgColor)
        c.fillEllipse(in: CGRect(x: 18, y: 12, width: 174, height: 15))
        c.setLineCap(.round)
        for i in 0..<43 {
            let x = CGFloat(13 + (i * 37) % 183), y = CGFloat(9 + (i * 13) % 15)
            c.setStrokeColor(NSColor(srgbRed: 0.30 + Double(i % 3) * 0.05, green: 0.53, blue: 0.26, alpha: 1).cgColor)
            c.setLineWidth(1.2); c.move(to: CGPoint(x: x, y: y))
            c.addQuadCurve(to: CGPoint(x: x + CGFloat(i % 5 - 2), y: y + 4 + CGFloat(i % 4)),
                           control: CGPoint(x: x + 1, y: y + 3)); c.strokePath()
        }
        if let motion, motion.kind == .dig, motion.amount > 0 {
            c.setAlpha(opacity * motion.amount)
            c.setFillColor(NSColor(srgbRed: 0.41, green: 0.31, blue: 0.21, alpha: 1).cgColor)
            c.fillEllipse(in: CGRect(x: pawX - 10, y: 10, width: 22, height: 5))
            if !motion.reduced {
                for i in 0..<4 {
                    let flight = CGFloat((motion.elapsed * 2.4 + Double(i) / 4).truncatingRemainder(dividingBy: 1))
                    let x = pawX - facing * (7 + flight * 32)
                    let y = 12 + sin(flight * .pi) * 14
                    c.setAlpha(opacity * motion.amount * (1 - flight))
                    c.fillEllipse(in: CGRect(x: x, y: y, width: 2.6, height: 2))
                }
            }
        }
        if let waste {
            c.setAlpha(opacity)
            c.setFillColor(NSColor(srgbRed: 0.38, green: 0.26, blue: 0.17, alpha: 1).cgColor)
            c.fillEllipse(in: CGRect(x: waste.x - 4, y: waste.y, width: 8, height: 4))
            c.fillEllipse(in: CGRect(x: waste.x - 2.5, y: waste.y + 2, width: 5, height: 3))
        }
        c.restoreGState()
    }
}

/// Deform the existing breed art locally: rear paws stay planted during digging;
/// a bathroom crouch bends the hindquarters while keeping the head and forelegs upright.
enum WalkDogArt {
    static func shape(_ image: CGImage, motion: GrassMotion, breed: Breed, muzzle: CGPoint) -> CGImage {
        guard motion.kind != .sniff, motion.amount > 0 else { return image }
        let size = DogSprites.tile
        func bitmap() -> CGContext? {
            CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        }
        guard let source = bitmap(), let output = bitmap(),
              let pixels = source.data?.assumingMemoryBound(to: UInt8.self),
              let result = output.data?.assumingMemoryBound(to: UInt8.self) else { return image }
        source.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
        let frontEnd = max(91, min(size - 1, Int(muzzle.x) - 16))
        let pawXs = (85..<frontEnd).filter { x in (166...178).contains { y in pixels[(y * size + x) * 4 + 3] > 120 } }
        let pawMid = CGFloat((pawXs.first ?? 105) + (pawXs.last ?? 125)) / 2
        let short = breed == .dachshund || breed == .corgi || breed == .pug
        for y in 0..<size {
            for x in 0..<size {
                var sx = CGFloat(x), sy = CGFloat(y)
                if motion.kind == .dig {
                    let front = CGFloat(walkSmooth(Double(x - 85) / 20)
                        * (1 - walkSmooth((Double(x) - Double(muzzle.x) + 26) / 12)))
                    let leg = CGFloat(walkSmooth(Double(y - (short ? 155 : 142)) / 30))
                    let opposite = CGFloat(tanh((Double(x) - Double(pawMid)) / 3))
                    let scrape = motion.scrape * opposite
                    sx -= front * leg * scrape * (short ? 9 : 13)
                    sy += front * leg * max(0, scrape) * 7
                } else {
                    let rear = 1 - CGFloat(walkSmooth(Double(x - 70) / 60))
                    let compression = 1 - motion.amount * rear * (short ? 0.18 : 0.27)
                    sy = 178 - (178 - sy) / compression
                    sx += motion.amount * rear * CGFloat(walkSmooth(Double(y - 140) / 38)) * 5
                }
                let ix = Int(floor(sx)), iy = Int(floor(sy))
                guard ix >= 0, iy >= 0, ix + 1 < size, iy + 1 < size else { continue }
                let dx = sx - CGFloat(ix), dy = sy - CGFloat(iy)
                for channel in 0..<4 {
                    let a = CGFloat(pixels[(iy * size + ix) * 4 + channel])
                    let b = CGFloat(pixels[(iy * size + ix + 1) * 4 + channel])
                    let d = CGFloat(pixels[((iy + 1) * size + ix) * 4 + channel])
                    let e = CGFloat(pixels[((iy + 1) * size + ix + 1) * 4 + channel])
                    result[(y * size + x) * 4 + channel] = UInt8(max(0, min(255,
                        (a * (1 - dx) + b * dx) * (1 - dy) + (d * (1 - dx) + e * dx) * dy)))
                }
            }
        }
        return output.makeImage() ?? image
    }

    static func collar(mouth: CGPoint, lowered: CGPoint, amount: CGFloat) -> CGPoint {
        let standing = CGPoint(x: mouth.x - 23, y: mouth.y + 10)
        let sniffing = CGPoint(x: lowered.x - 26, y: lowered.y - 33)
        return CGPoint(x: standing.x + (sniffing.x - standing.x) * amount,
                       y: standing.y + (sniffing.y - standing.y) * amount)
    }

    static func drawCollar(in c: CGContext, image: CGImage, at p: CGPoint, opacity: CGFloat) {
        c.saveGState()
        c.setAlpha(opacity)
        c.translateBy(x: -48, y: 96)
        c.scaleBy(x: 0.5, y: -0.5)
        c.saveGState()
        c.translateBy(x: 0, y: 192); c.scaleBy(x: 1, y: -1)
        c.clip(to: CGRect(x: 0, y: 0, width: 192, height: 192), mask: image)
        c.scaleBy(x: 1, y: -1); c.translateBy(x: 0, y: -192)
        let band = CGMutablePath()
        band.move(to: CGPoint(x: p.x - 9, y: p.y - 8))
        band.addQuadCurve(to: CGPoint(x: p.x + 10, y: p.y + 16),
                          control: CGPoint(x: p.x - 8, y: p.y + 12))
        c.addPath(band); c.setLineCap(.round); c.setLineWidth(7)
        c.setStrokeColor(NSColor(srgbRed: 0.21, green: 0.39, blue: 0.29, alpha: 1).cgColor); c.strokePath()
        c.addPath(band); c.setLineWidth(3.3)
        c.setStrokeColor(NSColor(srgbRed: 0.58, green: 0.75, blue: 0.54, alpha: 1).cgColor); c.strokePath()
        c.restoreGState()
        c.setStrokeColor(NSColor(srgbRed: 0.82, green: 0.71, blue: 0.45, alpha: 1).cgColor)
        c.setLineWidth(2)
        c.strokeEllipse(in: CGRect(x: p.x - 10, y: p.y - 11, width: 6, height: 6))
        c.restoreGState()
    }
}
