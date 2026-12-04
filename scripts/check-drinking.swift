import AppKit
import CoreText
import ImageIO

@main
@MainActor
enum DrinkingAudit {
    static let breeds = Breed.allCases.filter { $0 != .cat }
    static let background = CGColor(red: 0.98, green: 0.96, blue: 0.92, alpha: 1)

    static func bitmap(_ width: Int, _ height: Int) -> CGContext {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }

    static func render(_ breed: Breed, stage: Int, look: DogLook = .classic, facing: CGFloat = 1,
                       elapsed: Double, reduced: Bool = false) -> CGImage {
        let c = bitmap(168, 110)
        c.setFillColor(background)
        c.fill(CGRect(x: 0, y: 0, width: 168, height: 110))
        let viewport = CGRect(x: 3, y: 4, width: 144, height: 98)
        let bowl = PuppyArt.waterBowlLayout(breed: breed, stage: stage, in: viewport)!
        let motion = DrinkingMotion(elapsed: elapsed, breed: breed, reduced: reduced)
        let canvas = DishCanvas(frame: CGRect(x: 0, y: 0, width: 34 * bowl.scale, height: 29 * bowl.scale))
        canvas.contents = .water
        canvas.bowlScale = bowl.scale
        canvas.contactAge = motion.contactAge
        c.saveGState()
        c.translateBy(x: viewport.midX + facing * bowl.forward - 17 * bowl.scale, y: 8)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        canvas.draw(canvas.bounds)
        NSGraphicsContext.restoreGraphicsState()
        c.restoreGState()
        c.translateBy(x: 0, y: 110)
        c.scaleBy(x: 1, y: -1)
        PuppyArt.draw(in: c, rect: viewport, coat: 0, stage: stage, pose: .drink, facing: facing,
                      time: reduced ? 1 : 3, phase: 0.5, visitor: false, breed: breed,
                      showsBowl: false, drinking: motion, dogLook: look)
        return c.makeImage()!
    }

    static func ink(_ title: String, at point: CGPoint, in c: CGContext) {
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica" as CFString, 12, nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0.19, alpha: 1)
        ]
        c.textPosition = point
        CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: title, attributes: attributes)), c)
    }

    static func main() {
        let paper = bitmap(600, 700)
        paper.setFillColor(background)
        paper.fill(CGRect(x: 0, y: 0, width: 600, height: 700))
        let previews: [(Breed, Int)] = [(.yorkie, 0), (.dachshund, 2), (.pug, 1), (.italianGreyhound, 2),
                                       (.boxer, 2), (.greatDane, 2)]
        let labels = ["Lowering", "Lapping", "Swallowing"]
        for (i, label) in labels.enumerated() {
            ink(label, at: CGPoint(x: 115 + i * 168, y: 683), in: paper)
        }

        var renderCount = 0
        for breed in breeds {
            let duration = DrinkingMotion.duration(for: breed)
            let interval = (duration - 1.62) / 9
            let lap = 0.54 + 0.48 * interval
            for stage in 0...2 {
                let bowl = PuppyArt.waterBowlLayout(breed: breed, stage: stage,
                                                  in: CGRect(x: 0, y: 0, width: 144, height: 98))!
                let height = PuppyArt.spriteHeightGrowth(for: breed, stage: stage)
                let mouth = 7 + (89 - bowl.mouthRow.rounded() / 2) * height
                precondition(abs(mouth - bowl.tongueLength * height - WaterBowlLayout.surface * bowl.scale) < 0.5)

                var prior = Double.infinity
                var contacts = 0
                for step in 0..<Int(duration * 600) {
                    let sample = DrinkingMotion(elapsed: Double(step) / 600, breed: breed)
                    if sample.contactAge < prior - 0.08 {
                        precondition(sample.tongue >= 0.98 && sample.lowering >= 0.98)
                        contacts += 1
                    }
                    prior = sample.contactAge
                }
                precondition(contacts == 9, "\(breed) stage \(stage): \(contacts) laps")
                let accessible = DrinkingMotion(elapsed: lap, breed: breed, reduced: true)
                precondition(accessible.lowering == 1 && accessible.tongue == 0 && accessible.contactAge.isInfinite)
                for look in [DogLook.classic, .boy, .girl] {
                    for facing: CGFloat in [-1, 1] {
                        for reduced in [false, true] {
                            let frame = render(breed, stage: stage, look: look, facing: facing, elapsed: lap, reduced: reduced)
                            precondition(frame.width == 168 && frame.height == 110)
                            renderCount += 1
                        }
                    }
                }
                for time in [0.12, 0.24, 0.36, 0.81 + 5 * interval, duration - 0.2] {
                    _ = render(breed, stage: stage, elapsed: time)
                    renderCount += 1
                }
            }
        }
        for (row, (breed, stage)) in previews.enumerated() {
            let interval = (DrinkingMotion.duration(for: breed) - 1.62) / 9
            let y = 550 - row * 110
            ink(breed.name, at: CGPoint(x: 5, y: y + 27), in: paper)
            for (i, time) in [0.27, 0.54 + 0.47 * interval, 0.81 + 5 * interval].enumerated() {
                let frame = render(breed, stage: stage, elapsed: time)
                paper.draw(frame, in: CGRect(x: 96 + i * 168, y: y, width: 168, height: 110))
                renderCount += 1
            }
        }
        let out = URL(fileURLWithPath: CommandLine.arguments[1])
        let writer = CGImageDestinationCreateWithURL(out as CFURL, "public.jpeg" as CFString, 1, nil)!
        CGImageDestinationAddImage(writer, paper.makeImage()!,
            [kCGImageDestinationLossyCompressionQuality: 0.62] as CFDictionary)
        precondition(CGImageDestinationFinalize(writer))
        print("Verified \(renderCount) native water renders across 13 breeds, 3 life stages, coat looks, both directions, and Reduce Motion.")
    }
}
