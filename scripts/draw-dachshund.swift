import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// VirtualPet's miniature dachshund. Coordinates are in a 192-point cell,
// measured down from the top, with planted paws on row 178.
private let tile = 192
private let ink: UInt32 = 0x38251F
private let coat: UInt32 = 0x51403A
private let ear: UInt32 = 0x5A4640
private let farCoat: UInt32 = 0x44342F
private let copper: UInt32 = 0xE29A51
private let farCopper: UInt32 = 0xB8753F
private let cream: UInt32 = 0xFFF0DA

private struct Shape {
    let path = CGMutablePath()

    func move(_ x: CGFloat, _ y: CGFloat) { path.move(to: CGPoint(x: x, y: y)) }
    func line(_ x: CGFloat, _ y: CGFloat) { path.addLine(to: CGPoint(x: x, y: y)) }
    func curve(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat, _ x: CGFloat, _ y: CGFloat) {
        path.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: a, y: b), control2: CGPoint(x: c, y: d))
    }
}

private func color(_ rgb: UInt32) -> CGColor {
    let components = [16, 8, 0].map { CGFloat((rgb >> $0) & 255) / 255 }
    return CGColor(red: components[0], green: components[1], blue: components[2], alpha: 1)
}

private func shape(_ c: CGContext, _ fill: UInt32? = nil, stroke: CGFloat = 0, _ draw: (Shape) -> Void) {
    let s = Shape()
    draw(s)
    c.addPath(s.path)
    c.setLineWidth(stroke)
    c.setStrokeColor(color(ink))
    if let fill {
        c.closePath()
        c.setFillColor(color(fill))
        c.drawPath(using: stroke > 0 ? .fillStroke : .fill)
    } else {
        c.strokePath()
    }
}

private func oval(_ c: CGContext, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ fill: UInt32) {
    c.setFillColor(color(fill))
    c.fillEllipse(in: CGRect(x: x, y: y, width: width, height: height))
}

private func mix(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }

private func ease(_ t: CGFloat) -> CGFloat {
    let t = min(1, max(0, t))
    return t * t * (3 - 2 * t)
}

private enum Mouth {
    case closed, open, hold, yawn
}

