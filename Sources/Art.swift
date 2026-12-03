import AppKit

enum Pose { case idle, run, sleep, eat, spin, shy, play, sniff, carry, stretch, paw, roll, loaf, pounce }

struct PuppyArt {
    private static let ink: UInt32 = 0x3A2929

    private struct Look {
        var fur: UInt32
        var dark: UInt32
        var light: UInt32
        var width: CGFloat = 68
        var depth: CGFloat = 29
        var legs: CGFloat = 13
        var head: CGFloat = 1
        var muzzle: CGFloat = 28
        var scale: CGFloat = 1

        static func style(_ breed: Breed, coat: Int) -> Look {
            switch breed {
            case .mixed:
                let colors: [(UInt32, UInt32, UInt32)] = [
                    (0xC7804A, 0x8E4C35, 0xFFE5BD), (0x777184, 0x494354, 0xF2E9EB),
                    (0xB7806B, 0x774334, 0xFDE0CB), (0xD6A75B, 0x9F713F, 0xFFF1CB)
                ]
                let color = colors[min(colors.count - 1, max(0, coat))]
                return Look(fur: color.0, dark: color.1, light: color.2)
            case .yorkie:
                return Look(fur: 0x6C707D, dark: 0x494853, light: 0xDCA56D,
                            width: 57, depth: 24, legs: 12, head: 1.01, muzzle: 24, scale: 0.82)
            case .goldenRetriever:
                return Look(fur: 0xD9A057, dark: 0xA96D35, light: 0xF5CE8D,
                            width: 72, depth: 30, legs: 16, muzzle: 30)
            case .italianGreyhound:
                return Look(fur: 0x8494A8, dark: 0x5C6C82, light: 0xD5DEE6,
                            width: 66, depth: 23, legs: 26, head: 0.80, muzzle: 36)
            case .lab:
                let colors: [(UInt32, UInt32, UInt32)] = [
                    (0x79544A, 0x563730, 0xAD7F6C), (0x4F4C58, 0x32303B, 0x787480),
                    (0xA06C64, 0x774944, 0xC89B8B), (0xD7AE73, 0xA47949, 0xF8DCAC)
                ]
                let color = colors[min(colors.count - 1, max(0, coat))]
                return Look(fur: color.0, dark: color.1, light: color.2,
                            width: 76, depth: 29, legs: 17, head: 0.95, muzzle: 34)
            case .australianShepherd:
                return Look(fur: 0x8A98AB, dark: 0x555D76, light: 0xF8F1E5,
                            width: 69, depth: 30, legs: 17, muzzle: 29)
            case .sheepdog:
                return Look(fur: 0x8995A4, dark: 0x687788, light: 0xFAF1E8,
                            width: 75, depth: 31, legs: 15, head: 1.05, muzzle: 24)
            case .cat:
                let colors: [(UInt32, UInt32, UInt32)] = [
                    (0xD39459, 0x966140, 0xF8DDB4), (0x8A91A5, 0x57617C, 0xECDCE2),
                    (0xB98C76, 0x78584A, 0xF5DED1), (0xAF9B71, 0x7F704F, 0xFFF1D3)
                ]
                let color = colors[min(colors.count - 1, max(0, coat))]
                return Look(fur: color.0, dark: color.1, light: color.2,
                            width: 60, depth: 25, legs: 13, head: 0.94, muzzle: 14, scale: 0.92)
            }
        }
    }

