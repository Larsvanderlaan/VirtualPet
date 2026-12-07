import CoreGraphics
import Foundation
import ImageIO

final class DogSprites {
    enum Frame: Int {
        case idle, runReach, runGather, carry, stretch, bow, paw, sleep, sniff, roll
        case wagDown, wagHalfDown, wagCenter, wagHalfUp, wagUp
        case blinkStarting, blinkClosed, earFlick, mouthOpen
        case bowRest

        static let wag: [Self] = [.wagDown, .wagHalfDown, .wagCenter, .wagHalfUp, .wagUp]
    }

    static let tile = 192
    private let frames: [CGImage]
    private let name: String
    private let breed: Breed
    private let gait: DogGait
    private let isLargeDog: Bool
    private let face: DogFace
    let drinkingMuzzle: CGPoint
    private let bowls = NSCache<NSNumber, CGImage>()
    private let toyShakeFrames = NSCache<NSNumber, CGImage>()
    private let grassFrames = NSCache<NSString, CGImage>()
    private static let loweringSteps = 16
    private let yorkieJaw: YorkieJaw?
    private let boxerPant: CGImage?
    private let lookArt: DogLookArt?
    private let growthArt: DogGrowthArt?
    private let redraw: DogRedraw?
    private let styledFrames = NSCache<NSNumber, CGImage>()
    private let restURL: URL?
    private let motionURL: URL?
    private let walkURL: URL?
    private let restAtlas = NSCache<NSString, CGImage>()
    private let restFrames = NSCache<NSNumber, SleepArt>()
    private let masks = NSCache<NSNumber, Mask>()
    private let bracingFrames = NSCache<NSNumber, CGImage>()
    private let sitFrames = NSCache<NSNumber, CGImage>()
    let sitFit: DogSitArt.Fit?
    private lazy var seatedImage = sitFit.flatMap { DogSitArt.seated(from: self[.paw], fit: $0) }
    private lazy var seatedLandmarks: DogSitArt.PoseLandmarks? = {
        guard let seatedImage, let sitFit else { return nil }
        return DogSitArt.PoseLandmarks(image: seatedImage, muzzle: sitFit.muzzle, seated: true)
    }()
    private lazy var standingLandmarks = DogSitArt.PoseLandmarks(image: self[.idle], muzzle: standingMouth, seated: false)
    private let walkAtlas = NSCache<NSString, CGImage>()
    private let walkFrames = NSCache<NSNumber, CGImage>()
    private let motionAtlas = NSCache<NSString, CGImage>()
    private let motionFrames = NSCache<NSNumber, CGImage>()