private func head(_ c: CGContext, x: CGFloat, y: CGFloat, tilt: CGFloat, blink: CGFloat,
                  flick: CGFloat, mouth: Mouth, puppy: Bool) {
    c.saveGState()
    c.translateBy(x: x, y: y)
    c.rotate(by: tilt)
    if puppy {
        c.scaleBy(x: 0.97, y: 1.08)
    }

    // Far ear, then the muzzle and cheek. One low-contrast plane defines the near ear.
    shape(c, farCoat, stroke: 2.1) { p in
        p.move(24, -40); p.curve(32, -38, 34, -23, 30, -14)
        p.curve(28, -8, 24, -4, 21, -10); p.curve(18, -20, 19, -35, 24, -40)
    }
    shape(c, coat, stroke: 2.3) { p in
        p.move(-8, -21); p.curve(-11, -31, -7, -40, 3, -46)
        p.curve(11, -53, 25, -54, 32, -46); p.curve(37, -41, 34, -34, 39, -31)
        p.curve(44, -27, 51, -29, 53, -25); p.curve(55, -21, 49, -16, 42, -15)
        let chin: CGFloat = mouth == .yawn ? 6 : mouth == .open ? -2 : -11
        p.curve(33, -14, 31, chin + 1, 26, chin)
        p.curve(16, chin - 1, 9, -2, 2, -8); p.curve(-5, -9, -9, -15, -8, -21)
    }
    shape(c, copper) { p in
        p.move(13, -25); p.curve(18, -30, 23, -24, 28, -24)
        p.curve(37, -26, 40, -25, 51, -25); p.curve(49, -18, 43, -16, 37, -16)
        p.curve(29, -16, 27, -12, 24, -12); p.curve(20, -12, 15, -12, 11, -16)
        p.curve(8, -19, 9, -23, 13, -25)
    }
    if mouth == .open || mouth == .yawn {
        let floor: CGFloat = mouth == .yawn ? 4 : -3
        shape(c, ink) { p in
            p.move(42, -16); p.curve(29, -20, 18, -17, 16, -14)
            p.curve(15, -9, 20, floor, 25, floor); p.curve(32, floor, 36, -13, 42, -16)
        }
        shape(c, 0xD78172) { p in
            p.move(22, floor - 2); p.curve(19, floor - 10, 27, floor - 10, 31, floor - 6)
            p.curve(29, floor - 2, 25, floor - 1, 22, floor - 2)
        }
    } else {
        shape(c, stroke: mouth == .hold ? 1.9 : 1.45) { p in
            p.move(30, -17); p.curve(35, -16, 40, -17, 46, -19)
        }
    }
    shape(c, ink) { p in
        p.move(47, -28); p.curve(54, -30, 56, -25, 53, -22)
        p.curve(50, -20, 46, -21, 45, -24); p.curve(44, -26, 45, -27, 47, -28)
    }
    oval(c, 48, -27, 3.8, 1.7, 0x7B5947)
    shape(c, copper) { p in
        p.move(13, -42); p.curve(14, -47, 23, -47, 24, -42)
        p.curve(24, -40, 21, -40, 18, -41); p.curve(16, -41, 13, -40, 13, -42)
    }
    if blink >= 0.95 {
        shape(c, stroke: 1.8) { p in p.move(14, -32); p.curve(18, -28, 23, -29, 26, -33) }
    } else {
        c.saveGState()
        c.translateBy(x: 21, y: -34)
        c.scaleBy(x: 1, y: 1 - 0.70 * blink)
        c.rotate(by: -0.19)
        oval(c, -6.1, -7.3, 11.7, 13.8, ink)
        oval(c, 0.1, -4.9, 2.9, 3.2, cream)
        c.restoreGState()
    }

    c.translateBy(x: 5, y: -42)
    c.rotate(by: flick)
    shape(c, ear, stroke: 2.35) { p in
        p.move(1, 0); p.curve(-8, -2, -20, 11, -22, 23)
        p.curve(-24, 32, -15, 44, -5, 45); p.curve(7, 47, 10, 39, 8, 25)
        p.curve(8, 17, 4, 10, 5, 5)
    }
    c.restoreGState()
}

private func limb(_ c: CGContext, joint: CGPoint, paw: CGPoint, front: Bool, far: Bool, pads: Bool = false) {
    let x = joint.x, y = joint.y, px = paw.x, py = paw.y
    let knee = mix(x, px, front ? 0.40 : 0.55) + (front ? -3 : 3)
    let bend = mix(y, py, 0.59)
    let width: CGFloat = front ? 7.8 : 9.0
    shape(c, far ? farCopper : copper, stroke: 2.15) { p in
        p.move(x - width, y); p.curve(x - width - 1, y + 5, knee - 7, bend, px - 6, py - 7)
        p.curve(px - 7, py - 3, px - 5, py - 1.1, px, py - 1.1)
        p.line(px + 8, py - 1.1); p.curve(px + 13, py - 1.1, px + 10, py - 8, px + 4, py - 9)
        p.curve(knee + 4, bend + 2, x + width, y + 4, x + width, y)
        p.curve(x + 6, y - 5, x - 6, y - 5, x - width, y)
    }
    let hem = min(bend, py - 9)
    shape(c, far ? farCoat : coat) { p in
        p.move(x - width, y); p.curve(x - width, y + 5, knee - 7, hem - 2, knee - 5, hem)
        p.curve(knee - 2, hem + 3, knee + 1, hem + 1, knee + 5, hem - 2)
        p.curve(x + width, y + 4, x + width, y - 6, x + 4, y - 5)
        p.curve(x + 1, y - 7, x - width, y - 5, x - width, y)
    }
    if pads {
        oval(c, px - 2, py - 7, 6, 3.8, 0x985C49)
        oval(c, px + 5, py - 6, 2.8, 2.1, 0x985C49)
    } else if !far {
        shape(c, stroke: 1.15) { p in p.move(px + 6, py - 2); p.curve(px + 7, py - 4, px + 5, py - 5, px + 4, py - 6) }
    }
}

