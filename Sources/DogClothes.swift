import CoreGraphics

enum DogClothes {
    private struct Fit {
        let body: CGPoint
        let width: CGFloat
        let depth: CGFloat
        let slope: CGFloat
        let crown: CGPoint

        init(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ depth: CGFloat, _ slope: CGFloat,
             _ headX: CGFloat, _ headY: CGFloat) {
            body = CGPoint(x: x, y: y)
            self.width = width
            self.depth = depth
            self.slope = slope
            crown = CGPoint(x: headX, y: headY)
        }
    }

    private static func fit(_ frame: DogSprites.Frame, for breed: Breed) -> Fit {
        if breed == .dachshund {
            switch frame {
            case .sniff, .stretch, .bow, .bowRest:
                return Fit(0.44, 0.55, 0.54, 0.57, 0.03, 0.75, 0.31)
            case .paw:
                return Fit(0.41, 0.72, 0.51, 0.44, -0.27, 0.62, 0.13)
            case .sleep, .roll:
                return Fit(0.38, 0.55, 0.49, 0.58, 0.09, 0.71, 0.27)
            default:
                return Fit(0.45, 0.73, 0.56, 0.40, 0.03, 0.80, 0.08)
            }
        }
        if breed.largeDogGait != nil {
            switch frame {
            case .bow, .bowRest, .stretch, .sniff:
                return Fit(0.36, 0.49, 0.40, 0.36, 0.52, 0.75, 0.54)
            case .paw:
                return Fit(0.43, 0.62, 0.42, 0.35, -0.43, 0.63, 0.12)
            case .sleep, .roll:
                return Fit(0.38, 0.54, 0.44, 0.52, 0.13, 0.72, 0.27)
            default:
                return Fit(0.48, 0.48, 0.40, breed == .mastiff ? 0.35 : 0.30, 0.01, 0.77, 0.09)
            }
        }
        if breed == .boxer {
            switch frame {
            case .idle, .wagDown, .wagHalfDown, .wagCenter, .wagHalfUp, .wagUp,
                 .blinkStarting, .blinkClosed, .earFlick, .mouthOpen, .carry:
                return Fit(0.37, 0.49, 0.48, 0.30, 0.04, 0.78, 0.13)
            case .runReach, .runGather:
                return Fit(0.43, 0.55, 0.44, 0.39, -0.13, 0.78, 0.16)
            case .stretch, .bow, .bowRest:
                return Fit(0.36, 0.64, 0.43, 0.34, 0.53, 0.64, 0.43)
            case .paw:
                return Fit(0.38, 0.70, 0.41, 0.33, -0.49, 0.48, 0.15)
            case .sleep:
                return Fit(0.32, 0.51, 0.45, 0.56, 0.18, 0.71, 0.23)
            case .sniff:
                return Fit(0.40, 0.47, 0.52, 0.33, 0.26, 0.85, 0.67)
            case .roll:
                return Fit(0.39, 0.67, 0.46, 0.43, -0.25, 0.79, 0.24)
            }
        }
        let hound = breed == .italianGreyhound
        let tallEars = breed == .corgi || breed == .yorkie
        switch frame {
        case .idle, .wagDown, .wagHalfDown, .wagCenter, .wagHalfUp, .wagUp,
             .blinkStarting, .blinkClosed, .earFlick, .mouthOpen, .carry:
            if hound { return Fit(0.43, 0.46, 0.47, 0.26, 0.04, 0.75, 0.13) }
            if breed == .yorkie { return Fit(0.36, 0.64, 0.49, 0.36, 0.03, 0.58, 0.24) }
            return Fit(0.39, tallEars ? 0.73 : 0.65, 0.47, 0.32, 0.02, 0.65, tallEars ? 0.29 : 0.20)
        case .runReach, .runGather:
            if hound { return Fit(0.45, 0.58, 0.45, 0.32, 0.17, 0.71, 0.18) }
            return Fit(0.39, 0.67, 0.42, 0.33, 0.13, 0.68, tallEars ? 0.32 : 0.22)
        case .stretch, .bow, .bowRest:
            if hound { return Fit(0.42, 0.51, 0.45, 0.30, 0.71, 0.74, 0.45) }
            return Fit(0.36, 0.60, 0.48, 0.37, 0.43, 0.67, tallEars ? 0.41 : 0.28)
        case .paw:
            return Fit(0.37, 0.74, 0.31, 0.37, -0.69, 0.56, tallEars ? 0.30 : 0.20)
        case .sleep:
            return Fit(0.31, 0.56, 0.47, 0.64, 0.30, 0.69, 0.28)
        case .sniff:
            return Fit(0.37, hound ? 0.37 : 0.45, 0.48, 0.30, 0.16, 0.76, 0.57)
        case .roll:
            return Fit(0.37, 0.74, 0.43, 0.38, -0.28, 0.75, 0.26)
        }
    }