    static func draw(in context: CGContext, rect: CGRect, coat: Int, stage: Int, pose: Pose,
                     facing: CGFloat, time: Double, phase: Double, visitor: Bool,
                     breed: Breed = .mixed, inBed: Bool = false) {
        let look = Look.style(breed, coat: coat)
        let age = min(2, max(0, stage))
        let grow: CGFloat = [0.84, 0.94, 1.02][age] * look.scale
        let head: CGFloat = [1.10, 1.03, 0.98][age] * look.head
        let adultLegs: CGFloat = [0.72, 0.92, 1.11][age] * look.legs
        let half: CGFloat = [0.45, 0.49, 0.52][age] * look.width
        let scale = min(rect.width / 120, rect.height / 98)
        let sleeping = pose == .sleep
        let tucked = sleeping || pose == .loaf
        let legs = tucked ? CGFloat(7) : adultLegs
        let belly = -legs - 5
        let top = belly - look.depth
        let lively = pose == .run || pose == .play
        let step = lively ? CGFloat(sin(time * 14)) : 0
        let hop = pose == .pounce ? CGFloat(sin(Double.pi * phase)) * 12
            : [.play, .spin].contains(pose) ? abs(CGFloat(sin(Double.pi * 2 * phase))) * 9 : 0
        let spin = pose == .spin ? CGFloat(cos(phase * .pi * 4)) : 1
        let side = spin < 0 ? -facing : facing
        let breath = sleeping ? CGFloat(sin(time * 2)) * 0.013 : 0
        let restingHeight: CGFloat = tucked ? 0.70 : [.stretch, .pounce].contains(pose) ? 0.82 : 1

        context.saveGState()
        context.translateBy(x: rect.midX, y: rect.maxY - 11 * scale)
        context.scaleBy(x: scale, y: scale)
        if inBed {
            bed(context, front: false)
        } else {
            context.saveGState()
            context.setAlpha(0.18)
            oval(context, x: -half * grow, y: -3, w: half * grow * 2, h: 9, fill: ink)
            context.restoreGState()
        }
        if pose == .eat { bowl(context, facing: facing) }

        context.saveGState()
        let bob = lively ? abs(step) * 3 : sleeping ? 0 : CGFloat(sin(time * 3)) * 0.7
        context.translateBy(x: 0, y: -(hop + bob) + (inBed ? -8 : 0))
        if pose == .roll {
            context.translateBy(x: 0, y: -29)
            context.scaleBy(x: 0.78, y: 0.78)
            context.rotate(by: CGFloat(phase) * .pi * 2)
            context.translateBy(x: 0, y: 29)
        }
        context.scaleBy(x: side * max(0.23, abs(spin)) * grow * (pose == .stretch ? 1.08 : 1),
                        y: grow * (restingHeight + breath))

        tail(context, breed: breed, look: look, x: -half + 3, y: top + 9,
             wag: sleeping ? -0.42 : CGFloat(sin(time * (lively ? 19 : 8))) * 0.26)
        for (index, placement) in [-0.70, -0.29, 0.34, 0.72].enumerated() where !tucked {
            let x = CGFloat(placement) * half
            let swing = step * (index.isMultiple(of: 2) ? 5 : -5)
            let lift = pose == .paw && index == 3 ? CGFloat(13) : max(0, swing * 0.7)
            drawLeg(context, x: x, y: belly - 8, foot: x + swing + (pose == .paw && index == 3 ? 8 : 0),
                    lift: lift, slender: breed == .italianGreyhound,
                    fill: index.isMultiple(of: 2) ? look.dark : pawColor(breed, look: look))
        }
        body(context, breed: breed, look: look, half: half, top: top, belly: belly)
        if tucked {
            oval(context, x: half - 21, y: belly - 1, w: 21, h: 8, fill: look.light, stroke: ink)
        }
        if pose == .pounce {
            oval(context, x: half + 7, y: -8, w: 12, h: 10, fill: 0xC987A3, stroke: ink)
        }
        let collar: UInt32 = visitor ? 0x8A83EA : 0x5ABC9B
        let lowering: CGFloat = sleeping ? 10 : pose == .eat ? 12 + abs(step) * 2 : pose == .sniff ? 7 : pose == .shy ? 4 : 0
        let headX = half - (sleeping ? 16 : 13)
        let headY = top + lowering
        oval(context, x: headX - 9, y: headY + 8, w: 21, h: 10, fill: collar, stroke: ink)
        if !sleeping { oval(context, x: headX + 6, y: headY + 14, w: 6, h: 7, fill: 0xFFE293, stroke: ink) }
        context.translateBy(x: headX, y: headY)
        context.rotate(by: pose == .eat ? 0.26 : sleeping ? 0.13 : pose == .shy ? -0.12 : 0)
        context.scaleBy(x: head, y: head)
        face(context, breed: breed, look: look, age: age, sleeping: sleeping, pose: pose, time: time)
        context.restoreGState()

        if inBed { bed(context, front: true) }
        context.restoreGState()
    }

