import CoreGraphics

/// Coat palettes for the two looks. The same illustrated frame supplies the
/// structure and movement for every look. A small cheek adjustment adds character.
struct DogLookArt {
    private struct Tint {
        let red: CGFloat
        let green: CGFloat
        let blue: CGFloat

        init(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) {
            self.red = red
            self.green = green
            self.blue = blue
        }
    }

    private struct Cheek {
        let centers: [CGPoint]
        let width: CGFloat
        let height: CGFloat

        // Standing, reach, gather, carry, stretch, bow, paw, curl, sniff, roll.
        init(_ points: [(CGFloat, CGFloat)], width: CGFloat, height: CGFloat) {
            centers = points.map { CGPoint(x: $0.0, y: $0.1) }
            self.width = width
            self.height = height
        }

        func center(for frame: DogSprites.Frame) -> CGPoint {
            let index = frame == .bowRest ? DogSprites.Frame.bow.rawValue : frame.rawValue
            return centers[index < centers.count ? index : 0]
        }
    }

    private let cheek: Cheek?
    private let cheekShift: CGFloat
    private let warmFur: Tint
    private let coolFur: Tint

    init?(breed: Breed, puppy: Bool, look: DogLook) {
        guard look != .classic, breed != .cat else { return nil }
        cheek = Self.profile(for: breed.rawValue, puppy: puppy)
        let boy = look == .boy
        // Sprite cells are drawn at half size. Even at the center of the
        // adjustment this is well under one desktop point for either look.
        cheekShift = boy ? 1.45 : -1.15

        switch breed.rawValue {
        case "yorkie":
            warmFur = boy ? Tint(1, -4, -6) : Tint(5, 5, 3)
            coolFur = boy ? Tint(-6, -4, -1) : Tint(5, 5, 7)
        case "sheepdog":
            warmFur = boy ? Tint(0, -3, -5) : Tint(2, 4, 6)
            coolFur = boy ? Tint(-5, -5, -1) : Tint(5, 6, 8)
        case "border-collie":
            warmFur = boy ? Tint(-2, -2, 0) : Tint(4, 3, 1)
            coolFur = boy ? Tint(-4, -3, -1) : Tint(4, 4, 5)
        case "blue-heeler-mix":
            warmFur = boy ? Tint(0, -3, -4) : Tint(4, 4, 2)
            coolFur = boy ? Tint(-4, -3, 0) : Tint(4, 4, 5)
        case "australian-shepherd":
            warmFur = boy ? Tint(1, -4, -5) : Tint(3, 4, 3)
            coolFur = boy ? Tint(-6, -5, -1) : Tint(6, 6, 7)
        case "italian-greyhound", "great-dane":
            warmFur = boy ? Tint(-5, -3, 2) : Tint(6, 4, -1)
            coolFur = boy ? Tint(-6, -2, 4) : Tint(7, 4, 0)
        case "golden-retriever", "corgi":
            warmFur = boy ? Tint(0, -6, -7) : Tint(5, 7, 7)
            coolFur = boy ? Tint(-1, -2, -3) : Tint(3, 4, 4)
        case "mixed", "lab", "dachshund":
            warmFur = boy ? Tint(-3, -5, -5) : Tint(7, 5, 3)
            coolFur = boy ? Tint(-2, -2, -1) : Tint(2, 3, 3)
        case "pug", "boxer", "mastiff":
            warmFur = boy ? Tint(0, -6, -7) : Tint(5, 6, 5)
            coolFur = Tint(0, 0, 0)
        default:
            warmFur = boy ? Tint(0, -3, -4) : Tint(4, 4, 4)
            coolFur = boy ? Tint(-3, -2, 0) : Tint(3, 3, 3)
        }
    }