    static func draw(_ wardrobe: DogWardrobe, for sprites: DogSprites, breed: Breed, stage: Int,
                     frame: DogSprites.Frame, sleepArt: DogSprites.SleepArt? = nil,
                     motionArt: CGImage? = nil, in c: CGContext) {
        guard let sprite = motionArt.flatMap(DogSprites.Silhouette.init)
                ?? sleepArt?.silhouette ?? sprites.silhouette(for: frame) else { return }
        let box = sprite.bounds
        let fit: Fit
        switch sleepArt?.pose {
        case .tightCurl: fit = Fit(0.32, 0.58, 0.44, 0.60, 0.15, 0.65, 0.25)
        case .side, .chinOnPaws, .sploot: fit = Fit(0.38, 0.52, 0.38, 0.62, 0.10, 0.72, 0.30)
        case .bellyUp: fit = Fit(0.44, 0.69, 0.37, 0.40, -0.19, 0.74, 0.25)
        default: fit = Self.fit(frame, for: breed)
        }
        let colors = wardrobe.color.fabric
        let image = sleepArt?.image ?? motionArt ?? sprites[frame]
        let tile = CGFloat(DogSprites.tile)
        let width = min(breed == .italianGreyhound ? 33 : 45, box.width * 0.31)
        let crown = crownPosition(for: breed, puppy: stage <= 0, frame: frame, fit: fit,
                                  silhouette: sprite, width: width)
        if wardrobe.sweater {
            c.saveGState()
            c.translateBy(x: 0, y: tile)
            c.scaleBy(x: 1, y: -1)
            c.clip(to: CGRect(x: 0, y: 0, width: tile, height: tile), mask: sprite.mask)
            c.scaleBy(x: 1, y: -1)
            c.translateBy(x: 0, y: -tile)
            c.addPath(sweaterArea(breed: breed, frame: frame, crown: crown, headWidth: width))
            c.clip()
            let origin = CGPoint(x: box.minX + box.width * fit.body.x, y: box.minY + box.height * fit.body.y)
            let placement = CGAffineTransform(translationX: origin.x, y: origin.y).rotated(by: fit.slope)
            sweater(in: c, shape: sprite, art: image, through: placement,
                    width: box.width * fit.width, depth: box.height * fit.depth, colors: colors)
            c.restoreGState()
        }
        if wardrobe.hat && frame != .sleep && frame != .roll {
            let upright = [.corgi, .yorkie, .blueHeelerMix].contains(breed)
            let tilt: CGFloat = frame == .sniff ? 0.37 : frame == .runReach ? -0.14 : -0.09
            c.saveGState()
            c.translateBy(x: crown.x, y: max(width * 0.62, crown.y))
            c.rotate(by: tilt)
            hat(in: c, width: width, colors: colors)
            c.restoreGState()
            if upright { showNearEar(in: c, image: image, crown: crown, width: width) }
        }
    }