    private static func pawColor(_ breed: Breed, look: Look) -> UInt32 {
        breed == .lab || breed == .italianGreyhound ? look.fur : look.light
    }

    private static func drawLeg(_ c: CGContext, x: CGFloat, y: CGFloat, foot: CGFloat, lift: CGFloat,
                                slender: Bool, fill: UInt32) {
        let width: CGFloat = slender ? 3.2 : 6
        path(c, fill: fill, stroke: ink) { p in
            p.move(to: CGPoint(x: x - width, y: y))
            p.addQuadCurve(to: CGPoint(x: foot - width, y: -5 - lift),
                           control: CGPoint(x: x, y: -12 - lift))
            p.addQuadCurve(to: CGPoint(x: foot + width + 2, y: -3 - lift),
                           control: CGPoint(x: foot, y: -1 - lift))
            p.addQuadCurve(to: CGPoint(x: foot + width, y: -9 - lift),
                           control: CGPoint(x: foot + width + 5, y: -6 - lift))
            p.addLine(to: CGPoint(x: x + width, y: y))
            p.closeSubpath()
        }
    }

    private static func tail(_ c: CGContext, breed: Breed, look: Look, x: CGFloat, y: CGFloat, wag: CGFloat) {
        c.saveGState()
        c.translateBy(x: x, y: y)
        c.rotate(by: wag)
        if breed == .cat {
            path(c, fill: look.fur, stroke: ink) { p in
                p.move(to: CGPoint(x: 4, y: 4))
                p.addCurve(to: CGPoint(x: -21, y: -29), control1: CGPoint(x: -18, y: 2),
                           control2: CGPoint(x: -30, y: -11))
                p.addCurve(to: CGPoint(x: -10, y: -26), control1: CGPoint(x: -14, y: -39),
                           control2: CGPoint(x: -4, y: -35))
                p.addCurve(to: CGPoint(x: -16, y: -24), control1: CGPoint(x: -13, y: -24),
                           control2: CGPoint(x: -13, y: -30))
                p.addQuadCurve(to: CGPoint(x: 4, y: -2), control: CGPoint(x: -22, y: -9))
                p.closeSubpath()
            }
            c.restoreGState()
            return
        }
        let length: CGFloat = breed == .australianShepherd || breed == .sheepdog ? 13
            : breed == .goldenRetriever ? 27 : breed == .italianGreyhound ? 29 : 23
        let thickness: CGFloat = breed == .italianGreyhound ? 2 : breed == .goldenRetriever || breed == .lab ? 8 : 5
        path(c, fill: breed == .goldenRetriever ? look.light : look.fur, stroke: ink) { p in
            p.move(to: CGPoint(x: 3, y: thickness))
            p.addCurve(to: CGPoint(x: -length, y: -11),
                       control1: CGPoint(x: -9, y: thickness + 1), control2: CGPoint(x: -length, y: 1))
            p.addQuadCurve(to: CGPoint(x: -length + thickness, y: -15),
                           control: CGPoint(x: -length - 2, y: -21))
            p.addQuadCurve(to: CGPoint(x: 4, y: -2), control: CGPoint(x: -length / 2, y: -2))
            p.closeSubpath()
        }
        c.restoreGState()
    }

