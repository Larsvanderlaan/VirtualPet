import AppKit

enum BoneChew {
    static let duration = 8.0

    static func portion(at progress: Double) -> CGFloat {
        switch progress {
        case ..<0.21: return 1
        case ..<0.42: return 0.82
        case ..<0.63: return 0.65
        case ..<0.82: return 0.48
        case ..<0.96: return 0.30
        default: return 0
        }
    }
}

struct DogDream {
    let elapsed: Double
    private var cycle: Int { Int(elapsed / 46) }
    private var moment: Double { elapsed.truncatingRemainder(dividingBy: 46) }

    var twitch: CGFloat {
        let burst = moment - 2.9
        guard (0...0.8).contains(burst) else { return 0 }
        return CGFloat(sin(burst * .pi / 0.8) * sin(burst * .pi / 0.2) * 1.5)
    }

    func draw(in c: CGContext, bounds: CGRect, facing: CGFloat, reduced: Bool) {
        let dream = moment - 16
        if (0...5.2).contains(dream) {
            let opacity = min(1, dream / 0.4, (5.2 - dream) / 0.52)
            let center = bounds.midX + facing * 16
            let cloud = CGRect(x: center - 29, y: 3, width: 58, height: 31)
            c.saveGState()
            c.setAlpha(CGFloat(opacity))
            drawCloud(in: c, rect: cloud, facing: facing)
            c.saveGState()
            c.clip(to: cloud.insetBy(dx: 4, dy: 3))
            let t = reduced ? 1.15 : dream
            switch cycle % 3 {
            case 0:
                Self.bone(in: c, at: CGPoint(x: cloud.midX, y: cloud.midY + sin(t * 2.5) * 1.1),
                          size: 1.03, angle: -0.35 + sin(t * 2.0) * 0.09)
            case 1:
                drawFence(in: c, rect: cloud, time: t)
            default:
                drawBall(in: c, rect: cloud, time: t)
            }
            c.restoreGState()
            c.restoreGState()
        } else if (0.6...4.8).contains(moment) || (31...35.2).contains(moment) {
            let progress = reduced ? 0.45 : max(0, (moment > 30 ? moment - 31 : moment - 0.6) / 4.2)
            for index in 0..<2 {
                let step = min(1, max(0, progress * 1.4 - Double(index) * 0.34))
                let op = sin(step * .pi) * 0.65
                ("Z" as NSString).draw(at: CGPoint(x: bounds.midX + facing * (14 + step * 11) + CGFloat(index * 5),
                                                    y: 35 - step * 20 - CGFloat(index * 5)), withAttributes: [
                    .font: NSFont.systemFont(ofSize: CGFloat(9 + 4 * step), weight: .semibold),
                    .foregroundColor: NSColor(srgbRed: 0.44, green: 0.51, blue: 0.65, alpha: op)
                ])
            }
        }
    }

    private func drawCloud(in c: CGContext, rect: CGRect, facing: CGFloat) {
        let path = CGMutablePath()
        let left = rect.minX, top = rect.minY
        path.move(to: CGPoint(x: left + 11, y: top + 27))
        path.addCurve(to: CGPoint(x: left + 9, y: top + 10),
                      control1: CGPoint(x: left - 1, y: top + 26), control2: CGPoint(x: left - 1, y: top + 12))
        path.addCurve(to: CGPoint(x: left + 29, y: top + 6),
                      control1: CGPoint(x: left + 11, y: top + 1), control2: CGPoint(x: left + 23, y: top - 2))
        path.addCurve(to: CGPoint(x: left + 47, y: top + 9),
                      control1: CGPoint(x: left + 37, y: top - 2), control2: CGPoint(x: left + 47, y: top + 2))
        path.addCurve(to: CGPoint(x: left + 46, y: top + 27),
                      control1: CGPoint(x: left + 61, y: top + 9), control2: CGPoint(x: left + 63, y: top + 25))
        path.addQuadCurve(to: CGPoint(x: left + 11, y: top + 27), control: CGPoint(x: left + 31, y: top + 34))
        path.closeSubpath()
        c.setFillColor(CGColor(red: 0.98, green: 0.97, blue: 0.93, alpha: 1))
        c.setStrokeColor(CGColor(red: 0.57, green: 0.60, blue: 0.66, alpha: 1))
        c.setLineWidth(1.1)
        c.addPath(path)
        c.drawPath(using: .fillStroke)
        c.fillEllipse(in: CGRect(x: rect.midX - facing * 17 - 3, y: rect.maxY - 1, width: 5, height: 4))
        c.fillEllipse(in: CGRect(x: rect.midX - facing * 22 - 2, y: rect.maxY + 4, width: 3, height: 3))
    }

