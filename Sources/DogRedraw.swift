import CoreGraphics
import Foundation
import ImageIO

final class DogRedraw {
    enum Mood: Int {
        case happy, happyOpen, excited, tired, curious, shy, surprised, yawn
    }

    struct Point: Decodable {
        let value: CGPoint

        init(from decoder: Decoder) throws {
            var coordinates = try decoder.unkeyedContainer()
            let x = try coordinates.decode(Double.self)
            let y = try coordinates.decode(Double.self)
            guard (0..<192).contains(x), (0..<192).contains(y), coordinates.isAtEnd else {
                throw DecodingError.dataCorruptedError(in: coordinates,
                                                        debugDescription: "Point lies outside the sprite cell")
            }
            value = CGPoint(x: x, y: y)
        }
    }

    struct Landmarks: Decodable {
        let idle: Point
        let reach: Point
        let gather: Point
        let bow: Point
        let sniff: Point
        let eyes: [Point]?
        let run: [Point]?
        let drinking: Point?
        let bowRearPaw: Point?
        let crown: Point?
    }

    private static let catalog: [String: Landmarks] = {
        guard let url = Bundle.main.url(forResource: "RedrawnDogLandmarks", withExtension: "json",
                                        subdirectory: "PetSprites"),
              let data = try? Data(contentsOf: url),
              let entries = try? JSONDecoder().decode([String: Landmarks].self, from: data) else { return [:] }
        return entries
    }()

    let landmarks: Landmarks
    private let name: String
    private let look: DogLookArt?
    private let growthArt: DogGrowthArt?
    private let atlases = NSCache<NSString, CGImage>()
    private let cells = NSCache<NSNumber, CGImage>()
    private static let steps = 6
    private static let runSteps = 12

    init?(name: String, look: DogLookArt?, growthArt: DogGrowthArt?) {
        guard let landmarks = Self.catalog[name] else { return nil }
        self.landmarks = landmarks
        self.name = name
        self.look = look
        self.growthArt = growthArt
        cells.countLimit = 60
    }

    static func landmarks(for breed: Breed, stage: Int) -> Landmarks? {
        let name = breed.rawValue
        return stage <= 0 ? catalog[name + "-puppy"] ?? catalog[name] : catalog[name]
    }

    func mood(_ mood: Mood, amount: Double) -> CGImage? {
        let columns = Self.steps
        let level = max(0, min(columns, Int((amount * Double(columns)).rounded())))
        guard level > 0 else { return nil }
        let index = mood.rawValue * columns + level - 1
        return cell(in: "moods", index: index, columns: columns, rows: 7...8)
    }

    func running(at time: Double) -> CGImage? {
        let rows = Self.runSteps / 4
        return cell(in: "run", index: runStep(at: time), columns: 4, rows: rows...rows)
    }

    func tailTurn(at phase: Double) -> CGImage? {
        let columns = 6
        let rows = 8
        let step = Int((min(1, max(0, phase)) * Double(columns * rows - 1)).rounded())
        return cell(in: "tail-turn", index: step, columns: columns, rows: rows...rows)
    }

    func runningGrip(at time: Double, frame: DogSprites.Frame) -> CGPoint {
        if time != 1, let run = landmarks.run, run.count == Self.runSteps {
            return run[runStep(at: time)].value
        }
        return (frame == .runReach ? landmarks.reach : landmarks.gather).value
    }

    private func runStep(at time: Double) -> Int {
        let cycle = (time * 3.5).truncatingRemainder(dividingBy: 1)
        return min(Self.runSteps - 1, Int((cycle < 0 ? cycle + 1 : cycle) * Double(Self.runSteps)))
    }

    private func cell(in suffix: String, index: Int, columns: Int, rows: ClosedRange<Int>) -> CGImage? {
        let offset = suffix == "tail-turn" ? 200 : suffix == "run" ? 100 : 0
        let cacheKey = NSNumber(value: offset + index)
        if let cached = cells.object(forKey: cacheKey) { return cached }
        let atlasKey = suffix as NSString
        let size = DogSprites.tile
        let atlas: CGImage
        if let cached = atlases.object(forKey: atlasKey) {
            atlas = cached
        } else {
            guard let url = Bundle.main.url(forResource: name + "-" + suffix, withExtension: "png",
                                            subdirectory: "PetSprites"),
                  let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
                  image.width == columns * size, image.height.isMultiple(of: size),
                  rows.contains(image.height / size) else { return nil }
            atlas = image
            atlases.setObject(image, forKey: atlasKey)
        }
        guard index < columns * (atlas.height / size) else { return nil }
        let bounds = CGRect(x: index % columns * size, y: index / columns * size, width: size, height: size)
        guard let original = atlas.cropping(to: bounds) else { return nil }
        let decorated = look?.apply(to: original) ?? original
        let result = growthArt?.apply(to: decorated) ?? decorated
        cells.setObject(result, forKey: cacheKey)
        return result
    }
}