    func apply(to image: CGImage, frame: DogSprites.Frame? = nil) -> CGImage {
        let width = image.width
        let height = image.height
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let canvas = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                     bytesPerRow: width * 4, space: space,
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let pixels = canvas.data?.assumingMemoryBound(to: UInt8.self) else { return image }
        canvas.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        for i in stride(from: 0, to: canvas.bytesPerRow * height, by: 4) {
            let opacity = CGFloat(pixels[i + 3])
            guard opacity > 0 else { continue }
            let alpha = opacity / 255
            let red = CGFloat(pixels[i]) / alpha
            let green = CGFloat(pixels[i + 1]) / alpha
            let blue = CGFloat(pixels[i + 2]) / alpha

            // Keep green tennis balls and pink tongues out of the coat palette.
            guard !(green > red + 2 && green > blue + 16),
                  !(red > green + 44 && blue > green - 10) else { continue }

            // Keep the ink, eyes, noses, bright glints, and white markings crisp.
            // Only the existing midtones pick up the coat color.
            let luma = 0.2126 * red + 0.7152 * green + 0.0722 * blue
            let midtone = blend((luma - 55) / 55) * (1 - blend((luma - 216) / 31))
            guard midtone > 0 else { continue }
            let warmth = blend((red - blue - 10) / 43)
            let cool = (1 - warmth) * midtone * alpha
            let warm = warmth * midtone * alpha

            func tint(_ original: UInt8, _ warmTint: CGFloat, _ coolTint: CGFloat) -> UInt8 {
                let color = CGFloat(original) + warm * warmTint + cool * coolTint
                return UInt8(min(opacity, max(0, color.rounded())))
            }

            pixels[i] = tint(pixels[i], warmFur.red, coolFur.red)
            pixels[i + 1] = tint(pixels[i + 1], warmFur.green, coolFur.green)
            pixels[i + 2] = tint(pixels[i + 2], warmFur.blue, coolFur.blue)
        }

        if let frame, let cheek { shapeCheek(cheek, frame: frame, in: canvas, pixels: pixels) }
        return canvas.makeImage() ?? image
    }

    private func blend(_ amount: CGFloat) -> CGFloat {
        let x = min(1, max(0, amount))
        return x * x * (3 - 2 * x)
    }

    private func shapeCheek(_ cheek: Cheek, frame: DogSprites.Frame, in canvas: CGContext,
                            pixels: UnsafeMutablePointer<UInt8>) {
        // Move only the rear cheek below the eyes. Keep both ear tips, the
        // eyes and the muzzle outside the patch, even when the head is down.
        let center = cheek.center(for: frame)
        let xCenter = center.x - cheek.width * 0.70
        let yCenter = center.y + cheek.height * 0.30
        let radiusX = cheek.width * 0.37
        let radiusY = cheek.height * 0.35
        let xRange = max(1, Int(xCenter - radiusX))..<min(canvas.width - 2, Int(xCenter + radiusX) + 1)
        let yRange = max(0, Int(yCenter - radiusY))..<min(canvas.height, Int(yCenter + radiusY) + 1)
        let source = Array(UnsafeBufferPointer(start: pixels, count: canvas.bytesPerRow * canvas.height))

        for y in yRange {
            let v = (CGFloat(y) - yCenter) / radiusY
            for x in xRange {
                let u = (CGFloat(x) - xCenter) / radiusX
                let weight = blend(1 - u * u - v * v)
                guard weight > 0 else { continue }
                let sample = CGFloat(x) + cheekShift * weight
                let column = Int(sample.rounded(.down))
                let t = sample - CGFloat(column)
                let row = y * canvas.bytesPerRow
                let input = row + column * 4
                let output = row + x * 4
                for channel in 0..<4 {
                    let left = CGFloat(source[input + channel])
                    let right = CGFloat(source[input + channel + 4])
                    pixels[output + channel] = UInt8((left + t * (right - left)).rounded())
                }
            }
        }
    }