    private func drawFence(in c: CGContext, rect: CGRect, time: Double) {
        let progress = (time / 1.55).truncatingRemainder(dividingBy: 1)
        let x = rect.minX - 7 + progress * 64
        let y = rect.minY + 9 - sin(progress * .pi) * 8
        PuppyArt.draw(in: c, rect: CGRect(x: x, y: y, width: 30, height: 21), coat: 0, stage: 0,
                      pose: .pounce, facing: 1, time: time, phase: progress, visitor: false, breed: .sheepdog)
        c.setFillColor(CGColor(red: 0.61, green: 0.42, blue: 0.28, alpha: 1))
        for side in [-4.0, 4.0] {
            c.fill(CGRect(x: rect.midX + side, y: rect.minY + 17, width: 1.5, height: 10))
        }
        c.fill(CGRect(x: rect.midX - 5.5, y: rect.minY + 19, width: 12, height: 1.5))
        c.fill(CGRect(x: rect.midX - 5.5, y: rect.minY + 23, width: 12, height: 1.5))
    }

    private func drawBall(in c: CGContext, rect: CGRect, time: Double) {
        let progress = (time * 0.95).truncatingRemainder(dividingBy: 1)
        let center = CGPoint(x: rect.minX + 11 + progress * 35, y: rect.midY + 4 - sin(progress * .pi) * 6)
        let ball = CGRect(x: center.x - 4.5, y: center.y - 4.5, width: 9, height: 9)
        c.setFillColor(CGColor(red: 0.70, green: 0.77, blue: 0.32, alpha: 1))
        c.fillEllipse(in: ball)
        c.setStrokeColor(CGColor(red: 0.97, green: 0.96, blue: 0.80, alpha: 1))
        c.setLineWidth(1)
        c.move(to: CGPoint(x: center.x - 1, y: center.y - 4))
        c.addQuadCurve(to: CGPoint(x: center.x + 2, y: center.y + 3),
                       control: CGPoint(x: center.x + 4, y: center.y - 1))
        c.strokePath()
    }

    static func bone(in c: CGContext, at point: CGPoint, size: CGFloat, angle: CGFloat) {
        c.saveGState()
        c.translateBy(x: point.x, y: point.y)
        c.rotate(by: angle)
        c.scaleBy(x: size, y: size)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -6, y: -1.7))
        path.addCurve(to: CGPoint(x: -9, y: 0), control1: CGPoint(x: -9, y: -7), control2: CGPoint(x: -13, y: -3))
        path.addCurve(to: CGPoint(x: -6, y: 1.7), control1: CGPoint(x: -13, y: 3), control2: CGPoint(x: -10, y: 7))
        path.addLine(to: CGPoint(x: 6, y: 1.7))
        path.addCurve(to: CGPoint(x: 9, y: 0), control1: CGPoint(x: 9, y: 7), control2: CGPoint(x: 13, y: 3))
        path.addCurve(to: CGPoint(x: 6, y: -1.7), control1: CGPoint(x: 13, y: -3), control2: CGPoint(x: 10, y: -7))
        path.closeSubpath()
        c.setFillColor(CGColor(red: 0.98, green: 0.92, blue: 0.78, alpha: 1))
        c.setStrokeColor(CGColor(red: 0.40, green: 0.30, blue: 0.22, alpha: 1))
        c.setLineWidth(1.15)
        c.addPath(path)
        c.drawPath(using: .fillStroke)
        c.restoreGState()
    }
}
