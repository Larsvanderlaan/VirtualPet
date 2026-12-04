import AppKit
import CoreText
import ImageIO

@main
@MainActor
enum MealAudit {
    static let dogs = Breed.allCases.filter { $0 != .cat }
    static let paper = CGColor(red: 0.98, green: 0.96, blue: 0.92, alpha: 1)
    static let viewport = CGRect(x: 2, y: 6, width: 144, height: 98)

    static func context(_ width: Int, _ height: Int) -> CGContext {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }

    static func pixels(_ image: CGImage) -> Data {
        let buffer = context(image.width, image.height)
        buffer.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return Data(bytes: buffer.data!, count: buffer.bytesPerRow * buffer.height)
    }

    static func draw(_ breed: Breed, stage: Int, at time: Double, facing: CGFloat = 1,
                     look: DogLook = .classic, reduced: Bool = false, contents: DishContents = .kibble) -> CGImage {
        let c = context(160, 114)
        c.setFillColor(paper)
        c.fill(CGRect(x: 0, y: 0, width: 160, height: 114))
        let layout = PuppyArt.diningBowlLayout(contents, breed: breed, stage: stage, in: viewport)!
        let dish = DishCanvas(frame: CGRect(x: 0, y: 0, width: 34 * layout.scale, height: 29 * layout.scale))
        dish.contents = contents
        dish.bowlScale = layout.scale
        let meal = contents == .kibble ? MealMotion(elapsed: time, reduced: reduced) : nil
        let drink = contents == .water ? DrinkingMotion(elapsed: time, breed: breed, reduced: reduced) : nil
        dish.remaining = meal?.remaining ?? 0
        dish.contactAge = drink?.contactAge ?? .infinity

        c.saveGState()
        c.translateBy(x: viewport.midX + facing * layout.forward - 17 * layout.scale, y: 10)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        dish.draw(dish.bounds)
        NSGraphicsContext.restoreGraphicsState()
        c.restoreGState()
        c.translateBy(x: 0, y: 114)
        c.scaleBy(x: 1, y: -1)
        PuppyArt.draw(in: c, rect: viewport, coat: 0, stage: stage, pose: contents == .kibble ? .eat : .drink,
                      facing: facing, time: reduced ? 1 : 3, phase: 0.5, visitor: false, breed: breed,
                      showsBowl: false, drinking: drink, meal: meal, dogLook: look)
        return c.makeImage()!
    }

    static func title(_ string: String, x: Int, y: Int, in c: CGContext) {
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica" as CFString, 12, nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0.19, alpha: 1)
        ]
        c.textPosition = CGPoint(x: x, y: y)
        CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: attrs)), c)
    }

    static func main() {
        var previous = MealMotion.initialPortions
        var pickups = 0
        for frame in 0...Int(MealMotion.duration * 800) {
            let t = Double(frame) / 800
            let motion = MealMotion(elapsed: t)
            let reduced = MealMotion(elapsed: t, reduced: true)
            precondition((0...1).contains(motion.lowering) && (0...1).contains(motion.jaw))
            precondition(reduced.remaining == motion.remaining && reduced.jaw == 0)
            if motion.remaining != previous {
                precondition(motion.remaining == previous - 1 && motion.lowering > 0.99 && motion.jaw < 0.03)
                pickups += 1
            }
            previous = motion.remaining
        }
        precondition(pickups == 8 && previous == 0)
        precondition(MealMotion(elapsed: 2.30).lowering == 0 && MealMotion(elapsed: 4.75).lowering == 0)

        var renders = 0
        for breed in dogs {
            for stage in 0...2 {
                let sprites = DogSprites.forPet(breed, stage: stage)!
                let layout = PuppyArt.diningBowlLayout(.kibble, breed: breed, stage: stage, in: viewport)!
                let heightScale = PuppyArt.spriteHeightGrowth(for: breed, stage: stage)
                let biteHeight = 7 + (89 - layout.mouthRow.rounded() / 2) * heightScale
                precondition(abs(biteHeight - (DiningBowlLayout.surface + 2.8) * layout.scale) < 0.5)
                let atBite = MealMotion(elapsed: 0.465)
                let closed = MealMotion(elapsed: 0.52)
                precondition(atBite.lowering == 1 && closed.lowering == 1 && atBite.jaw > 0.9)
                let bite = sprites.mealArt(atBite, mouthRow: layout.mouthRow)
                let rest = sprites.mealArt(closed, mouthRow: layout.mouthRow)
                precondition(pixels(bite) != pixels(rest), "\(breed), age \(stage): bite did not move the muzzle")

                for look in [DogLook.classic, .boy, .girl] {
                    for facing: CGFloat in [-1, 1] {
                        for reduced in [false, true] {
                            let frame = draw(breed, stage: stage, at: 0.465, facing: facing, look: look, reduced: reduced)
                            precondition(frame.width == 160 && frame.height == 114)
                            renders += 1
                        }
                    }
                }
                for t in [0.22, 1.07, 2.30, 2.80, 4.60, 4.90] {
                    _ = draw(breed, stage: stage, at: t)
                    renders += 1
                }
                let water = PuppyArt.diningBowlLayout(.water, breed: breed, stage: stage, in: viewport)!
                let height = PuppyArt.spriteHeightGrowth(for: breed, stage: stage)
                let mouth = 7 + (89 - water.mouthRow.rounded() / 2) * height
                precondition(abs(mouth - water.tongueLength * height - DiningBowlLayout.surface * water.scale) < 0.5)
                _ = draw(breed, stage: stage, at: 0.65, facing: -1, contents: .water)
                renders += 1
            }
        }

        let samples: [(Breed, Int)] = [(.yorkie, 0), (.dachshund, 2), (.pug, 1), (.italianGreyhound, 2),
                                       (.boxer, 2), (.greatDane, 2)]
        let sheet = context(733, 704)
        sheet.setFillColor(paper)
        sheet.fill(CGRect(x: 0, y: 0, width: sheet.width, height: sheet.height))
        for (i, name) in ["Lower", "Bite", "Pause", "Finish"].enumerated() {
            title(name, x: 109 + 160 * i, y: 690, in: sheet)
        }
        for (row, (breed, stage)) in samples.enumerated() {
            let y = 570 - 114 * row
            title(breed.name, x: 5, y: y + 27, in: sheet)
            for (column, time) in [0.22, 0.465, 2.30, 4.90].enumerated() {
                let still = draw(breed, stage: stage, at: time)
                sheet.draw(still, in: CGRect(x: 92 + 160 * column, y: y, width: 160, height: 114))
                renders += 1
            }
        }
        let target = URL(fileURLWithPath: CommandLine.arguments[1])
        let writer = CGImageDestinationCreateWithURL(target as CFURL, "public.jpeg" as CFString, 1, nil)!
        CGImageDestinationAddImage(writer, sheet.makeImage()!,
                                   [kCGImageDestinationLossyCompressionQuality: 0.58] as CFDictionary)
        precondition(CGImageDestinationFinalize(writer))
        print("Verified \(renders) native meal and water renders, eight timed pickups, 13 breeds, and three life stages.")
    }
}