    private static func body(_ c: CGContext, breed: Breed, look: Look, half: CGFloat, top: CGFloat, belly: CGFloat) {
        let tuck: CGFloat = breed == .italianGreyhound ? 11 : 2
        path(c, fill: look.fur, stroke: ink) { p in
            p.move(to: CGPoint(x: -half + 5, y: top + 7))
            p.addCurve(to: CGPoint(x: half - 6, y: top + 3),
                       control1: CGPoint(x: -half + 19, y: top - 5), control2: CGPoint(x: half - 20, y: top + 1))
            p.addQuadCurve(to: CGPoint(x: half - 6, y: belly + 2), control: CGPoint(x: half + 10, y: belly - 9))
            p.addCurve(to: CGPoint(x: -half + 5, y: belly - 4),
                       control1: CGPoint(x: half - 19, y: belly + 9), control2: CGPoint(x: -half + 23, y: belly - tuck))
            p.addQuadCurve(to: CGPoint(x: -half + 5, y: top + 7), control: CGPoint(x: -half - 8, y: belly - 15))
            p.closeSubpath()
        }
        if [.mixed, .goldenRetriever, .sheepdog, .australianShepherd].contains(breed) {
            oval(c, x: half - 31, y: belly - 17, w: 27, h: 16, fill: look.light)
        }
        switch breed {
        case .cat:
            for (x, offset) in [(-12.0, CGFloat(4)), (-3.0, 0), (6.0, 2)] {
                path(c, stroke: look.dark, line: 2) { p in
                    p.move(to: CGPoint(x: x, y: top + 4 + offset))
                    p.addQuadCurve(to: CGPoint(x: x + 3, y: top + 11 + offset),
                                   control: CGPoint(x: x + 3, y: top + 7 + offset))
                }
            }
        case .australianShepherd:
            oval(c, x: -half + 7, y: top + 6, w: 15, h: 10, fill: look.dark)
            oval(c, x: -5, y: top + 4, w: 9, h: 7, fill: look.dark)
            oval(c, x: -half + 15, y: top + 17, w: 8, h: 4, fill: 0xCBCBD0)
            oval(c, x: -3, y: belly - 9, w: 8, h: 5, fill: look.dark)
        case .goldenRetriever, .sheepdog, .yorkie:
            let fluff: UInt32 = breed == .goldenRetriever ? 0xE9B774 : breed == .yorkie ? look.fur : look.light
            path(c, fill: fluff, stroke: ink, line: 1.5) { p in
                p.move(to: CGPoint(x: -half + 4, y: belly - 12))
                p.addQuadCurve(to: CGPoint(x: half - 4, y: belly - 7),
                               control: CGPoint(x: -3, y: belly - 2))
                p.addQuadCurve(to: CGPoint(x: half - 13, y: belly + 5),
                               control: CGPoint(x: half - 3, y: belly + 5))
                p.addQuadCurve(to: CGPoint(x: half - 23, y: belly + 3),
                               control: CGPoint(x: half - 16, y: belly + 10))
                p.addQuadCurve(to: CGPoint(x: -half + 14, y: belly + 1),
                               control: CGPoint(x: 0, y: belly + 10))
                p.addQuadCurve(to: CGPoint(x: -half + 4, y: belly - 12),
                               control: CGPoint(x: -half + 4, y: belly + 3))
                p.closeSubpath()
            }
        default: break
        }
    }