    private static func sweaterArea(breed: Breed, frame: DogSprites.Frame, crown: CGPoint, headWidth: CGFloat) -> CGPath {
        let tile = CGFloat(DogSprites.tile)
        let lowered = [.stretch, .bow, .bowRest, .sniff, .sleep, .roll].contains(frame)
        let cheek = crown.x - headWidth * (breed == .yorkie || breed == .sheepdog ? 1.03 : 0.90)
        let chin = crown.y + headWidth * (frame == .carry ? 1.26 : 1.13)
        let collar = CGMutablePath()
        collar.move(to: .zero)
        collar.addLine(to: CGPoint(x: cheek, y: 0))
        if lowered {
            collar.addLine(to: CGPoint(x: cheek, y: tile))
        } else {
            collar.addLine(to: CGPoint(x: cheek, y: chin))
            collar.addQuadCurve(to: CGPoint(x: cheek + headWidth * 0.56, y: chin + headWidth * 0.44),
                                control: CGPoint(x: cheek + 1, y: chin + headWidth * 0.40))
            collar.addLine(to: CGPoint(x: cheek + headWidth * 0.56, y: tile))
        }
        collar.addLine(to: CGPoint(x: 0, y: tile))
        collar.closeSubpath()
        return collar
    }

    private static func crownPosition(for breed: Breed, puppy: Bool, frame: DogSprites.Frame, fit: Fit,
                                      silhouette: DogSprites.Silhouette, width: CGFloat) -> CGPoint {
        switch frame {
        case .idle, .wagDown, .wagHalfDown, .wagCenter, .wagHalfUp, .wagUp,
             .blinkStarting, .blinkClosed, .earFlick, .mouthOpen:
            switch breed {
            case .mixed: return puppy ? CGPoint(x: 106, y: 78) : CGPoint(x: 113, y: 55)
            case .goldenRetriever: return puppy ? CGPoint(x: 121, y: 68) : CGPoint(x: 139, y: 35)
            case .italianGreyhound: return puppy ? CGPoint(x: 117, y: 68) : CGPoint(x: 128, y: 35)
            case .lab: return puppy ? CGPoint(x: 112, y: 67) : CGPoint(x: 131, y: 36)
            case .australianShepherd: return puppy ? CGPoint(x: 110, y: 78) : CGPoint(x: 123, y: 48)
            case .sheepdog: return puppy ? CGPoint(x: 117, y: 72) : CGPoint(x: 128, y: 42)
            case .corgi: return puppy ? CGPoint(x: 111, y: 94) : CGPoint(x: 121, y: 77)
            case .pug: return puppy ? CGPoint(x: 105, y: 86) : CGPoint(x: 118, y: 63)
            case .yorkie: return CGPoint(x: 105, y: 61)
            case .boxer: return puppy ? CGPoint(x: 129, y: 72) : CGPoint(x: 139, y: 39)
            case .dachshund: return puppy ? CGPoint(x: 133, y: 99) : CGPoint(x: 140, y: 85)
            case .mastiff: return puppy ? CGPoint(x: 131, y: 66) : CGPoint(x: 144, y: 39)
            case .greatDane: return puppy ? CGPoint(x: 131, y: 49) : CGPoint(x: 139, y: 14)
            case .blueHeelerMix, .borzoi, .borderCollie:
                if let crown = DogRedraw.landmarks(for: breed, stage: puppy ? 0 : 2)?.crown?.value {
                    return crown
                }
            case .cat: break
            }
        default: break
        }
        let box = silhouette.bounds
        let x = box.minX + box.width * fit.crown.x - 2
        let estimatedY = box.minY + box.height * fit.crown.y
        // The crown drops as the dog lowers its muzzle. Seat the cuff inside the
        // nearest broad edge so it tracks the head through the animation.
        let reference = Int(estimatedY.rounded())
        let above = max(0, reference - Int(width * 0.43))
        let below = min(DogSprites.tile - 1, reference + Int(width * 0.32))
        guard above <= below else { return CGPoint(x: x, y: estimatedY) }
        let probes: [CGFloat] = [-0.23, 0, 0.23]
        let edge = (above...below).first { y in
            probes.allSatisfy { silhouette.contains(CGPoint(x: x + width * $0, y: CGFloat(y))) }
        }
        let y = edge.map { CGFloat($0) + width * 0.22 } ?? estimatedY
        return CGPoint(x: x, y: min(estimatedY + 6, max(estimatedY - 9, y)))
    }

