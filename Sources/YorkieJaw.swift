import CoreGraphics
import Foundation
import ImageIO

struct YorkieJaw {
    private let atlas: CGImage
    private let region = CGRect(x: 104, y: 91, width: 48, height: 25)

    init?() {
        let tile = DogSprites.tile
        guard let url = Bundle.main.url(forResource: "yorkie-jaw", withExtension: "png", subdirectory: "PetSprites"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let atlas = CGImageSourceCreateImageAtIndex(source, 0, nil),
              atlas.width == 4 * tile, atlas.height == tile else { return nil }
        self.atlas = atlas
    }

    func open(_ resting: CGImage, step: Int) -> CGImage? {
        guard step > 0 else { return resting }
        let keySteps = [0, 2, 6, 8]
        guard let next = keySteps.firstIndex(where: { $0 >= step }), next > 0 else { return nil }
        let previous = next - 1
        let tile = DogSprites.tile
        func cell(_ index: Int) -> CGImage? {
            atlas.cropping(to: region.offsetBy(dx: CGFloat(index * tile), dy: 0))
        }

        guard let first = cell(previous), let second = cell(next),
              let canvas = CGContext(data: nil, width: tile, height: tile, bitsPerComponent: 8,
                                     bytesPerRow: tile * 4, space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let weight = CGFloat(step - keySteps[previous]) / CGFloat(keySteps[next] - keySteps[previous])
        let output = CGRect(x: region.minX, y: CGFloat(tile) - region.maxY,
                            width: region.width, height: region.height)
        canvas.draw(resting, in: CGRect(x: 0, y: 0, width: tile, height: tile))
        canvas.clear(output)
        canvas.setAlpha(1 - weight)
        canvas.draw(first, in: output)
        // Sum both premultiplied samples so the jaw remains opaque where the drawings overlap.
        canvas.setBlendMode(.plusLighter)
        canvas.setAlpha(weight)
        canvas.draw(second, in: output)
        return canvas.makeImage()
    }
}