    private static let tailChaseFrames: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = 16 * 1024 * 1024
        return cache
    }()

    private static let tugJumpFrames: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = 8 * 1024 * 1024
        return cache
    }()

    private static let expressiveFrames: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = 16 * 1024 * 1024
        return cache
    }()

    private static let atlases: NSCache<NSString, DogSprites> = {
        let cache = NSCache<NSString, DogSprites>()
        cache.countLimit = 6
        return cache
    }()

    private init?(_ breed: Breed, puppy: Bool, look: DogLook, cacheName: String, growthArt: DogGrowthArt?) {
        let name = breed.rawValue + (puppy ? "-puppy" : "")
        guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "PetSprites"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let atlas = CGImageSourceCreateImageAtIndex(source, 0, nil),
              atlas.width == 5 * Self.tile, atlas.height == 4 * Self.tile else { return nil }
        self.name = cacheName
        self.breed = breed
        self.gait = breed.gait
        sitFit = DogSitArt.fit(for: breed, puppy: puppy)
        sitFrames.countLimit = 25
        bowls.countLimit = 24
        self.isLargeDog = breed.largeDogGait != nil
        yorkieJaw = breed == .yorkie ? YorkieJaw() : nil
        let styling = DogLookArt(breed: breed, puppy: puppy, look: look)
        lookArt = styling
        self.growthArt = growthArt
        let redraw = DogRedraw(name: name, look: styling, growthArt: growthArt)
        self.redraw = redraw
        guard let face = redraw.map({ DogFace(landmarks: $0.landmarks, puppy: puppy) })
                ?? DogFace(breed: breed, puppy: puppy) else { return nil }
        self.face = face
        drinkingMuzzle = redraw?.landmarks.drinking?.value ?? DrinkingArt.muzzle(for: breed, puppy: puppy)
        restURL = Bundle.main.url(forResource: name + "-rest", withExtension: "png", subdirectory: "PetSprites")
        motionURL = Bundle.main.url(forResource: name + "-motion", withExtension: "png", subdirectory: "PetSprites")
        walkURL = Bundle.main.url(forResource: name + "-walk", withExtension: "png", subdirectory: "PetSprites")
        // Boxer's last cell contains its drawn pant. Large breeds use this cell for the bow rest.
        boxerPant = breed == .boxer ? atlas.cropping(to: CGRect(
            x: 4 * Self.tile, y: 3 * Self.tile, width: Self.tile, height: Self.tile)) : nil
        let finalFrame = isLargeDog || redraw != nil ? Frame.bowRest : Frame.mouthOpen
        var sourceFrames = (0...finalFrame.rawValue).compactMap { index in
            atlas.cropping(to: CGRect(x: index % 5 * Self.tile, y: index / 5 * Self.tile,
                                      width: Self.tile, height: Self.tile))
        }
        guard sourceFrames.count == finalFrame.rawValue + 1 else { return nil }
        if breed == .italianGreyhound, let opened = face.openGreyhoundJaw(in: sourceFrames[Frame.idle.rawValue]) {
            sourceFrames[Frame.mouthOpen.rawValue] = opened
        }
        if finalFrame == .bowRest {
            frames = sourceFrames
        } else {
            let bow = sourceFrames[Frame.bow.rawValue]
            frames = sourceFrames + [DogFace.restingBow(bow) ?? bow]
        }
    }

    static func forPet(_ breed: Breed, stage: Int, look: DogLook = .classic) -> DogSprites? {
        guard breed != .cat else { return nil }
        // Yorkie growth artwork uses the same illustrated atlas at every age.
        return sprites(for: breed, puppy: breed != .yorkie && stage <= 0, stage: stage, look: look)
    }

    private static func sprites(for breed: Breed, puppy: Bool, stage: Int, look: DogLook) -> DogSprites? {
        let growth = DogGrowthArt(breed: breed, stage: stage)
        let age = growth == nil ? "" : ":age\(max(0, stage))"
        let cacheName = breed.rawValue + (puppy ? "-puppy" : "") + ":" + look.rawValue + age
        let key = cacheName as NSString
        if let cached = atlases.object(forKey: key) { return cached }
        guard let sprites = DogSprites(breed, puppy: puppy, look: look, cacheName: cacheName,
                                       growthArt: growth) else { return nil }
        atlases.setObject(sprites, forKey: key)
        return sprites
    }

    subscript(_ frame: Frame) -> CGImage {
        let original = frames[frame.rawValue]
        guard lookArt != nil || growthArt != nil else { return original }
        let key = NSNumber(value: frame.rawValue)
        if let cached = styledFrames.object(forKey: key) { return cached }
        let image = styled(original, frame: frame)
        styledFrames.setObject(image, forKey: key)
        return image
    }

    private func styled(_ image: CGImage, frame: Frame? = nil) -> CGImage {
        let decorated = lookArt?.apply(to: image, frame: redraw == nil ? frame : nil) ?? image
        return growthArt?.apply(to: decorated) ?? decorated
    }

    final class SleepArt {
        let pose: DogSleepPose
        let image: CGImage
        private let mask = NSCache<NSString, Mask>()

        init(pose: DogSleepPose, image: CGImage) {
            self.pose = pose
            self.image = image
        }

        var silhouette: Silhouette? {
            if let cached = mask.object(forKey: "silhouette") { return cached.value }
            guard let value = Silhouette(image) else { return nil }
            mask.setObject(Mask(value), forKey: "silhouette")
            return value
        }
    }

    var hasSleepAtlas: Bool { restURL != nil }

    func sleepArt(_ pose: DogSleepPose) -> SleepArt? {
        guard pose != .looseCurl, let restURL else { return nil }
        let key = NSNumber(value: pose.rawValue)
        if let cached = restFrames.object(forKey: key) { return cached }
        let atlas: CGImage
        if let cached = restAtlas.object(forKey: "rest") {
            atlas = cached
        } else {
            guard let source = CGImageSourceCreateWithURL(restURL as CFURL, nil),
                  let loaded = CGImageSourceCreateImageAtIndex(source, 0, nil),
                  loaded.width == Self.tile * DogSleepPose.allCases.count, loaded.height == Self.tile else { return nil }
            restAtlas.setObject(loaded, forKey: "rest")
            atlas = loaded
        }
        let rect = CGRect(x: pose.rawValue * Self.tile, y: 0, width: Self.tile, height: Self.tile)
        guard let image = atlas.cropping(to: rect) else { return nil }
        let art = SleepArt(pose: pose, image: styled(image))
        restFrames.setObject(art, forKey: key)
        return art
    }

    var diningMuzzle: CGPoint { face.diningMuzzle }
    var standingMouth: CGPoint { face.standingMouth }
    var drawsCarriedBall: Bool { redraw != nil }

    func bowlArt(lowering: CGFloat, mouthRow: CGFloat, opensMouth: Bool = false,
                 plantsPaws: Bool = false) -> CGImage {
        let levels = Self.loweringSteps
        let step = Int((lowering * CGFloat(levels)).rounded())
        guard step > 0 else { return self[.idle] }
        let row = Int(mouthRow.rounded())
        let options = (plantsPaws ? 2 : 0) + (opensMouth ? 1 : 0)
        let key = NSNumber(value: 4 * (row * (levels + 1) + step) + options)
        if let cached = bowls.object(forKey: key) { return cached }
        let lowered = opensMouth ? expressionArt(for: .sniff, expression: .chewing, jawStep: 5, headDown: true)
            : self[.sniff]
        guard let frame = DrinkingArt.lowering(self[.idle], from: standingMouth,
                                               to: lowered, from: drinkingMuzzle,
                                               mouthRow: CGFloat(row), amount: CGFloat(step) / CGFloat(levels),
                                               plantsPaws: plantsPaws)
        else { return lowered }
        bowls.setObject(frame, forKey: key)
        return frame
    }

    func shakingToyArt(shift: CGFloat) -> CGImage {
        let key = NSNumber(value: Int(shift))
        if let frame = toyShakeFrames.object(forKey: key) { return frame }
        let idle = self[.idle]
        // Move the muzzle and taper the motion into the neck, keeping the paws planted.
        guard let frame = DrinkingArt.lowering(idle, from: standingMouth, to: idle, from: standingMouth,
                                               mouthRow: standingMouth.y, mouthX: standingMouth.x + shift,
                                               amount: 1) else { return idle }
        toyShakeFrames.setObject(frame, forKey: key)
        return frame
    }

    func playBowArt(phase: Double, muzzle: CGPoint) -> CGImage {
        let amount = Self.expressionPulse(at: phase, opening: (0, 0.39), closing: (0.59, 1))
        let steps = 16
        let step = Int((amount * Double(steps)).rounded())
        guard step > 0 else { return self[.idle] }
        let bowed = self[.bow]
        guard step < steps else { return bowed }
        let key = "\(name):play-bow:\(step)" as NSString
        if let cached = Self.expressiveFrames.object(forKey: key) { return cached }
        // Use the breed's drawn bow and align its muzzle as the shoulders lower.
        guard let frame = DrinkingArt.lowering(self[.idle], from: standingMouth, to: bowed, from: muzzle,
                                               mouthRow: muzzle.y, amount: CGFloat(step) / CGFloat(steps),
                                               plantsPaws: true) else { return bowed }
        Self.expressiveFrames.setObject(frame, forKey: key, cost: frame.bytesPerRow * frame.height)
        return frame
    }

    func mealArt(_ motion: MealMotion, mouthRow: CGFloat) -> CGImage {
        let image = bowlArt(lowering: motion.lowering, mouthRow: mouthRow, plantsPaws: true)
        let jaw = Int((motion.jaw * 6).rounded())
        guard jaw > 0 else { return image }
        let level = Int((motion.lowering * CGFloat(Self.loweringSteps)).rounded())
        let reach = CGFloat(level) / CGFloat(Self.loweringSteps)
        let key = "\(name):meal:\(Int(mouthRow.rounded())):\(level):\(jaw)" as NSString
        if let cached = Self.expressiveFrames.object(forKey: key) { return cached }
        let mouth = CGPoint(x: standingMouth.x + reach * (drinkingMuzzle.x - standingMouth.x),
                            y: standingMouth.y + reach * (mouthRow.rounded() - standingMouth.y))
        guard let chewed = face.chewing(image, at: mouth, amount: CGFloat(jaw) / 6) else { return image }
        Self.expressiveFrames.setObject(chewed, forKey: key, cost: chewed.bytesPerRow * chewed.height)
        return chewed
    }

    func grassArt(_ motion: GrassMotion) -> CGImage {
        let level = Int((motion.amount * 16).rounded())
        let scrape = Int((motion.scrape * 8).rounded())
        let key = "\(motion.kind.rawValue):\(level):\(scrape)" as NSString
        if let cached = grassFrames.object(forKey: key) { return cached }
        let base = motion.kind == .bathroom ? self[.idle]
            : bowlArt(lowering: CGFloat(level) / 16, mouthRow: drinkingMuzzle.y)
        let image = WalkDogArt.shape(base, motion: motion, breed: breed, muzzle: drinkingMuzzle)
        grassFrames.countLimit = 70
        grassFrames.setObject(image, forKey: key)
        return image
    }

    func barkArt(at phase: Double, reduced: Bool) -> CGImage {
        let amount = Self.barkPulse(at: phase)
        if amount <= 0.02 { return self[.idle] }
        if let bark = redraw?.mood(.surprised, amount: reduced ? 1 : Double(amount)) { return bark }
        if reduced || amount >= 0.85 { return self[.mouthOpen] }
        let level = Int((amount * 8).rounded())
        let key = "\(name):bark:\(level)" as NSString
        if let cached = Self.expressiveFrames.object(forKey: key) { return cached }
        guard let frame = face.barking(self[.idle], toward: self[.mouthOpen], amount: CGFloat(level) / 8) else {
            return self[.mouthOpen]
        }
        Self.expressiveFrames.setObject(frame, forKey: key, cost: frame.bytesPerRow * frame.height)
        return frame
    }

    func art(for frame: Frame, pose: Pose, time: Double, bite: CGFloat, phase: Double = 0.5) -> CGImage {
        if let redraw, let (mood, amount) = Self.drawnMood(for: pose, frame: frame, time: time, phase: phase) {
            return redraw.mood(mood, amount: amount) ?? self[frame]
        }
        if pose == .yawn {
            let amount = time == 1 ? 1 : Self.expressionPulse(at: phase, opening: (0.08, 0.40), closing: (0.55, 0.90))
            if let yawn = redraw?.mood(.yawn, amount: amount) { return yawn }
        }
        switch pose {
        case .petting where time != 1:
            let blink: Frame = sin(time * 4) > 0.25 ? .blinkStarting : .blinkClosed
            let key = "\(name):petting:\(frame.rawValue):\(blink.rawValue)" as NSString
            if let image = Self.expressiveFrames.object(forKey: key) { return image }
            guard let blinkArt = face.addingBlink(from: frames[blink.rawValue], to: frames[frame.rawValue])
            else { return self[frame] }
            let image = styled(blinkArt, frame: frame)
            Self.expressiveFrames.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
            return image
        case .idle:
            if redraw != nil || breed == .yorkie || breed == .boxer || breed == .dachshund || isLargeDog { return self[frame] }
            return expressionArt(for: frame, expression: .neutral, jawStep: 0)
        case .shy:
            return expressionArt(for: frame, expression: .shy, jawStep: 0)
        case .happy:
            let amount = time == 1 ? 0 : Self.expressionPulse(at: phase, opening: (0.06, 0.36), closing: (0.64, 0.94))
            return expressionArt(for: frame, expression: .happy, jawStep: Int((6 * amount).rounded()))
        case .excited:
            let envelope = Self.expressionPulse(at: phase, opening: (0.03, 0.20), closing: (0.72, 0.96))
            let amount = time == 1 ? 7 : (7 + sin(time * 9)) * envelope
            return expressionArt(for: frame, expression: .excited, jawStep: Int(amount.rounded()))
        case .pant:
            let envelope = Self.expressionPulse(at: phase, opening: (0, 0.10), closing: (0.86, 1))
            let amount = time == 1 ? 6 : (6.5 + 1.5 * sin(time * 9)) * envelope
            return expressionArt(for: frame, expression: .panting, jawStep: Int(amount.rounded()))
        case .curious:
            return expressionArt(for: frame, expression: .curious, jawStep: 0)
        case .sleepy:
            return expressionArt(for: frame, expression: .sleepy, jawStep: 0)
        case .yawn:
            let amount = time == 1 ? 1 : Self.expressionPulse(at: phase, opening: (0.08, 0.40), closing: (0.55, 0.90))
            return expressionArt(for: frame, expression: .yawn, jawStep: Int((8 * amount).rounded()))
        case .lonely:
            return expressionArt(for: frame, expression: .lonely, jawStep: 0)
        case .sneeze where frame == .earFlick:
            return expressionArt(for: frame, expression: .startled, jawStep: 0)
        case .eat, .chew:
            let opened = bite > 0.44
            if pose == .eat && !opened { return self[frame] }
            return expressionArt(for: frame, expression: .chewing, jawStep: opened ? 8 : 0, headDown: pose == .eat)
        default:
            return self[frame]
        }
    }

    private func expressionArt(for frame: Frame, expression: DogExpression, jawStep: Int,
                               headDown: Bool = false) -> CGImage {
        let key = "\(name):\(frame.rawValue):\(expression.rawValue):\(jawStep):\(headDown)" as NSString
        if let image = Self.expressiveFrames.object(forKey: key) { return image }
        let blinking = frame == .blinkStarting || frame == .blinkClosed
        let original = frames[frame.rawValue]
        let usesYorkieJaw = yorkieJaw != nil && jawStep > 0 && [.happy, .excited, .panting].contains(expression)
        let drawnPant = expression == .panting && jawStep > 0
            ? boxerPant ?? (isLargeDog ? frames[Frame.mouthOpen.rawValue] : nil) : nil
        let proceduralStep = usesYorkieJaw || drawnPant != nil ? 0 : jawStep
        guard let shaped = face.draw(original, expression: expression, jawStep: proceduralStep,
                                     headDown: headDown, blinking: blinking) else { return self[frame] }
        let expressionArt: CGImage
        if usesYorkieJaw {
            expressionArt = yorkieJaw?.open(shaped, step: jawStep) ?? shaped
        } else if let drawnPant {
            expressionArt = face.barking(shaped, toward: drawnPant, amount: CGFloat(jawStep) / 8) ?? shaped
        } else {
            expressionArt = shaped
        }
        let image = styled(expressionArt, frame: frame)
        Self.expressiveFrames.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }

    private static func expressionPulse(at phase: Double, opening: (Double, Double),
                                        closing: (Double, Double)) -> Double {
        let progress = max(0, min(1, (phase - opening.0) / (opening.1 - opening.0),
                                  (closing.1 - phase) / (closing.1 - closing.0)))
        return progress * progress * (3 - 2 * progress)
    }

    private static func drawnMood(for pose: Pose, frame: Frame, time: Double, phase: Double) -> (DogRedraw.Mood, Double)? {
        let amount = time == 1 ? 1 : expressionPulse(at: phase, opening: (0, 0.20), closing: (0.77, 1))
        switch pose {
        case .happy:
            if time == 1 { return (.happy, 1) }
            if phase < 0.56 { return (.happyOpen, min(amount, (0.56 - phase) / 0.13)) }
            return (.happy, min(amount, (phase - 0.56) / 0.14))
        case .excited: return (.excited, amount)
        case .sleepy: return (.tired, amount)
        case .curious: return (.curious, amount)
        case .shy, .lonely: return (.shy, amount)
        case .pant:
            return (.happyOpen, time == 1 ? 1 : amount * (0.69 + 0.31 * sin(time * 9)))
        case .sneeze where frame == .earFlick: return (.surprised, 1)
        default: return nil
        }
    }

    private func motionStep(_ cycle: Double, count: Int) -> Int {
        let step = Int(floor(cycle * Double(count))) % count
        return (step + count) % count
    }

    func dachshundRun(cycle: Double, carrying: Bool) -> CGImage? {
        guard breed == .dachshund else { return nil }
        let index = (carrying ? 36 : 24) + motionStep(cycle, count: 12)
        return motionArt(index: index, styledAs: carrying ? .carry : .runReach)
    }

    func curlArt(step: Int) -> CGImage? {
        guard (0..<curlFrameCount).contains(step) else { return nil }
        let start = breed == .dachshund ? 48 : 2 * groundCycleLength
        let frame: Frame? = step < 2 ? .idle : step < 12 ? .sniff : nil
        return motionArt(index: start + step, styledAs: frame)
    }

    private var curlFrameCount: Int { breed.curlFrameCount }
    private var groundCycleLength: Int { breed == .dachshund || isLargeDog ? 12 : 16 }

    private var motionRows: Int {
        if breed == .dachshund { return 16 }
        return (2 * groundCycleLength + curlFrameCount) / 4
    }

    // The large breeds and Boxer have a walk and a tug cycle. The dachshund adds a
    // trot, a second trot with a fixed mouth, and the turn into its tight curl.
    private func motionArt(index: Int, styledAs frame: Frame?) -> CGImage? {
        guard let motionURL else { return nil }
        let key = NSNumber(value: index)
        if let cached = motionFrames.object(forKey: key) { return cached }
        let size = Self.tile
        let atlas: CGImage
        if let cached = motionAtlas.object(forKey: "atlas") {
            atlas = cached
        } else {
            guard let source = CGImageSourceCreateWithURL(motionURL as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
                  image.width == size * 4, image.height == size * motionRows else { return nil }
            atlas = image
            motionAtlas.setObject(image, forKey: "atlas")
        }
        let cell = CGRect(x: index % 4 * size, y: index / 4 * size, width: size, height: size)
        guard let original = atlas.cropping(to: cell) else { return nil }
        let image = styled(original, frame: frame)
        motionFrames.setObject(image, forKey: key)
        return image
    }

    func tailChaseArt(at phase: Double) -> CGImage {
        let steps = 96.0
        let index = Int((min(1, max(0, phase)) * steps).rounded())
        guard index > 0, index < Int(steps) else { return self[.idle] }
        let key = "\(name):\(index)" as NSString
        if let cached = Self.tailChaseFrames.object(forKey: key) { return cached }
        let motion = DogTailChase(breed: breed, phase: Double(index) / steps)
        let walking = motion.stepping > 0 ? walkingArt(cycle: motion.stride) : nil
        let standing = self[.idle]
        guard let bent = motion.sprite(standing: standing, walking: walking, muzzle: standingMouth) else {
            return walking ?? standing
        }
        Self.tailChaseFrames.setObject(bent, forKey: key, cost: bent.bytesPerRow * bent.height)
        return bent
    }

    func illustratedTailTurn(at phase: Double) -> CGImage? {
        guard breed == .borderCollie else { return nil }
        return redraw?.tailTurn(at: phase)
    }

    func walkingArt(cycle: Double) -> CGImage? {
        guard let walkURL else {
            return motionArt(index: motionStep(cycle, count: groundCycleLength), styledAs: .idle)
        }
        let count = 24
        let index = motionStep(cycle, count: count)
        let key = NSNumber(value: index)
        if let cached = walkFrames.object(forKey: key) { return cached }
        let size = Self.tile
        let atlas: CGImage
        if let cached = walkAtlas.object(forKey: "walk") {
            atlas = cached
        } else {
            guard let source = CGImageSourceCreateWithURL(walkURL as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
                  image.width == 4 * size, image.height == count / 4 * size else { return nil }
            atlas = image
            walkAtlas.setObject(image, forKey: "walk")
        }
        let cell = CGRect(x: index % 4 * size, y: index / 4 * size, width: size, height: size)
        guard let original = atlas.cropping(to: cell) else { return nil }
        let image = styled(original, frame: .idle)
        walkFrames.setObject(image, forKey: key)
        return image
    }

    func sittingArt(_ frame: DogSit.Frame) -> CGImage? {
        let position = Int((frame.seated * 20).rounded())
        if position == 0 { return self[.idle] }
        guard let seatedImage, let seatedLandmarks, let standingLandmarks, let sitFit else { return nil }
        let bite = Int((frame.bite * 5).rounded())
        let wag = Int((frame.wag * 3).rounded())
        if position == 20 && bite == 0 && wag == 0 { return seatedImage }
        let key = NSNumber(value: (position * 6 + bite) * 7 + wag + 3)
        if let cached = sitFrames.object(forKey: key) { return cached }
        let image: CGImage?
        if position < 20 {
            image = DogSitArt.transition(standing: self[.idle], seated: seatedImage,
                                         amount: CGFloat(position) / 20, from: standingLandmarks, to: seatedLandmarks)
        } else {
            let swish = wag == 0 ? seatedImage
                : DogSitArt.wag(seatedImage, amount: CGFloat(wag) / 3, forepaw: seatedLandmarks.forepaw) ?? seatedImage
            image = bite == 0 ? swish : face.chewing(swish, at: sitFit.muzzle, amount: CGFloat(bite) / 5)
        }
        if let image { sitFrames.setObject(image, forKey: key) }
        return image
    }

    func tugJumpArt(phase: CGFloat, rearPaw: CGPoint, muzzle: CGPoint) -> CGImage {
        let steps: CGFloat = 48
        let index = Int((phase * steps).rounded())
        let bow = self[.bow]
        guard index > 0, index < Int(steps) else { return bow }
        let key = "\(name):\(index)" as NSString
        if let cached = Self.tugJumpFrames.object(forKey: key) { return cached }
        let jump = TugJump(phase: CGFloat(index) / steps)
        guard let image = jump.sprite(bow: bow, gait: gait, rearPaw: rearPaw, muzzle: muzzle) else { return bow }
        Self.tugJumpFrames.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }

    func tugArt(_ frame: Frame, cycle: Double, fixedHeadFrom: CGFloat) -> CGImage? {
        if frame == .bow {
            let index = groundCycleLength + motionStep(cycle, count: groundCycleLength)
            if let motion = motionArt(index: index, styledAs: frame) { return motion }
        }
        let step = Int(floor(cycle * 8)) & 7
        let key = NSNumber(value: frame.rawValue * 8 + step)
        if let cached = bracingFrames.object(forKey: key) { return cached }
        let size = Self.tile
        let area = CGRect(x: 0, y: 0, width: size, height: size)
        func bitmap() -> CGContext? {
            CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        }
        guard let source = bitmap(), let result = bitmap(),
              let pixels = source.data?.assumingMemoryBound(to: UInt32.self),
              let output = result.data?.assumingMemoryBound(to: UInt32.self) else { return nil }
        source.draw(self[frame], in: area)
        guard let foot = (145..<size).reversed().first(where: { y in
            (28..<165).contains { x in pixels[y * size + x] >> 24 > 150 }
        }) else { return nil }
        let stance = (28..<165).filter { x in pixels[(foot - 5) * size + x] >> 24 > 150 }
        guard let left = stance.first, let right = stance.last else { return nil }
        let middle = Double(left + right) / 2
        let stride = Double(step) / 8 * 2 * .pi
        let reach = gait.reach * 0.62 * sin(stride)
        let lift = gait.lift * 0.65 * cos(stride)
        let bend = min(30, gait.legDepth)
        let footOffsets = (0..<size).map { x in
            let side = min(1, max(-1, (Double(x) - middle) / 9))
            // A low head in Tug stays fixed while the paws step underneath it.
            let leg = min(1, max(0, (fixedHeadFrom - Double(x)) / 9))
            return (reach * side * leg, max(0, lift * side) * leg)
        }
        result.draw(self[frame], in: area)
        for y in max(0, foot - bend + 1)..<size {
            let flex = min(1, max(0, Double(y - foot + bend) / Double(bend)))
            for x in 0..<size {
                let (reach, lift) = footOffsets[x]
                let shift = Int((reach * flex).rounded())
                let rise = Int((lift * flex).rounded())
                let sx = x - shift, sy = y + rise
                output[y * size + x] = (0..<size).contains(sx) && sy < size ? pixels[sy * size + sx] : 0
            }
        }
        guard let image = result.makeImage() else { return nil }
        bracingFrames.setObject(image, forKey: key)
        return image
    }

    struct Silhouette {
        let bounds: CGRect
        let mask: CGImage
        private let alpha: Data

        init?(_ image: CGImage) {
            let width = image.width, height = image.height
            guard let rgba = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                       bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
                  let pixels = rgba.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
            rgba.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            var alpha = Data(count: width * height)
            var left = width, right = -1, top = height, bottom = -1
            alpha.withUnsafeMutableBytes { (buffer: UnsafeMutableRawBufferPointer) in
                for y in 0..<height {
                    for x in 0..<width {
                        let opacity = pixels[(y * width + x) * 4 + 3]
                        buffer[y * width + x] = opacity
                        if opacity > 150 {
                            left = min(left, x)
                            right = max(right, x)
                            top = min(top, y)
                            bottom = max(bottom, y)
                        }
                    }
                }
            }
            var fabricMask = alpha
            fabricMask.withUnsafeMutableBytes { (buffer: UnsafeMutableRawBufferPointer) in
                for i in 0..<(width * height) {
                    let opacity = Int(buffer[i])
                    guard opacity > 0 else { continue }
                    let offset = i * 4
                    let luma = (3 * Int(pixels[offset]) + 6 * Int(pixels[offset + 1]) + Int(pixels[offset + 2]))
                        * 255 / (10 * opacity)
                    // The darkest original outline survives the tint along the dog's back.
                    let ink = min(1, max(0, Double(luma - 56) / 31))
                    buffer[i] = UInt8((Double(opacity) * ink).rounded())
                }
            }
            guard right > left, bottom > top,
                  let provider = CGDataProvider(data: fabricMask as CFData),
                  let mask = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8,
                                     bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                     bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                                     provider: provider, decode: nil, shouldInterpolate: false,
                                     intent: .defaultIntent) else { return nil }
            bounds = CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)
            self.mask = mask
            self.alpha = alpha
        }

        func contains(_ point: CGPoint) -> Bool {
            let x = Int(point.x.rounded()), y = Int(point.y.rounded())
            guard (0..<mask.width).contains(x), (0..<mask.height).contains(y) else { return false }
            return alpha[y * mask.width + x] > 155
        }
    }

    private final class Mask {
        let value: Silhouette
        init(_ value: Silhouette) { self.value = value }
    }

    func silhouette(for frame: Frame) -> Silhouette? {
        let key = NSNumber(value: frame.rawValue)
        if let cached = masks.object(forKey: key) { return cached.value }
        guard let value = Silhouette(self[frame]) else { return nil }
        masks.setObject(Mask(value), forKey: key)
        return value
    }

    static func frame(for pose: Pose, time: Double, phase: Double, visitor: Bool) -> Frame {
        let acting = (0.16...0.86).contains(phase)
        switch pose {
        case .idle, .shy, .happy: return idle(at: time, visitor: visitor)
        case .pant, .lonely, .chew, .sit: return .idle
        case .excited:
            guard time != 1 else { return .idle }
            let wag = sin(time * 2 * .pi * 3) * sin(.pi * phase)
            return Frame.wag[Int((2 + 2 * wag).rounded())]
        case .curious: return time == 1 || acting ? .earFlick : .idle
        case .sleepy: return (0.43...0.53).contains(phase) && time != 1 ? .blinkClosed : .idle
        case .yawn: return .idle
        case .spin, .tailChase: return .idle
        case .run, .play, .carryRun, .boneRun:
            return sin(time * 22) >= 0 ? .runReach : .runGather
        case .walk: return .idle
        case .carry: return .carry
        case .stretch: return acting ? .stretch : .idle
        case .bow: return acting ? .bow : .idle
        case .tug, .mealDip: return .bow
        case .chewBone: return .bowRest
        case .sneeze:
            if (0.24...0.42).contains(phase) { return .mouthOpen }
            if (0.43...0.56).contains(phase) { return .bow }
            if (0.57...0.73).contains(phase) { return .earFlick }
            return .idle
        case .bark: return barkPulse(at: phase) > 0.82 ? .mouthOpen : .idle
        case .petting:
            guard time != 1 else { return .blinkClosed }
            let wag = sin(time * 2 * .pi * 3.2)
            return Frame.wag[Int((2 + 2 * wag).rounded())]
        case .bellyRub: return .roll
        case .paw: return acting ? .paw : .idle
        case .sleep, .loaf: return .sleep
        case .eat, .drink, .sniff, .scent: return .sniff
        case .roll: return acting ? .roll : .idle
        case .pounce: return .runReach
        }
    }

    static func barkPulse(at phase: Double) -> CGFloat {
        guard (0.04...0.50).contains(phase) else { return 0 }
        let openness = min(1, (phase - 0.04) / 0.11, (0.50 - phase) / 0.20)
        return CGFloat(openness * openness * (3 - 2 * openness))
    }

    lazy var carriedBallCenter: CGPoint? = {
        if let redraw {
            let mouth = redraw.landmarks.idle.value
            return CGPoint(x: mouth.x + 5, y: mouth.y + 3)
        }
        // Find the lime-green ball drawn into the carry frame.
        let size = Self.tile
        guard let rgba = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                                   bytesPerRow: size * 4, space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let pixels = rgba.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        rgba.draw(self[.carry], in: CGRect(x: 0, y: 0, width: size, height: size))
        var bounds = CGRect.null
        for y in 70..<size {
            for x in 104..<size {
                let i = (y * size + x) * 4
                let red = Int(pixels[i]), green = Int(pixels[i + 1]), blue = Int(pixels[i + 2])
                if pixels[i + 3] > 200 && green > 115 && green - red > 10 && green - blue > 45 {
                    bounds = bounds.union(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
        return bounds.isNull ? nil : CGPoint(x: bounds.midX, y: bounds.midY)
    }()

    func runningArt(at time: Double) -> CGImage? { redraw?.running(at: time) }

    func ballCenterWhileRunning(breed: Breed, stage: Int, frame: Frame, time: Double) -> CGPoint {
        guard let redraw else { return Self.runningBallCenter(for: breed, stage: stage, frame: frame) }
        let grip = redraw.runningGrip(at: time, frame: frame)
        return CGPoint(x: (grip.x + 5) / 2 - 48, y: 96 - (grip.y + 3) / 2)
    }

    static func runningBallCenter(for breed: Breed, stage: Int, frame: Frame) -> CGPoint {
        // Ball centers in the right-facing 192-point sprites, measured from each mouth.
        let puppy = stage <= 0
        let centers: (reach: (CGFloat, CGFloat), gather: (CGFloat, CGFloat))
        switch breed {
        case .mixed: centers = puppy ? ((129, 139), (125, 136)) : ((140, 128), (133, 121))
        case .yorkie: centers = ((162, 124), (144, 102))
        case .goldenRetriever: centers = puppy ? ((137, 126), (135, 121)) : ((151, 107), (156, 104))
        case .italianGreyhound: centers = puppy ? ((151, 131), (146, 127)) : ((158, 111), (157, 102))
        case .lab: centers = puppy ? ((137, 129), (132, 127)) : ((153, 116), (144, 110))
        case .australianShepherd: centers = puppy ? ((137, 137), (126, 129)) : ((154, 120), (138, 115))
        case .sheepdog: centers = puppy ? ((140, 134), (135, 127)) : ((152, 112), (146, 107))
        case .corgi: centers = puppy ? ((135, 148), (124, 144)) : ((148, 139), (143, 135))
        case .pug: centers = puppy ? ((133, 142), (128, 138)) : ((146, 131), (136, 130))
        case .boxer: centers = puppy ? ((167, 126), (162, 111)) : ((170, 96), (162, 81))
        case .dachshund: centers = puppy ? ((158, 133), (158, 133)) : ((171, 125), (171, 125))
        case .mastiff: centers = puppy ? ((156, 99), (148, 120)) : ((161, 93), (166, 103))
        case .greatDane: centers = puppy ? ((161, 94), (142, 104)) : ((163, 95), (152, 76))
        case .blueHeelerMix, .borzoi, .borderCollie, .cat: return .zero
        }
        let (x, y) = frame == .runReach ? centers.reach : centers.gather
        return CGPoint(x: x / 2 - 48, y: 96 - y / 2)
    }

    private static func idle(at time: Double, visitor: Bool) -> Frame {
        // The desktop clock uses a fixed time for Reduce Motion.
        guard time != 1 else { return .idle }
        let moment = (time + (visitor ? 2.7 : 0)).truncatingRemainder(dividingBy: 8.4)
        let blink = min(abs(moment - 1.23), abs(moment - 5.51))
        if blink < 0.050 { return .blinkClosed }
        if blink < 0.105 { return .blinkStarting }
        if (2.0...3.85).contains(moment) {
            let progress = (moment - 2.0) / 1.85
            let wag = sin(progress * .pi * 6) * sin(progress * .pi)
            return Frame.wag[Int((2 + 2 * wag).rounded())]
        }
        if (6.02...6.16).contains(moment) { return .earFlick }
        return .idle
    }
}