    private static func sweater(in c: CGContext, shape silhouette: DogSprites.Silhouette,
                                art: CGImage, through placement: CGAffineTransform, width: CGFloat, depth: CGFloat,
                                colors: (light: UInt32, mid: UInt32, shade: UInt32, trim: UInt32)) {
        let x = width / 2, y = depth / 2
        func back(at column: CGFloat) -> CGPoint {
            let position = x * column
            var seam = -y * 0.66
            if silhouette.contains(CGPoint(x: position, y: 0).applying(placement)) {
                let limit = -y * 1.55
                seam = 0
                while seam > limit && silhouette.contains(CGPoint(x: position, y: seam).applying(placement)) {
                    seam -= 1.5
                }
            }
            return CGPoint(x: position, y: seam - 2.5)
        }
        let rear = back(at: -0.98)
        let shoulder = back(at: 0.69)
        let backLine = [rear, back(at: -0.55), back(at: -0.09), back(at: 0.37), shoulder]
        let chest = CGPoint(x: x * 1.02, y: y * 0.16)
        let sleeve = CGPoint(x: x * 0.57, y: y * 1.07)
        let belly = CGPoint(x: -x * 0.90, y: y * 0.74)
        let shape = CGMutablePath()
        shape.move(to: rear)
        for point in backLine.dropFirst() { shape.addLine(to: point) }
        shape.addQuadCurve(to: chest, control: CGPoint(x: x * 0.72, y: -y * 0.38))
        shape.addQuadCurve(to: sleeve, control: CGPoint(x: x * 0.67, y: y * 0.45))
        shape.addQuadCurve(to: belly, control: CGPoint(x: x * 0.02, y: y * 1.10))
        shape.addQuadCurve(to: rear, control: CGPoint(x: -x * 1.06, y: 0))
        shape.closeSubpath()
        var transform = placement
        guard let onDog = shape.copy(using: &transform) else { return }

        // The underlying sprite still contributes its shading and ink to the fabric.
        c.saveGState()
        c.addPath(onDog)
        c.clip()
        c.setFillColor(rgb(colors.mid))
        c.fill(onDog.boundingBoxOfPath)
        c.setBlendMode(.multiply)
        c.setAlpha(0.28)
        drawSprite(art, in: c)
        c.restoreGState()
        c.saveGState()
        c.concatenate(placement)
        c.addPath(shape)
        c.clip()
        c.setStrokeColor(rgb(colors.shade))
        c.setLineWidth(5.2)
        c.move(to: rear)
        c.addQuadCurve(to: belly, control: CGPoint(x: -x * 1.04, y: 0))
        c.addQuadCurve(to: sleeve, control: CGPoint(x: x * 0.02, y: y * 1.10))
        c.strokePath()
        c.setStrokeColor(rgb(colors.trim))
        c.setLineWidth(2.2)
        c.move(to: shoulder)
        c.addQuadCurve(to: chest, control: CGPoint(x: x * 0.72, y: -y * 0.38))
        c.addQuadCurve(to: sleeve, control: CGPoint(x: x * 0.67, y: y * 0.45))
        c.strokePath()
        c.setStrokeColor(rgb(colors.light))
        c.setLineWidth(2.4)
        c.setLineCap(.round)
        for row in [-0.33, 0.21] {
            for column in [-0.69, -0.39, -0.09, 0.21] {
                let a = x * column, b = y * row
                c.move(to: CGPoint(x: a, y: b - 2))
                c.addLine(to: CGPoint(x: a + 3, y: b + 2))
                c.addLine(to: CGPoint(x: a + 6, y: b - 2))
            }
        }
        c.strokePath()
        c.restoreGState()
    }