    private static func face(_ c: CGContext, breed: Breed, look: Look, age: Int,
                             sleeping: Bool, pose: Pose, time: Double) {
        if breed == .cat {
            catFace(c, look: look, age: age, eyesClosed: sleeping || pose == .loaf ||
                    time.truncatingRemainder(dividingBy: 4.7) > 4.55)
            return
        }
        let faceColor = [.sheepdog, .yorkie].contains(breed) ? look.light : look.fur
        let muzzleColor = [.lab, .italianGreyhound].contains(breed) ? look.fur : look.light
        let nose = look.muzzle - 1
        if breed == .yorkie {
            pointedEar(c, fill: look.light, tip: -34)
        }
        oval(c, x: -22, y: -24, w: 45, h: 40, fill: faceColor, stroke: ink)
        switch breed {
        case .yorkie:
            path(c, fill: 0xB78056, stroke: ink, line: 1.6) { p in
                p.move(to: CGPoint(x: -17, y: -15))
                p.addQuadCurve(to: CGPoint(x: 10, y: -17), control: CGPoint(x: -4, y: -26))
                p.addLine(to: CGPoint(x: 0, y: -8))
                p.addLine(to: CGPoint(x: -3, y: -12))
                p.addLine(to: CGPoint(x: -9, y: -6))
                p.closeSubpath()
            }
        case .italianGreyhound:
            path(c, fill: look.dark, stroke: ink) { p in
                p.move(to: CGPoint(x: -14, y: -20))
                p.addQuadCurve(to: CGPoint(x: -27, y: -7), control: CGPoint(x: -35, y: -25))
                p.addQuadCurve(to: CGPoint(x: -8, y: -13), control: CGPoint(x: -19, y: 3))
                p.closeSubpath()
            }
        case .australianShepherd:
            pointedEar(c, fill: look.dark, tip: -26)
            path(c, fill: look.light) { p in
                p.move(to: CGPoint(x: 14, y: -21))
                p.addQuadCurve(to: CGPoint(x: 18, y: 3), control: CGPoint(x: 5, y: -12))
                p.addLine(to: CGPoint(x: 22, y: 2))
                p.addQuadCurve(to: CGPoint(x: 14, y: -21), control: CGPoint(x: 17, y: -11))
                p.closeSubpath()
            }
        default:
            path(c, fill: breed == .sheepdog ? look.light : look.dark, stroke: ink) { p in
                p.move(to: CGPoint(x: -9, y: -20))
                p.addCurve(to: CGPoint(x: -21, y: 9), control1: CGPoint(x: -26, y: -25), control2: CGPoint(x: -31, y: 2))
                p.addQuadCurve(to: CGPoint(x: -12, y: 7), control: CGPoint(x: -14, y: 17))
                p.addQuadCurve(to: CGPoint(x: -7, y: -15), control: CGPoint(x: -10, y: -7))
                p.closeSubpath()
            }
        }
        oval(c, x: 4, y: -3, w: look.muzzle, h: breed == .italianGreyhound ? 14 : 17,
             fill: muzzleColor, stroke: ink)
        let closed = sleeping || time.truncatingRemainder(dividingBy: 4.7) > 4.55
        if closed {
            path(c, stroke: ink, line: 1.7) { p in
                p.move(to: CGPoint(x: 4, y: -8))
                p.addQuadCurve(to: CGPoint(x: 12, y: -8), control: CGPoint(x: 8, y: -4))
            }
        } else {
            let eye: CGFloat = age == 0 ? 9 : age == 1 ? 8 : 7
            oval(c, x: 4, y: -14, w: eye, h: eye + 2, fill: ink)
            oval(c, x: 5, y: -13, w: 3, h: 3, fill: 0xFFFBEB)
        }
        if breed == .sheepdog {
            path(c, fill: look.light, stroke: ink, line: 1.45) { p in
                p.move(to: CGPoint(x: -18, y: -16))
                p.addQuadCurve(to: CGPoint(x: 18, y: -15), control: CGPoint(x: 1, y: -30))
                p.addLine(to: CGPoint(x: 15, y: -9))
                p.addLine(to: CGPoint(x: 10, y: -13))
                p.addLine(to: CGPoint(x: 3, y: -7))
                p.addLine(to: CGPoint(x: 0, y: -11))
                p.addLine(to: CGPoint(x: -9, y: -5))
                p.closeSubpath()
            }
        }
        if !sleeping { oval(c, x: -1, y: -1, w: 7, h: 5, fill: 0xDF9178) }
        oval(c, x: nose - 4, y: -4, w: 11, h: 8, fill: ink)
        oval(c, x: nose - 2, y: -3, w: 4, h: 2, fill: 0xAA8782)
        path(c, stroke: ink, line: 1.6) { p in
            p.move(to: CGPoint(x: nose, y: 5))
            p.addQuadCurve(to: CGPoint(x: nose - 8, y: 8), control: CGPoint(x: nose - 3, y: 11))
        }
        if pose == .play || pose == .eat {
            oval(c, x: nose - 5, y: 8, w: 6, h: 6, fill: 0xEA8D94, stroke: ink)
        }
        if pose == .carry {
            oval(c, x: nose - 1, y: 6, w: 13, h: 13, fill: 0xBBDA5A, stroke: ink)
            path(c, stroke: 0xFFFAEC, line: 1.4) { p in
                p.move(to: CGPoint(x: nose + 2, y: 8))
                p.addQuadCurve(to: CGPoint(x: nose + 9, y: 16), control: CGPoint(x: nose + 7, y: 10))
            }
        }
    }