    private static func profile(for breed: String, puppy: Bool) -> Cheek? {
        switch (breed, puppy) {
        case ("mixed", false):
            return Cheek([(121, 77), (120, 108), (115, 103), (116, 78), (118, 116),
                            (112, 121), (105, 80), (111, 133), (114, 131), (119, 114)],
                           width: 40, height: 34)
        case ("mixed", true):
            return Cheek([(109, 101), (109, 121), (106, 119), (112, 101), (107, 130),
                            (107, 130), (101, 109), (104, 144), (106, 146), (112, 133)],
                           width: 34, height: 30)
        case ("yorkie", _):
            return Cheek([(122, 93), (151, 115), (135, 96), (135, 102), (148, 140),
                            (142, 143), (129, 103), (113, 155), (141, 161), (130, 117)],
                           width: 44, height: 38)
        case ("golden-retriever", false):
            return Cheek([(138, 53), (132, 86), (130, 80), (138, 54), (121, 125),
                            (119, 117), (105, 74), (130, 132), (133, 141), (134, 108)],
                           width: 43, height: 36)
        case ("golden-retriever", true):
            return Cheek([(121, 85), (114, 113), (111, 108), (116, 86), (109, 130),
                            (116, 126), (101, 98), (111, 145), (119, 144), (116, 129)],
                           width: 39, height: 33)
        case ("italian-greyhound", false):
            return Cheek([(132, 47), (132, 94), (129, 89), (132, 46), (127, 105),
                            (122, 110), (102, 66), (119, 139), (144, 140), (136, 97)],
                           width: 31, height: 29)
        case ("italian-greyhound", true):
            return Cheek([(116, 80), (128, 110), (121, 103), (120, 80), (120, 111),
                            (110, 127), (98, 92), (117, 145), (132, 144), (126, 119)],
                           width: 29, height: 27)
        case ("lab", false):
            return Cheek([(134, 59), (130, 94), (123, 88), (135, 60), (116, 122),
                            (113, 115), (107, 77), (124, 133), (124, 141), (136, 105)],
                           width: 42, height: 37)
        case ("lab", true):
            return Cheek([(116, 89), (117, 116), (114, 111), (115, 90), (109, 126),
                            (105, 124), (102, 101), (111, 137), (110, 145), (115, 125)],
                           width: 39, height: 34)
        case ("australian-shepherd", false):
            return Cheek([(126, 64), (135, 98), (114, 91), (121, 65), (119, 109),
                            (118, 108), (103, 83), (121, 136), (120, 140), (126, 118)],
                           width: 43, height: 36)
        case ("australian-shepherd", true):
            return Cheek([(112, 97), (114, 114), (107, 110), (112, 97), (106, 126),
                            (106, 124), (99, 108), (108, 144), (111, 143), (113, 127)],
                           width: 37, height: 31)
        case ("sheepdog", false):
            return Cheek([(129, 61), (125, 99), (113, 91), (123, 62), (116, 114),
                            (117, 110), (98, 85), (111, 127), (119, 133), (129, 116)],
                           width: 51, height: 43)
        case ("sheepdog", true):
            return Cheek([(119, 94), (116, 117), (109, 110), (114, 94), (105, 130),
                            (108, 127), (101, 104), (107, 139), (108, 140), (115, 131)],
                           width: 45, height: 37)
        case ("corgi", false):
            return Cheek([(128, 98), (126, 127), (117, 124), (126, 99), (122, 129),
                            (119, 132), (101, 107), (119, 151), (128, 145), (116, 130)],
                           width: 39, height: 38)
        case ("corgi", true):
            return Cheek([(111, 125), (114, 136), (106, 136), (110, 126), (102, 141),
                            (105, 139), (102, 126), (110, 153), (120, 149), (111, 145)],
                           width: 35, height: 35)
        case ("pug", false):
            return Cheek([(119, 82), (122, 110), (112, 109), (120, 82), (116, 121),
                            (110, 121), (105, 96), (120, 142), (120, 148), (118, 118)],
                           width: 45, height: 35)
        case ("pug", true):
            return Cheek([(108, 104), (109, 127), (108, 122), (108, 104), (105, 141),
                            (106, 137), (99, 115), (110, 147), (111, 148), (111, 134)],
                           width: 38, height: 30)
        case ("boxer", false):
            return Cheek([(135, 60), (138, 84), (136, 75), (134, 59), (113, 110),
                            (111, 115), (99, 58), (135, 140), (139, 146), (141, 120)],
                           width: 32, height: 29)
        case ("boxer", true):
            return Cheek([(132, 93), (137, 111), (136, 101), (132, 93), (116, 120),
                            (111, 125), (104, 92), (130, 142), (137, 149), (132, 124)],
                           width: 32, height: 28)
        case ("dachshund", false):
            return Cheek([(144, 104), (144, 104), (144, 104), (144, 104), (146, 147),
                          (146, 145), (128, 106), (133, 150), (150, 150), (146, 143)],
                         width: 34, height: 28)
        case ("dachshund", true):
            return Cheek([(137, 115), (137, 115), (137, 115), (137, 115), (138, 152),
                          (138, 150), (125, 117), (127, 154), (141, 154), (138, 149)],
                         width: 32, height: 26)
        case ("mastiff", false):
            return Cheek([(147, 61), (154, 99), (142, 92), (147, 61), (150, 117),
                          (148, 112), (124, 56), (142, 142), (155, 153), (148, 130)],
                         width: 37, height: 32)
        case ("mastiff", true):
            return Cheek([(137, 78), (147, 90), (127, 109), (137, 78), (142, 128),
                          (136, 128), (120, 88), (131, 147), (138, 155), (142, 142)],
                         width: 33, height: 29)
        case ("great-dane", false):
            return Cheek([(145, 29), (148, 81), (135, 68), (145, 29), (142, 110),
                          (140, 109), (110, 38), (141, 138), (151, 150), (162, 128)],
                         width: 32, height: 26)
        case ("great-dane", true):
            return Cheek([(135, 60), (143, 80), (124, 90), (135, 60), (140, 132),
                          (135, 124), (102, 74), (130, 146), (137, 157), (150, 146)],
                         width: 29, height: 24)
        default:
            return nil
        }
    }
}
