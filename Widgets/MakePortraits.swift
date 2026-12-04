import CoreGraphics
import Darwin
import Foundation
import ImageIO
import UniformTypeIdentifiers

let tile = 192
let atlasColumns = 5
let atlasRows = 4
let idleFrame = 0
let sleepFrame = 7

enum PortraitError: LocalizedError {
    case wrongArguments
    case missingAtlases
    case missingFrame(String)
    case encodingFailed(String)

    var errorDescription: String? {
        switch self {
        case .wrongArguments: return "Pass the sprite folder and the portrait output folder."
        case .missingAtlases: return "Couldn’t find any VirtualPet sprite atlases."
        case .missingFrame(let name): return "Couldn’t read a sprite frame for \(name)."
        case .encodingFailed(let name): return "Couldn’t write the widget portrait for \(name)."
        }
    }
}

func alphaBounds(of image: CGImage) -> CGRect {
    let width = image.width
    let height = image.height
    let stride = width * 4
    let fullImage = CGRect(x: 0, y: 0, width: width, height: height)
    guard let canvas = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                 bytesPerRow: stride, space: CGColorSpaceCreateDeviceRGB(),
                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
          let pixels = canvas.data?.assumingMemoryBound(to: UInt8.self) else { return fullImage }
    canvas.draw(image, in: fullImage)
    var left = width
    var top = height
    var right = 0
    var bottom = 0
    for y in 0..<height {
        for x in 0..<width where pixels[y * stride + x * 4 + 3] > 10 {
            left = min(left, x)
            top = min(top, y)
            right = max(right, x)
            bottom = max(bottom, y)
        }
    }
    guard left < right, top < bottom else { return fullImage }
    let bounds = CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)
    return bounds.insetBy(dx: -3, dy: -3).intersection(fullImage)
}

func readAtlas(at url: URL) -> CGImage? {
    guard url.pathExtension == "png",
          let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
          properties[kCGImagePropertyPixelWidth] as? Int == tile * atlasColumns,
          properties[kCGImagePropertyPixelHeight] as? Int == tile * atlasRows
    else { return nil }
    return CGImageSourceCreateImageAtIndex(source, 0, nil)
}

func writeFrame(from atlas: CGImage, index: Int, to output: URL) throws {
    let rect = CGRect(x: index % atlasColumns * tile, y: index / atlasColumns * tile, width: tile, height: tile)
    guard let frame = atlas.cropping(to: rect) else { throw PortraitError.missingFrame(output.lastPathComponent) }
    let portrait = frame.cropping(to: alphaBounds(of: frame)) ?? frame
    guard let writer = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw PortraitError.encodingFailed(output.lastPathComponent) }
    CGImageDestinationAddImage(writer, portrait, nil)
    guard CGImageDestinationFinalize(writer) else { throw PortraitError.encodingFailed(output.lastPathComponent) }
}

do {
    guard CommandLine.arguments.count == 3 else { throw PortraitError.wrongArguments }
    let sprites = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    let output = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
    let files = try FileManager.default.contentsOfDirectory(at: sprites, includingPropertiesForKeys: nil)
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    var count = 0
    for file in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
        guard let atlas = readAtlas(at: file) else { continue }
        let name = file.deletingPathExtension().lastPathComponent
        try writeFrame(from: atlas, index: idleFrame, to: output.appendingPathComponent("\(name)-idle.png"))
        try writeFrame(from: atlas, index: sleepFrame, to: output.appendingPathComponent("\(name)-sleep.png"))
        count += 2
    }
    guard count > 0 else { throw PortraitError.missingAtlases }
    print("Prepared \(count) VirtualPet widget portraits.")
} catch {
    fputs(error.localizedDescription + "\n", stderr)
    exit(1)
}