private func tail(_ c: CGContext, x: CGFloat, y: CGFloat, swing: CGFloat) {
    shape(c, coat, stroke: 2.2) { p in
        p.move(x + 2, y + 1)
        p.curve(x - 12, y + 3, x - 19, y + 23 + swing * 0.54, x - 33, y + 16 + swing)
        p.curve(x - 39, y + 15 + swing, x - 37, y + 22 + swing, x - 30, y + 23 + swing)
        p.curve(x - 17, y + 27 + swing / 2, x - 7, y + 18, x + 5, y + 10)
    }
}

private enum Gait {
    case walk, trot, tug

    var contacts: CGFloat {
        switch self { case .walk: return 0.66; case .trot: return 0.53; case .tug: return 0.74 }
    }

    var distance: CGFloat {
        switch self { case .walk: return 40; case .trot: return 70; case .tug: return 24 }
    }

    var clearance: CGFloat {
        switch self { case .walk: return 6; case .trot: return 12; case .tug: return 4 }
    }

    func paw(_ cycle: CGFloat, phase: CGFloat, x: CGFloat, y: CGFloat = 178) -> CGPoint {
        let t = cycle + phase - floor(cycle + phase)
        let reach = distance * contacts / 2
        if t < contacts { return CGPoint(x: x + reach - distance * t, y: y) }
        let swing = (t - contacts) / (1 - contacts)
        return CGPoint(x: x + mix(-reach, reach, ease(swing)), y: y - clearance * sin(.pi * swing))
    }
}

private struct Pose {
    var gait: Gait?
    var cycle: CGFloat = 0
    var noseDown: CGFloat = 0
    var down: CGFloat = 0
    var tuck: CGFloat = 0
    var turn: CGFloat = 0
    var roll: CGFloat = 0
    var pawUp = false
    var wag: CGFloat = 0
    var blink: CGFloat = 0
    var flick: CGFloat = 0
    var mouth = Mouth.closed
    var ball = false
    var curl: CGFloat = 0
}

private func curledDog(_ c: CGContext) {
    shape(c, coat, stroke: 2.3) { p in
        p.move(92, 124); p.curve(67, 117, 45, 127, 38, 146)
        p.curve(29, 169, 42, 177, 66, 177); p.curve(84, 179, 93, 176, 106, 176)
        p.curve(130, 178, 151, 172, 155, 153); p.curve(163, 135, 125, 119, 92, 124)
    }
    shape(c, copper, stroke: 2.1) { p in
        p.move(111, 163); p.curve(120, 165, 138, 174, 128, 177)
        p.line(98, 177); p.curve(93, 176, 98, 167, 111, 163)
    }
    shape(c, coat, stroke: 2.1) { p in
        p.move(57, 145); p.curve(67, 135, 87, 138, 89, 150)
        p.curve(91, 157, 88, 163, 84, 166); p.curve(87, 166, 92, 169, 93, 172)
        p.curve(89, 178, 58, 178, 49, 165); p.curve(45, 160, 46, 157, 49, 154)
        p.curve(47, 161, 54, 166, 67, 167); p.curve(78, 167, 81, 170, 87, 170)
        p.curve(79, 164, 79, 162, 81, 158); p.curve(86, 147, 75, 140, 57, 145)
    }
    shape(c, farCoat, stroke: 2) { p in
        p.move(137, 124); p.curve(149, 125, 159, 139, 160, 150)
        p.curve(164, 165, 156, 173, 146, 168); p.curve(141, 164, 138, 142, 137, 124)
    }
    shape(c, coat, stroke: 2.3) { p in
        p.move(96, 139); p.curve(99, 125, 115, 115, 129, 119)
        p.curve(143, 121, 149, 131, 148, 144); p.curve(144, 157, 151, 161, 146, 169)
        p.curve(136, 179, 125, 174, 116, 168); p.curve(101, 171, 87, 155, 96, 139)
    }
    shape(c, copper) { p in
        p.move(118, 152); p.curve(122, 152, 127, 159, 132, 158)
        p.curve(137, 156, 141, 154, 144, 161); p.curve(150, 171, 138, 174, 130, 171)
        p.curve(122, 165, 118, 168, 112, 163); p.curve(108, 159, 114, 153, 118, 152)
    }
    shape(c, ear, stroke: 2.2) { p in
        p.move(116, 122); p.curve(105, 120, 91, 135, 88, 149)
        p.curve(86, 158, 89, 166, 97, 169); p.curve(107, 172, 115, 159, 114, 149)
        p.curve(113, 141, 110, 129, 116, 125)
    }
    shape(c, copper) { p in
        p.move(120, 137); p.curve(123, 132, 129, 134, 130, 137)
        p.curve(130, 141, 126, 140, 124, 139); p.curve(122, 139, 118, 140, 120, 137)
    }
    shape(c, stroke: 1.8) { p in p.move(120, 146); p.curve(124, 152, 130, 153, 134, 147) }
    oval(c, 134, 164, 13, 9.5, ink)
    oval(c, 138, 164.6, 4.2, 1.8, 0x7B5947)
    shape(c, stroke: 1.15) { p in
        p.move(106, 176); p.curve(107, 174, 106, 172, 105, 171)
        p.move(113, 177); p.curve(114, 175, 113, 173, 112, 172)
    }
}