    private static func catFace(_ c: CGContext, look: Look, age: Int, eyesClosed: Bool) {
        for x in [-12.0, 12.0] {
            path(c, fill: look.fur, stroke: ink) { p in
                p.move(to: CGPoint(x: x - 10, y: -12))
                p.addQuadCurve(to: CGPoint(x: x - 3, y: -31), control: CGPoint(x: x - 9, y: -33))
                p.addLine(to: CGPoint(x: x + 9, y: -15))
                p.closeSubpath()
            }
            path(c, fill: 0xD7999A) { p in
                p.move(to: CGPoint(x: x - 5, y: -17))
                p.addLine(to: CGPoint(x: x - 3, y: -26))
                p.addLine(to: CGPoint(x: x + 3, y: -17))
                p.closeSubpath()
            }
        }
        oval(c, x: -22, y: -24, w: 47, h: 37, fill: look.fur, stroke: ink)
        for x in [-5.0, 3.0, 10.0] {
            path(c, stroke: look.dark, line: 1.9) { p in
                p.move(to: CGPoint(x: x, y: -21))
                p.addQuadCurve(to: CGPoint(x: x + 2, y: -16), control: CGPoint(x: x + 2, y: -18))
            }
        }
        let eye: CGFloat = age == 0 ? 8.5 : 6.9
        for x in [-7.0, 10.0] {
            if eyesClosed {
                path(c, stroke: ink, line: 1.6) { p in
                    p.move(to: CGPoint(x: x, y: -8))
                    p.addQuadCurve(to: CGPoint(x: x + eye, y: -8), control: CGPoint(x: x + eye / 2, y: -5))
                }
            } else {
                oval(c, x: x, y: -13, w: eye, h: eye + 1.5, fill: ink)
                oval(c, x: x + 1.1, y: -12, w: 2.5, h: 2.5, fill: 0xFFF0D1)
            }
        }
        oval(c, x: 0, y: -4, w: 23, h: 14, fill: look.light)
        path(c, fill: 0xA56869, stroke: ink, line: 1.2) { p in
            p.move(to: CGPoint(x: 9, y: -2))
            p.addQuadCurve(to: CGPoint(x: 16, y: -2), control: CGPoint(x: 12.5, y: -4))
            p.addQuadCurve(to: CGPoint(x: 12.5, y: 2), control: CGPoint(x: 14, y: 1))
            p.closeSubpath()
        }
        path(c, stroke: ink, line: 1.35) { p in
            p.move(to: CGPoint(x: 12.5, y: 2))
            p.addQuadCurve(to: CGPoint(x: 7, y: 5), control: CGPoint(x: 11, y: 7))
            p.move(to: CGPoint(x: 12.5, y: 2))
            p.addQuadCurve(to: CGPoint(x: 17, y: 5), control: CGPoint(x: 15, y: 7))
            for y in [-1.0, 4.0] {
                p.move(to: CGPoint(x: 0, y: y + 3))
                p.addLine(to: CGPoint(x: -12, y: y))
                p.move(to: CGPoint(x: 22, y: y + 3))
                p.addLine(to: CGPoint(x: 32, y: y))
            }
        }
    }

    private static func pointedEar(_ c: CGContext, fill: UInt32, tip: CGFloat) {
        path(c, fill: fill, stroke: ink) { p in
            p.move(to: CGPoint(x: -20, y: -10))
            p.addQuadCurve(to: CGPoint(x: -22, y: tip), control: CGPoint(x: -27, y: tip + 1))
            p.addQuadCurve(to: CGPoint(x: -6, y: -16), control: CGPoint(x: -12, y: tip + 2))
            p.closeSubpath()
        }
        path(c, fill: 0xD6998F) { p in
            p.move(to: CGPoint(x: -20, y: -16))
            p.addLine(to: CGPoint(x: -21, y: tip + 5))
            p.addQuadCurve(to: CGPoint(x: -10, y: -17), control: CGPoint(x: -15, y: tip + 6))
            p.closeSubpath()
        }
    }

    private static func bed(_ c: CGContext, front: Bool) {
        if !front {
            oval(c, x: -58, y: -1, w: 116, h: 10, fill: 0xBBC5BB)
            round(c, rect: CGRect(x: -55, y: -28, width: 110, height: 34), radius: 17,
                  fill: 0xADC5A4, stroke: 0x42594D)
            round(c, rect: CGRect(x: -47, y: -23, width: 94, height: 24), radius: 12,
                  fill: 0xDBE5C8, stroke: 0x78927C)
            round(c, rect: CGRect(x: 15, y: -30, width: 29, height: 16), radius: 6,
                  fill: 0xF6D8A7, stroke: 0x835E50)
        } else {
            round(c, rect: CGRect(x: -55, y: -9, width: 110, height: 15), radius: 7,
                  fill: 0x87A891, stroke: 0x42594D)
            path(c, stroke: 0xBBD4AC, line: 1.5) { p in
                p.move(to: CGPoint(x: -43, y: -3))
                p.addLine(to: CGPoint(x: 43, y: -3))
            }
        }
    }