    private static func drawSprite(_ art: CGImage, in c: CGContext) {
        let tile = CGFloat(DogSprites.tile)
        c.translateBy(x: 0, y: tile)
        c.scaleBy(x: 1, y: -1)
        c.draw(art, in: CGRect(x: 0, y: 0, width: tile, height: tile))
    }

    private static func showNearEar(in c: CGContext, image: CGImage, crown: CGPoint, width: CGFloat) {
        let ear = CGMutablePath()
        ear.move(to: CGPoint(x: crown.x - width * 0.74, y: crown.y - width * 0.40))
        ear.addLine(to: CGPoint(x: crown.x - width * 0.30, y: crown.y - width * 0.26))
        ear.addQuadCurve(to: CGPoint(x: crown.x - width * 0.47, y: crown.y + width * 0.25),
                         control: CGPoint(x: crown.x - width * 0.35, y: crown.y + width * 0.07))
        ear.addLine(to: CGPoint(x: crown.x - width * 0.81, y: crown.y + width * 0.18))
        ear.closeSubpath()
        c.saveGState()
        c.addPath(ear)
        c.clip()
        drawSprite(image, in: c)
        c.restoreGState()
    }

    private static func hat(in c: CGContext, width: CGFloat,
                            colors: (light: UInt32, mid: UInt32, shade: UInt32, trim: UInt32)) {
        let r = width / 2
        let crown = CGMutablePath()
        crown.move(to: CGPoint(x: -r * 0.86, y: 0))
        crown.addQuadCurve(to: CGPoint(x: 0, y: -r * 0.96), control: CGPoint(x: -r * 0.78, y: -r * 1.0))
        crown.addQuadCurve(to: CGPoint(x: r * 0.86, y: 0), control: CGPoint(x: r * 0.79, y: -r))
        crown.closeSubpath()
        draw(crown, in: c, fill: colors.mid, stroke: colors.trim, width: 2.5)
        let cuff = CGMutablePath()
        cuff.move(to: CGPoint(x: -r * 0.88, y: -r * 0.22))
        cuff.addQuadCurve(to: CGPoint(x: r * 0.87, y: -r * 0.23), control: CGPoint(x: 0, y: -r * 0.03))
        cuff.addQuadCurve(to: CGPoint(x: r * 0.91, y: r * 0.18), control: CGPoint(x: r * 1.07, y: -r * 0.03))
        cuff.addQuadCurve(to: CGPoint(x: -r * 0.88, y: r * 0.17), control: CGPoint(x: 0, y: r * 0.38))
        cuff.addQuadCurve(to: CGPoint(x: -r * 0.88, y: -r * 0.22), control: CGPoint(x: -r * 1.08, y: -r * 0.02))
        cuff.closeSubpath()
        draw(cuff, in: c, fill: colors.shade, stroke: colors.trim, width: 2.4)
        let pom = CGPath(ellipseIn: CGRect(x: -r * 0.23, y: -r * 1.22, width: r * 0.46, height: r * 0.42),
                         transform: nil)
        draw(pom, in: c, fill: colors.light, stroke: colors.trim, width: 2.3)
    }

    private static func draw(_ path: CGPath, in c: CGContext, fill: UInt32, stroke: UInt32, width: CGFloat) {
        c.addPath(path)
        c.setFillColor(rgb(fill))
        c.setStrokeColor(rgb(stroke))
        c.setLineWidth(width)
        c.setLineJoin(.round)
        c.drawPath(using: .fillStroke)
    }

    private static func rgb(_ color: UInt32) -> CGColor {
        CGColor(red: CGFloat((color >> 16) & 255) / 255, green: CGFloat((color >> 8) & 255) / 255,
                blue: CGFloat(color & 255) / 255, alpha: 1)
    }
}