private func dog(_ c: CGContext, _ pose: Pose, puppy: Bool) {
    c.saveGState()
    if puppy {
        c.translateBy(x: 96, y: 178)
        c.scaleBy(x: 0.84, y: 0.84)
        c.translateBy(x: -96, y: -178)
    }
    if pose.curl == 0 {
        standingDog(c, pose, puppy: puppy)
    } else {
        let settling = 1 - pose.curl
        c.translateBy(x: 96 + 4 * settling, y: 178)
        c.scaleBy(x: 1 - 0.17 * settling, y: 1 - 0.15 * settling)
        c.translateBy(x: -96, y: -178)
        curledDog(c)
    }
    c.restoreGState()
}

private func standingDog(_ c: CGContext, _ pose: Pose, puppy: Bool) {
    let squat = pose.down, tuck = pose.tuck
    let trot = pose.gait == .trot
    let running = trot ? CGFloat(1) : 0
    let rhythm = 2 * .pi * pose.cycle
    let rise = pose.gait == nil || pose.gait == .tug ? 0 : (1 + running) * cos(2 * rhythm)
    let rear = 44 + 14 * tuck
    let front = 127 - 10 * tuck
    let rump = 145 + 19 * squat + 7 * tuck + rise
    let shoulder = 141 + 13 * squat + 13 * tuck + rise
    let bounce = pose.mouth == .hold || pose.gait == .tug ? 0 : 0.8 * rise

    if pose.roll > 0 {
        c.translateBy(x: 0, y: 297)
        c.scaleBy(x: 1, y: -1)
    } else if pose.turn > 0 {
        c.translateBy(x: 96, y: 0)
        c.scaleBy(x: 1 - 0.38 * pose.turn, y: 1)
        c.translateBy(x: -96, y: 0)
    }

    let tailSwing = pose.wag + (pose.gait == nil ? 0 : sin(rhythm - 0.65) * 3.0)
    if tuck < 0.86 {
        c.saveGState()
        c.setAlpha(1 - ease((tuck - 0.4) / 0.46))
        tail(c, x: rear + 15 * tuck, y: rump - 10, swing: tailSwing - 8 * tuck)
        c.restoreGState()
    }

    func paw(_ isFront: Bool, _ isFar: Bool) -> CGPoint {
        let x = isFront ? front : rear
        let step: CGFloat = isFar ? 0.5 : 0
        let offset: CGFloat = isFront ? (isFar ? 7 : 0) : (isFar ? 10 : 0)
        let y: CGFloat = isFar ? 174 : 178
        if let gait = pose.gait {
            let phase: CGFloat = isFront ? (gait == .trot ? 0.5 : 0.74) : 0
            return gait.paw(pose.cycle, phase: phase + step, x: x + offset, y: y)
        }
        let reach: CGFloat = isFront ? 14 * squat + tuck : 6 * squat
        if pose.pawUp && isFront && !isFar { return CGPoint(x: x + 17, y: 148) }
        return CGPoint(x: x + offset + reach, y: y)
    }

    func leg(_ frontLeg: Bool, far: Bool) {
        let x = frontLeg ? front : rear
        let y = frontLeg ? shoulder : rump
        limb(c, joint: CGPoint(x: x + (far ? 9 : 0), y: y + 6),
             paw: paw(frontLeg, far), front: frontLeg, far: far, pads: pose.roll > 0)
    }

    leg(false, far: true)
    leg(true, far: true)

    // The long back remains level during grounded poses. The chest extends
    // forward of the shoulder and the rear belly has a mild tuck.
    shape(c, coat, stroke: 2.35) { p in
        p.move(rear - 13, rump + 2)
        p.curve(rear - 15, rump - 15 - tuck * 12, rear + 5, rump - 20 - tuck * 18, rear + 20, rump - 16 - tuck * 14)
        p.curve(79, mix(rump, shoulder, 0.5) - 17, front - 23, shoulder - 12 - tuck * 8, front - 13, shoulder - 19)
        p.curve(front - 5, shoulder - 25, front + 6, shoulder - 27, front + 12, shoulder - 14)
        p.curve(front + 20, shoulder + 4, front + 18, shoulder + 16, front + 5, shoulder + 21 - 8 * tuck)
        p.curve(front - 9, shoulder + 29 - 8 * tuck, 89, rump + 18 - 6 * tuck, 72, rump + 16 - 6 * tuck)
        p.curve(rear + 9, rump + 11, rear + 3, rump + 25 - 6 * tuck, rear - 7, rump + 19 - 6 * tuck)
        p.curve(rear - 10, rump + 16, rear - 12, rump + 12, rear - 13, rump + 2)
    }
    shape(c, copper) { p in
        p.move(front + 5, shoulder - 18)
        p.curve(front + 18, shoulder - 16, front + 18, shoulder + 8, front + 12, shoulder + 13)
        p.curve(front + 9, shoulder + 17, front + 2, shoulder + 18 - 6 * tuck, front - 3, shoulder + 20 - 6 * tuck)
        p.curve(front + 8, shoulder + 8, front - 4, shoulder + 9, front, shoulder + 1)
        p.curve(front + 5, shoulder - 7, front - 1, shoulder - 12, front + 5, shoulder - 18)
    }
    leg(false, far: false)
    leg(true, far: false)
    if tuck > 0 {
        c.saveGState()
        c.setAlpha(ease((tuck - 0.30) / 0.44))
        shape(c, coat, stroke: 2.15) { p in
            p.move(rear - 6, rump - 4)
            p.curve(rear - 14, rump + 1, rear - 8, 174, rear + 11, 175)
            p.curve(rear + 30, 174, rear + 37, 172, rear + 42, 175)
            p.curve(rear + 46, 180, rear + 24, 178, rear + 8, 177)
            p.curve(rear - 10, 178, rear - 20, 168, rear - 11, rump - 5)
        }
        c.restoreGState()
    }

    let dip = pose.noseDown
    let headX = mix(126, 113, dip) - 15 * tuck
    let headY = min(166, mix(136 + bounce, 151, dip) + 6 * squat + 11 * tuck)
    let tilt = 0.83 * dip - 0.07 * tuck + (pose.mouth == .hold ? 0 : 0.018 * rise)
    let flick = pose.flick - 0.26 * dip + sin(rhythm - 0.90) * (0.04 + running * 0.09)
    head(c, x: headX, y: headY, tilt: tilt, blink: pose.blink, flick: flick, mouth: pose.mouth, puppy: puppy)
    if pose.ball {
        oval(c, 161, 117, 18, 18, ink)
        oval(c, 163, 119, 14, 14, 0xABC353)
        oval(c, 167, 121, 4, 3, 0xE3F1A2)
    }
}