    private static func bowl(_ c: CGContext, facing: CGFloat) {
        c.saveGState()
        c.scaleBy(x: facing, y: 1)
        c.translateBy(x: 42, y: 0)
        path(c, fill: 0x63A996, stroke: ink) { p in
            p.move(to: CGPoint(x: -10, y: -1))
            p.addQuadCurve(to: CGPoint(x: 10, y: -1), control: CGPoint(x: 0, y: 3))
            p.addLine(to: CGPoint(x: 8, y: -8))
            p.addLine(to: CGPoint(x: -8, y: -8))
            p.closeSubpath()
        }
        oval(c, x: -7, y: -10, w: 14, h: 4, fill: 0xF7C683)
        c.restoreGState()
    }

    private static func color(_ rgb: UInt32) -> CGColor {
        CGColor(red: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }

    private static func oval(_ c: CGContext, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat,
                             fill: UInt32, stroke: UInt32? = nil) {
        path(c, fill: fill, stroke: stroke) { $0.addEllipse(in: CGRect(x: x, y: y, width: w, height: h)) }
    }

    private static func round(_ c: CGContext, rect: CGRect, radius: CGFloat, fill: UInt32, stroke: UInt32) {
        path(c, fill: fill, stroke: stroke, line: 1.8) {
            $0.addRoundedRect(in: rect, cornerWidth: radius, cornerHeight: radius)
        }
    }

    private static func path(_ c: CGContext, fill: UInt32? = nil, stroke: UInt32? = nil,
                             line: CGFloat = 2.3, _ make: (CGMutablePath) -> Void) {
        let path = CGMutablePath()
        make(path)
        c.addPath(path)
        c.setLineWidth(line)
        c.setLineJoin(.round)
        c.setLineCap(.round)
        if let fill { c.setFillColor(color(fill)) }
        if let stroke { c.setStrokeColor(color(stroke)) }
        c.drawPath(using: fill == nil ? .stroke : stroke == nil ? .fill : .fillStroke)
    }
}

final class PuppyCanvas: NSView {
    override var isFlipped: Bool { true }
    var coat = 0
    var breed = Breed.mixed
    var stage = 0
    var pose = Pose.idle
    var facing: CGFloat = 1
    var time = 1.0
    var phase = 0.0
    var visitor = false
    var inBed = false
    var caption = ""
    var click: (() -> Void)?
    var contextClick: (() -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { click?() }
    override func rightMouseDown(with event: NSEvent) { contextClick?() }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        PuppyArt.draw(in: context, rect: bounds, coat: coat, stage: stage, pose: pose,
                      facing: facing, time: time, phase: phase, visitor: visitor,
                      breed: breed, inBed: inBed)
        let label = caption.isEmpty ? (pose == .sleep && !inBed ? "z z" : pose == .shy ? "…" : "") : caption
        guard !label.isEmpty else { return }
        let paper = NSColor(srgbRed: 1, green: 0.98, blue: 0.93, alpha: 0.98)
        let ink = NSColor(srgbRed: 0.24, green: 0.17, blue: 0.17, alpha: 1)
        let text = NSAttributedString(string: label, attributes: [
            .font: NSFont.systemFont(ofSize: 10, weight: .semibold), .foregroundColor: ink
        ])
        let size = text.boundingRect(with: NSSize(width: 124, height: 24), options: [.usesLineFragmentOrigin]).size
        let pill = CGRect(x: bounds.midX - size.width / 2 - 6, y: 4, width: size.width + 12, height: 17)
        paper.setFill()
        NSBezierPath(roundedRect: pill, xRadius: 7, yRadius: 7).fill()
        text.draw(in: CGRect(x: pill.minX + 6, y: pill.minY + 2.5, width: size.width + 1, height: 13))
    }
}