private func tightCurl() -> Pose {
    Pose(curl: 1)
}

private func writeAtlas(_ url: URL, columns: Int, poses: [Pose], puppy: Bool) {
    let rows = (poses.count + columns - 1) / columns
    let size = CGSize(width: columns * tile, height: rows * tile)
    let c = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.translateBy(x: 0, y: size.height)
    c.scaleBy(x: 1, y: -1)
    c.setLineCap(.round)
    c.setLineJoin(.round)
    for (index, pose) in poses.enumerated() {
        c.saveGState()
        c.translateBy(x: CGFloat(index % columns * tile), y: CGFloat(index / columns * tile))
        c.clip(to: CGRect(x: 0, y: 0, width: tile, height: tile))
        dog(c, pose, puppy: puppy)
        c.restoreGState()
    }
    let writer = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(writer, c.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(writer), "Unable to write \(url.path)")
}

guard CommandLine.arguments.count == 2 else {
    print("Usage: swift draw-dachshund.swift path/to/Resources/PetSprites")
    exit(64)
}
let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
private let bow = Pose(noseDown: 0.62, down: 0.54, mouth: .hold)
private let sniff = Pose(noseDown: 1)
private let side = Pose(noseDown: 0.70, down: 0.86, tuck: 0.47, blink: 1)
private let chin = Pose(noseDown: 0.69, down: 0.82, tuck: 0.26, blink: 1)
private let bellyUp = Pose(noseDown: 0.90, down: 0.53, roll: 1, blink: 1)
private let standing: [Pose] = [
    Pose(), Pose(gait: .trot, cycle: 0.14, mouth: .hold), Pose(gait: .trot, cycle: 0.46, mouth: .hold),
    Pose(mouth: .hold, ball: true), Pose(noseDown: 0.57, down: 0.63, mouth: .yawn), bow,
    Pose(pawUp: true, wag: -7), tightCurl(), sniff, Pose(noseDown: 0.90, down: 0.53, roll: 1),
    Pose(wag: 8), Pose(wag: 4), Pose(), Pose(wag: -5), Pose(wag: -11),
    Pose(blink: 0.56), Pose(blink: 1), Pose(flick: 0.32), Pose(mouth: .open)
]

private let walk = (0..<12).map { Pose(gait: .walk, cycle: CGFloat($0) / 12) }
private let tug = (0..<12).map { Pose(gait: .tug, cycle: CGFloat($0) / 12, noseDown: bow.noseDown, down: bow.down, mouth: .hold) }
private let trot = (0..<12).map { Pose(gait: .trot, cycle: CGFloat($0) / 12) }
private let carrying = (0..<12).map { Pose(gait: .trot, cycle: CGFloat($0) / 12, mouth: .hold) }
private let settle = (0..<16).map { index -> Pose in
    let p = CGFloat(index) / 15
    let sniff = ease(p / 0.25)
    let turn = ease((p - 0.25) / 0.58)
    let lower = ease((p - 0.38) / 0.62)
    return Pose(noseDown: sniff - 0.16 * lower, down: 0.63 * lower,
                tuck: lower, turn: 0.76 * turn + 0.44 * sin(.pi * turn),
                blink: ease((p - 0.57) / 0.25), curl: ease((p - 0.78) / 0.22))
}

for puppy in [false, true] {
    let name = puppy ? "dachshund-puppy" : "dachshund"
    writeAtlas(directory.appendingPathComponent(name + ".png"), columns: 5, poses: standing, puppy: puppy)
    writeAtlas(directory.appendingPathComponent(name + "-rest.png"), columns: 6,
               poses: [tightCurl(), tightCurl(), side, chin, bellyUp, chin], puppy: puppy)
    writeAtlas(directory.appendingPathComponent(name + "-motion.png"), columns: 4,
               poses: walk + tug + trot + carrying + settle, puppy: puppy)
}
