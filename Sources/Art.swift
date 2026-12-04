import AppKit

enum Pose {
    case idle, run, walk, sleep, eat, spin, shy, play, sniff, carry, carryRun, stretch, bow
    case paw, roll, loaf, pounce, tug, bark, petting, bellyRub, happy, pant, lonely, chew
    case sneeze, tailChase, boneRun, chewBone, mealDip, curious, sleepy, yawn, excited, drink, scent
}

struct PuppyArt {
    private static let ink: UInt32 = 0x483433
    private static let eyeInk: UInt32 = 0x34252A

    private struct Look {
        var fur: UInt32
        var dark: UInt32
        var light: UInt32
        var width: CGFloat = 68
        var depth: CGFloat = 29
        var legs: CGFloat = 13
        var head: CGFloat = 1
        var muzzle: CGFloat = 28
        var scale: CGFloat = 1
        var neck: CGFloat = 0

        static func style(_ breed: Breed, coat: Int) -> Look {
            switch breed {
            case .mixed, .corgi, .pug:
                let colors: [(UInt32, UInt32, UInt32)] = [
                    (0xC7804A, 0x8E4C35, 0xFFE5BD), (0x777184, 0x494354, 0xF2E9EB),
                    (0xB7806B, 0x774334, 0xFDE0CB), (0xD6A75B, 0x9F713F, 0xFFF1CB)
                ]
                let color = colors[min(colors.count - 1, max(0, coat))]
                return Look(fur: color.0, dark: color.1, light: color.2)
            case .yorkie:
                return Look(fur: 0x6C707D, dark: 0x494853, light: 0xE3A55E,
                            width: 52, depth: 22, legs: 10, head: 1.06, scale: 0.82)
            case .goldenRetriever:
                return Look(fur: 0xD9A057, dark: 0xA96D35, light: 0xF5CE8D,
                            width: 73, depth: 30, legs: 17, head: 1.0, muzzle: 29)
            case .italianGreyhound:
                return Look(fur: 0x8494A8, dark: 0x5C6C82, light: 0xD5DEE6,
                            width: 67, depth: 24, legs: 29, head: 0.86, scale: 0.93, neck: 12)
            case .borzoi:
                return Look(fur: 0xEEDBC3, dark: 0xB89472, light: 0xFFF2DE,
                            width: 76, depth: 29, legs: 32, head: 0.90, muzzle: 34, scale: 1.04, neck: 13)
            case .lab:
                let colors: [(UInt32, UInt32, UInt32)] = [
                    (0x79544A, 0x563730, 0xAD7F6C), (0x4F4C58, 0x32303B, 0x787480),
                    (0xA06C64, 0x774944, 0xC89B8B), (0xD7AE73, 0xA47949, 0xF8DCAC)
                ]
                let color = colors[min(colors.count - 1, max(0, coat))]
                return Look(fur: color.0, dark: color.1, light: color.2,
                            width: 75, depth: 32, legs: 17, muzzle: 33)
            case .australianShepherd:
                return Look(fur: 0x8A98AB, dark: 0x555D76, light: 0xF8F1E5,
                            width: 67, depth: 29, legs: 18, muzzle: 28)
            case .borderCollie:
                return Look(fur: 0x38383B, dark: 0x25262A, light: 0xF2ECE0,
                            width: 69, depth: 27, legs: 19, muzzle: 29)
            case .blueHeelerMix:
                return Look(fur: 0x34363C, dark: 0x26272C, light: 0xE7D6B8,
                            width: 69, depth: 29, legs: 16, muzzle: 28)
            case .sheepdog:
                return Look(fur: 0x8995A4, dark: 0x687788, light: 0xFAF1E8,
                            width: 74, depth: 34, legs: 13, head: 1.02, muzzle: 23)
            case .dachshund:
                return Look(fur: 0x503D38, dark: 0x3B2621, light: 0xDF9449,
                            width: 91, depth: 28, legs: 7, head: 0.83, muzzle: 33)
            case .mastiff:
                return Look(fur: 0xD9AE7C, dark: 0x573C31, light: 0xF0C89D,
                            width: 77, depth: 34, legs: 19, head: 1.10, muzzle: 17, neck: 6)
            case .greatDane:
                return Look(fur: 0x828396, dark: 0x514D59, light: 0xA4A5B3,
                            width: 72, depth: 28, legs: 34, head: 0.90, muzzle: 30, neck: 14)
            case .boxer:
                return Look(fur: 0xC68143, dark: 0x764729, light: 0xF5E2C7,
                            width: 69, depth: 30, legs: 22, head: 1, muzzle: 24, neck: 6)
            case .cat:
                let colors: [(UInt32, UInt32, UInt32)] = [
                    (0xD39459, 0x966140, 0xF8DDB4), (0x8A91A5, 0x57617C, 0xECDCE2),
                    (0xB98C76, 0x78584A, 0xF5DED1), (0xAF9B71, 0x7F704F, 0xFFF1D3)
                ]
                let color = colors[min(colors.count - 1, max(0, coat))]
                return Look(fur: color.0, dark: color.1, light: color.2,
                            width: 60, depth: 25, legs: 13, head: 0.94, muzzle: 14, scale: 0.92)
            }
        }
    }

    static func draw(in context: CGContext, rect: CGRect, coat: Int, stage: Int, pose: Pose,
                     facing: CGFloat, time: Double, phase: Double, visitor: Bool,
                     breed: Breed = .mixed, inBed: Bool = false,
                     bedDecoration: BedDecoration = BedDecoration(), wardrobe: DogWardrobe = DogWardrobe(),
                     showsBowl: Bool = true, tugShift: CGFloat = 0, tugStep: Double? = nil,
                     tugStance: TugStance? = nil, tugResting: Bool = false,
                     bite: CGFloat = 0, diningDip: CGFloat = 0, drinking: DrinkingMotion? = nil,
                     meal: MealMotion? = nil,
                     dreamTwitch: CGFloat = 0, rest: DogRest.Motion? = nil,
                     walkStep: Double? = nil, holdsLetter: Bool = false, dogLook: DogLook = .classic,
                     onSharedCushion: Bool = false, bedNudge: CGFloat = 0, house: DogHouse.Motion? = nil,
                     showsGround: Bool = true, turnProgress: CGFloat? = nil,
                     leashOpacity: CGFloat = 0, grassMotion: GrassMotion? = nil,
                     playToy: DogToy? = nil, toyGesture: ToyGesture? = nil) {
        if let sprites = DogSprites.forPet(breed, stage: stage, look: dogLook) {
            if inBed && bedDecoration.style == .house {
                drawHouse(sprites, in: context, rect: rect, breed: breed, stage: stage, facing: facing, time: time,
                          decoration: bedDecoration, wardrobe: wardrobe, motion: house ?? .settled(elapsed: 0))
                return
            }
            drawDog(sprites, breed: breed, in: context, rect: rect, stage: stage, pose: pose,
                    facing: facing, time: time, phase: phase, visitor: visitor, inBed: inBed,
                    bedDecoration: bedDecoration, wardrobe: wardrobe, showsBowl: showsBowl, tugShift: tugShift, tugStep: tugStep,
                    tugStance: tugStance, tugResting: tugResting,
                    bite: bite, diningDip: diningDip, drinking: drinking, meal: meal,
                    dreamTwitch: dreamTwitch, rest: rest,
                    walkStep: walkStep, holdsLetter: holdsLetter,
                    onSharedCushion: onSharedCushion, bedNudge: bedNudge, showsGround: showsGround, turnProgress: turnProgress,
                    leashOpacity: leashOpacity, grassMotion: grassMotion, playToy: playToy, toyGesture: toyGesture)
            return
        }
        let look = Look.style(breed, coat: coat)
        let chase = pose == .tailChase && breed != .cat && time != 1 ? DogTailChase(breed: breed, phase: phase) : nil
        let age = min(2, max(0, stage))
        let grow: CGFloat = [0.84, 0.94, 1.02][age] * look.scale
        let head: CGFloat = [1.10, 1.03, 0.98][age] * look.head
        let adultLegs: CGFloat = [0.72, 0.92, 1.11][age] * look.legs
        let half: CGFloat = [0.45, 0.49, 0.52][age] * look.width
        let scale = min(rect.width / 120, rect.height / 98)
        let sleeping = pose == .sleep
        let tucked = sleeping || pose == .loaf
        let legs = tucked ? CGFloat(7) : adultLegs
        let belly = -legs - 5
        let top = belly - look.depth
        let lively = pose == .run || pose == .play || pose == .carryRun || pose == .walk
        let step = lively ? CGFloat(sin(time * 14)) : 0
        let hop = pose == .pounce ? CGFloat(sin(Double.pi * phase)) * 12
            : [.play, .spin].contains(pose) ? abs(CGFloat(sin(Double.pi * 2 * phase))) * 9 : 0
        let spin = pose == .spin ? CGFloat(cos(phase * .pi * 4)) : 1
        let side = (chase?.yaw ?? spin) < 0 ? -facing : facing
        let breath = sleeping ? CGFloat(sin(time * 2)) * 0.018 : 0
        let restingHeight: CGFloat = sleeping ? 0.68 : tucked ? 0.70 : pose == .pounce ? 0.82 : 1
        let stretch: CGFloat = pose == .tug ? 0.8
            : pose == .stretch || pose == .bow || pose == .scent ? CGFloat(sin(.pi * phase)) : 0
        let shoulderDrop = stretch * (4 + adultLegs * 0.61)
        let torsoSlope = shoulderDrop / (2 * half)
        let yawn: CGFloat = pose == .stretch ? max(0, (stretch - 0.74) / 0.26) : 0

        context.saveGState()
        context.translateBy(x: rect.midX, y: rect.maxY - 11 * scale)
        context.scaleBy(x: scale, y: scale)
        if inBed {
            bed(context, decoration: bedDecoration, front: false)
        } else if showsGround {
            context.saveGState()
            context.setAlpha(0.18)
            oval(context, x: -half * grow, y: -3, w: half * grow * 2, h: 9, fill: ink)
            context.restoreGState()
        }
        if pose == .eat && showsBowl { bowl(context, facing: facing) }

        context.saveGState()
        let bob = lively ? abs(step) * 3 : sleeping ? 0 : CGFloat(sin(time * 3)) * 0.7
        let chaseOffset = chase?.offset ?? .zero
        context.translateBy(x: chaseOffset.x * facing,
                            y: chaseOffset.y - (hop + bob) + (inBed ? -8 : 0) + (pose == .eat && time != 1 ? bite : 0))
        let isNamedDogBreed = breed != .mixed && breed != .cat
        if pose == .roll || pose == .bellyRub {
            let pivot: CGFloat = isNamedDogBreed ? 36 : 29
            let curl: CGFloat = isNamedDogBreed ? 0.62 : 0.78
            context.translateBy(x: 0, y: -pivot)
            context.scaleBy(x: curl, y: curl)
            context.rotate(by: pose == .bellyRub ? .pi : CGFloat(phase) * .pi * 2)
            context.translateBy(x: 0, y: pivot)
        }
        let bounce = look.neck > 0 ? abs(step) : 0
        let jumpScale = isNamedDogBreed ? 1 - (hop + bounce) / 73 : 1
        context.scaleBy(x: side * (chase?.width ?? max(0.23, abs(spin))) * grow * jumpScale,
                        y: grow * jumpScale * (restingHeight + breath))

        tail(context, breed: breed, look: look, x: -half + 3, y: top + 9 + torsoSlope * 3,
             wag: sleeping ? -0.42 : CGFloat(sin(time * (lively ? 19 : 8))) * 0.26)
        if !tucked {
            let placement: [CGFloat] = isNamedDogBreed ? [-0.54, 0.49, -0.74, 0.70] : [-0.70, -0.29, 0.34, 0.72]
            let stride: CGFloat = look.neck > 0 ? 8 : 5
            for (index, position) in placement.enumerated() {
                let x = position * half
                let forward = isNamedDogBreed ? index == 0 || index == 3 : index.isMultiple(of: 2)
                let footPhase = (chase?.stride ?? 0) * 2 * .pi - Double(index) * .pi / 2
                let turningStep = (chase?.stepping ?? 0) * CGFloat(sin(footPhase)) * stride
                let swing = step * (forward ? stride : -stride) + turningStep
                let reaching = pose == .paw && index == 3
                let lift = reaching ? CGFloat(13) : max(0, swing * 0.7)
                let foot = x + swing + (reaching ? 8 : 0) + stretch * (position > 0 ? 20 : -7)
                let legTop = belly - 8 + torsoSlope * (x + half)
                let far = isNamedDogBreed ? index < 2 : index.isMultiple(of: 2)
                let fill = far ? look.dark : pawColor(breed, look: look)
                if look.neck > 0 {
                    greyhoundLeg(context, x: x, y: legTop - (position < 0 ? 6 : 0),
                                 foot: foot, lift: lift, rear: position < 0, fill: fill)
                } else {
                    let width: CGFloat = breed == .yorkie ? 4.5 : breed == .sheepdog ? 8 : 6
                    drawLeg(context, x: x, y: legTop, foot: foot, lift: lift, width: width, fill: fill)
                }
            }
        }
        context.saveGState()
        context.concatenate(CGAffineTransform(a: 1, b: torsoSlope, c: 0, d: 1, tx: 0, ty: shoulderDrop / 2))
        body(context, breed: breed, look: look, half: half, top: top, belly: belly)
        context.restoreGState()
        if tucked {
            oval(context, x: half - 21, y: belly - 1, w: 21, h: 8, fill: look.light, stroke: ink)
        }
        if pose == .pounce {
            oval(context, x: half + 7, y: -8, w: 12, h: 10, fill: 0xC987A3, stroke: ink)
        }
        let collar: UInt32 = visitor ? 0x8A83EA : 0x5ABC9B
        let lowering: CGFloat = sleeping ? 11 : pose == .eat ? 12 + abs(step) * 2 : pose == .sniff ? 7 : pose == .shy ? 4 : 0
        let curl = chase?.curl ?? 0
        let headX = half - (sleeping ? 16 : 13) + stretch * 4 - curl * 15
        let extendedNeck = !tucked && look.neck > 0
        let bend: CGFloat = extendedNeck ? (pose == .eat ? 25 : pose == .sniff ? 16 : 0) : 0
        let headY = top + lowering - (extendedNeck ? look.neck : 0) + bend
            + torsoSlope * (headX + half) + stretch * (4 + look.neck) + curl * 8
        let tilt: CGFloat = pose == .eat ? (extendedNeck ? 0.58 : 0.26)
            : extendedNeck && pose == .sniff ? 0.32 : sleeping ? 0.16 : pose == .shy ? -0.12 : stretch * 0.17
        if extendedNeck {
            let shoulder = CGPoint(x: half - 11, y: top + 12 + torsoSlope * (2 * half - 11))
            greyhoundNeck(context, look: look, shoulder: shoulder,
                          head: CGPoint(x: headX, y: headY), collar: collar, bent: bend > 0 || stretch > 0)
        } else {
            oval(context, x: headX - 9, y: headY + 8, w: 21, h: 10, fill: collar, stroke: ink)
            if !sleeping { oval(context, x: headX + 6, y: headY + 14, w: 6, h: 7, fill: 0xFFE293, stroke: ink) }
        }
        context.translateBy(x: headX, y: headY)
        context.rotate(by: tilt + curl * 0.35)
        context.scaleBy(x: head, y: head)
        face(context, breed: breed, look: look, age: age, eyesClosed: sleeping || pose == .petting || yawn > 0.14,
             pose: pose, time: time, yawn: yawn)
        context.restoreGState()

        if inBed { bed(context, decoration: bedDecoration, front: true) }
        context.restoreGState()
    }

    private static func bowMouth(breed: Breed, stage: Int) -> CGPoint {
        if let mouth = DogRedraw.landmarks(for: breed, stage: stage)?.bow.value { return mouth }
        // Mouth corners measured in the right-facing 192-point bow sprites.
        let puppy = stage <= 0
        switch breed {
        case .mixed: return puppy ? CGPoint(x: 131, y: 142) : CGPoint(x: 134, y: 136)
        case .yorkie: return CGPoint(x: 151, y: 147)
        case .goldenRetriever: return puppy ? CGPoint(x: 131, y: 139) : CGPoint(x: 141, y: 123)
        case .italianGreyhound: return puppy ? CGPoint(x: 132, y: 139) : CGPoint(x: 147, y: 123)
        case .lab: return puppy ? CGPoint(x: 128, y: 136) : CGPoint(x: 143, y: 123)
        case .australianShepherd, .blueHeelerMix, .borderCollie:
            return puppy ? CGPoint(x: 126, y: 136) : CGPoint(x: 135, y: 127)
        case .sheepdog: return puppy ? CGPoint(x: 134, y: 138) : CGPoint(x: 143, y: 122)
        case .corgi: return puppy ? CGPoint(x: 130, y: 144) : CGPoint(x: 135, y: 140)
        case .pug: return puppy ? CGPoint(x: 126, y: 144) : CGPoint(x: 133, y: 138)
        case .boxer: return puppy ? CGPoint(x: 145, y: 143) : CGPoint(x: 146, y: 124)
        case .dachshund: return puppy ? CGPoint(x: 150, y: 157) : CGPoint(x: 160, y: 153)
        case .mastiff: return puppy ? CGPoint(x: 164, y: 163) : CGPoint(x: 173, y: 161)
        case .greatDane: return puppy ? CGPoint(x: 159, y: 152) : CGPoint(x: 173, y: 150)
        case .borzoi: return puppy ? CGPoint(x: 152, y: 139) : CGPoint(x: 168, y: 126)
        case .cat: return .zero
        }
    }

    static func tugMuzzle(breed: Breed, stage: Int, in rect: CGRect) -> CGPoint {
        let mouth = bowMouth(breed: breed, stage: stage)
        let scale = min(rect.width / 120, rect.height / 98)
        let growth = spriteGrowth(for: breed, stage: stage)
        let height = spriteHeightGrowth(for: breed, stage: stage)
        return CGPoint(x: (mouth.x / 2 - 48) * growth * scale,
                       y: (TugStance.pawLine + (89 - mouth.y / 2) * height) * scale)
    }

    static func tugDog(breed: Breed, stage: Int, in rect: CGRect) -> TugRound.Dog {
        let scale = min(rect.width / 120, rect.height / 98)
        let mouth = bowMouth(breed: breed, stage: stage)
        let spriteScale = CGSize(width: spriteGrowth(for: breed, stage: stage) * scale,
                                 height: spriteHeightGrowth(for: breed, stage: stage) * scale)
        let jump: CGFloat
        switch breed {
        case .yorkie: jump = 43
        case .dachshund, .corgi, .pug, .mastiff: jump = 29
        case .borzoi, .italianGreyhound, .boxer, .australianShepherd, .blueHeelerMix: jump = 43
        case .borderCollie: jump = 45
        default: jump = 36
        }
        return TugRound.Dog(spriteMuzzle: CGPoint(x: mouth.x / 2 - 48, y: 96 - mouth.y / 2),
                           rearPaw: TugJump.rearPaw(for: breed, stage: stage),
                           spriteScale: spriteScale, artScale: scale,
                           jumpHeight: jump * scale * (stage <= 0 ? 0.90 : 1))
    }

    static func spriteGrowth(for breed: Breed, stage: Int) -> CGFloat {
        let age = min(2, max(0, stage))
        let growth: CGFloat = breed == .yorkie ? [0.82, 0.91, 1][age] : [1, 0.89, 1][age]
        return growth * breed.gait.size
    }

    static func spriteHeightGrowth(for breed: Breed, stage: Int) -> CGFloat {
        spriteGrowth(for: breed, stage: stage) * DogGrowthArt.heightRatio(for: breed, stage: stage)
    }

    static func diningMuzzle(breed: Breed, stage: Int, in rect: CGRect) -> CGFloat {
        guard let sprites = DogSprites.forPet(breed, stage: stage) else { return 34 }
        let scale = min(rect.width / 120, rect.height / 98)
        return (sprites.diningMuzzle.x / 2 - 48) * spriteGrowth(for: breed, stage: stage) * scale
    }

    static func diningBowlLayout(_ contents: DishContents, breed: Breed, stage: Int, in rect: CGRect) -> DiningBowlLayout? {
        guard let muzzle = DogSprites.forPet(breed, stage: stage)?.drinkingMuzzle else { return nil }
        return DiningBowlLayout(muzzle: muzzle, contents: contents, artScale: min(rect.width / 120, rect.height / 98),
                                growth: spriteGrowth(for: breed, stage: stage),
                                heightGrowth: spriteHeightGrowth(for: breed, stage: stage))
    }

    static func carriedBallOffset(breed: Breed, stage: Int) -> CGPoint {
        let center = DogSprites.forPet(breed, stage: stage)?.carriedBallCenter ?? CGPoint(x: 156, y: 140)
        let growth = spriteGrowth(for: breed, stage: stage)
        let height = spriteHeightGrowth(for: breed, stage: stage)
        return CGPoint(x: (center.x / 2 - 48) * growth, y: TugStance.pawLine + (89 - center.y / 2) * height)
    }

    static func toyMouthLayout(for canvas: PuppyCanvas) -> ToyMouthLayout? {
        let breed = canvas.breed
        let stage = canvas.stage
        guard let sprites = DogSprites.forPet(breed, stage: stage, look: canvas.dogLook) else { return nil }
        let rect = canvas.artBounds
        return ToyMouthLayout(standing: sprites.standingMouth, lowered: sprites.drinkingMuzzle,
                             artScale: min(rect.width / 120, rect.height / 98),
                             growth: spriteGrowth(for: breed, stage: stage),
                             heightGrowth: spriteHeightGrowth(for: breed, stage: stage))
    }

    private static func drawDog(_ sprites: DogSprites, breed: Breed, in c: CGContext, rect: CGRect, stage: Int,
                                pose: Pose, facing: CGFloat, time: Double, phase: Double, visitor: Bool, inBed: Bool,
                                bedDecoration: BedDecoration, wardrobe: DogWardrobe, showsBowl: Bool, tugShift: CGFloat, tugStep: Double?,
                                tugStance: TugStance? = nil, tugResting: Bool = false,
                                bite: CGFloat, diningDip: CGFloat, drinking: DrinkingMotion? = nil,
                                meal: MealMotion? = nil, dreamTwitch: CGFloat, rest: DogRest.Motion?,
                                walkStep: Double?, holdsLetter: Bool, onSharedCushion: Bool = false,
                                bedNudge: CGFloat = 0, showsGround: Bool = true, turnProgress: CGFloat? = nil,
                                leashOpacity: CGFloat = 0, grassMotion: GrassMotion? = nil,
                                playToy: DogToy? = nil, toyGesture: ToyGesture? = nil) {
        let drink = pose == .drink ? drinking : nil
        let eating = pose == .eat ? meal : nil
        let sniff = max(0, min(1, phase / 0.32, (1 - phase) / 0.32))
        let scentDip = pose == .scent && time != 1 ? CGFloat(sniff * sniff * (3 - 2 * sniff)) : nil
        let lowering = drink?.lowering ?? eating?.lowering ?? scentDip
        let frame = rest?.frame ?? (pose == .tug && tugResting ? .bowRest
            : DogSprites.frame(for: pose, time: time, phase: phase, visitor: visitor))
        let tugStance = pose == .tug ? tugStance : nil
        let sleepArt = rest?.sleepPose.flatMap(sprites.sleepArt)
        let chase = pose == .tailChase && time != 1 ? DogTailChase(breed: breed, phase: phase) : nil
        let turnArt = chase != nil && !wardrobe.hat && !wardrobe.sweater
            ? sprites.illustratedTailTurn(at: phase) : nil
        let chaseOffset = chase?.offset ?? .zero
        let scale = min(rect.width / 120, rect.height / 98)
        let growth = spriteGrowth(for: breed, stage: stage)
        let heightGrowth = spriteHeightGrowth(for: breed, stage: stage)
        let toyMouth = playToy.map { _ in
            ToyMouthLayout(standing: sprites.standingMouth, lowered: sprites.drinkingMuzzle,
                          artScale: scale, growth: growth, heightGrowth: heightGrowth)
        }
        let bowlLayout = lowering.map { _ in
            DiningBowlLayout(muzzle: sprites.drinkingMuzzle, contents: drink != nil ? .water : .kibble,
                             artScale: scale, growth: growth, heightGrowth: heightGrowth)
        }
        c.saveGState()
        c.translateBy(x: rect.midX, y: rect.maxY - 11 * scale)
        c.scaleBy(x: scale, y: scale)
        if inBed {
            bed(c, decoration: bedDecoration, front: false)
        } else if showsGround && !onSharedCushion {
            c.saveGState()
            c.setAlpha(0.18)
            let shadow: CGFloat = breed == .mastiff ? 37 : breed == .greatDane ? 35 : 30
            let width = shadow * growth * (chase?.width ?? 1)
            oval(c, x: -width + chaseOffset.x * facing, y: -2 + chaseOffset.y, w: 2 * width, h: 9,
                 fill: visitor ? 0x6B62B1 : ink)
            c.restoreGState()
        }
        if pose == .eat && showsBowl { bowl(c, facing: facing) }

        let bark = pose == .bark && time != 1 ? DogSprites.barkPulse(at: phase) : 0
        let running = [.run, .carryRun, .boneRun].contains(pose)
        // Both of these breeds have a drawn ground-contact phase in the run atlas.
        let addsRunningBounce = running && breed != .dachshund && breed != .borderCollie
        let bounce: CGFloat = pose == .play || pose == .pounce ? CGFloat(sin(.pi * phase)) * 6
            : addsRunningBounce ? abs(CGFloat(sin(time * 22))) * 2 : bark * 1.8
        let spin: CGFloat = turnProgress.map { cos(.pi * $0) } ?? (pose == .spin ? CGFloat(cos(phase * .pi * 4)) : 1)
        let direction = spin < 0 ? -facing : facing
        let breath = frame == .sleep && rest == nil && time != 1 ? CGFloat(sin(time * 2)) * 0.014 : 0
        c.saveGState()
        let boneChew = time != 1 && pose == .chewBone ? CGFloat(pow(max(0, sin(phase * 128)), 2)) : 0
        let nibble = time == 1 ? 0 : pose == .eat ? bite * 1.35 : pose == .chew ? bite * 0.6 + diningDip * 2.4 : -boneChew
        let offset = pose == .tug ? -direction * tugShift / scale : chaseOffset.x * facing
        c.translateBy(x: offset + dreamTwitch * facing + direction * ((rest?.shift ?? 0) + bedNudge),
                      y: (inBed ? -5 : 4) - bounce + nibble + chaseOffset.y - (rest?.rise ?? 0) + bedNudge * 0.52
                          - (tugStance?.lift ?? 0) / scale)
        let poseWidth = turnArt == nil ? chase?.width ?? max(0.55, abs(spin)) : 1
        c.scaleBy(x: direction * growth * poseWidth * (rest?.width ?? 1),
                  y: (heightGrowth + breath + dreamTwitch * 0.009) * (rest?.height ?? 1))
        if pose == .bellyRub { c.rotate(by: CGFloat(sin(time * 6)) * 0.065) }
        else if frame == .roll && rest == nil { c.rotate(by: CGFloat(phase - 0.5) * 0.5) }
        if let rest { c.rotate(by: rest.angle) }
        if pose == .petting { c.rotate(by: -0.04) }
        if pose == .shy { c.rotate(by: 0.09) }
        if pose == .sneeze, time != 1, (0.19...0.78).contains(phase) {
            c.rotate(by: phase < 0.40 ? -0.08 : 0.12 * CGFloat(1 - phase))
        }
        // Each 192-pixel cell is anchored on the paw line at row 178.
        c.translateBy(x: 0, y: TugStance.pawLine)
        c.scaleBy(x: 1, y: -1)
        let rearPaw = tugStance.map { _ in TugJump.rearPaw(for: breed, stage: stage) }
        if let tugStance, let rearPaw { c.concatenate(tugStance.transform(rearPaw: rearPaw)) }
        c.interpolationQuality = .high
        let chasingArt = turnArt ?? chase.map { _ in sprites.tailChaseArt(at: phase) }
        func drawSprite(_ frame: DogSprites.Frame, art: DogSprites.SleepArt?, opacity: CGFloat, mirrored: Bool = false) {
            guard opacity > 0 else { return }
            c.saveGState()
            if mirrored { c.scaleBy(x: -1, y: 1) }
            if opacity < 1 {
                c.setAlpha(opacity)
                c.beginTransparencyLayer(auxiliaryInfo: nil)
            }
            let tugArt: CGImage?
            if time != 1, let jumpPhase = tugStance?.jumpPhase, let rearPaw {
                let muzzle = bowMouth(breed: breed, stage: stage)
                tugArt = sprites.tugJumpArt(phase: jumpPhase, rearPaw: rearPaw, muzzle: muzzle)
            } else if pose == .tug, time != 1, let tugStep {
                let muzzle = bowMouth(breed: breed, stage: stage)
                tugArt = sprites.tugArt(frame, cycle: tugStep, fixedHeadFrom: muzzle.x - 15)
            } else { tugArt = nil }
            let motionArt: CGImage?
            if let grassMotion {
                motionArt = sprites.grassArt(grassMotion)
            } else if let chasingArt {
                motionArt = chasingArt
            } else if let playToy, let toyGesture, let toyMouth, toyGesture.dip > 0 {
                motionArt = sprites.bowlArt(lowering: toyGesture.dip, mouthRow: toyMouth.mouthRow(for: playToy),
                                            opensMouth: toyGesture.opensMouth, plantsPaws: true)
            } else if let toyGesture, toyGesture.shake != 0 {
                motionArt = sprites.shakingToyArt(shift: toyGesture.shake)
            } else if toyGesture?.held == true && pose == .excited {
                motionArt = sprites[frame]
            } else if let eating, let bowlLayout {
                motionArt = sprites.mealArt(eating, mouthRow: bowlLayout.mouthRow)
            } else if let drink, let bowlLayout {
                motionArt = sprites.bowlArt(lowering: drink.lowering, mouthRow: bowlLayout.mouthRow, plantsPaws: true)
                if time != 1 {
                    let root = CGPoint(x: sprites.drinkingMuzzle.x / 2 - 48, y: 96 - bowlLayout.mouthRow.rounded() / 2)
                    DrinkingArt.drawTongue(in: c, breed: breed, at: root, length: bowlLayout.tongueLength, amount: drink.tongue)
                }
            } else if let scentDip {
                motionArt = sprites.bowlArt(lowering: scentDip, mouthRow: sprites.drinkingMuzzle.y, plantsPaws: true)
            } else if pose == .bark {
                motionArt = sprites.barkArt(at: phase, reduced: time == 1)
            } else if pose == .bow, time != 1 {
                motionArt = sprites.playBowArt(phase: phase, muzzle: bowMouth(breed: breed, stage: stage))
            } else if pose == .walk, time != 1 {
                motionArt = sprites.walkingArt(cycle: walkStep ?? time * 1.75)
            } else if (running || pose == .play) && time != 1, let run = sprites.runningArt(at: time) {
                motionArt = run
            } else if running && time != 1 && breed == .dachshund {
                let carrying = holdsLetter || pose == .carryRun || pose == .boneRun
                motionArt = sprites.dachshundRun(cycle: walkStep ?? time * 3.7, carrying: carrying)
            } else {
                motionArt = tugArt
            }
            let tuck = rest?.curlStep.flatMap(sprites.curlArt)
            let image = art?.image ?? tuck ?? motionArt ?? sprites.art(for: frame, pose: pose, time: time,
                                                                    bite: time == 1 ? 0 : bite, phase: phase)
            c.draw(image, in: CGRect(x: -48, y: 0, width: 96, height: 96))
            if wardrobe.sweater || wardrobe.hat {
                c.saveGState()
                c.translateBy(x: -48, y: 96)
                c.scaleBy(x: 0.5, y: -0.5)
                let movingClothes = chase != nil || pose == .walk || running || pose == .play || pose == .bow
                    || lowering != nil || grassMotion != nil || toyGesture != nil
                    || tugStance?.jumpPhase != nil || tuck != nil || breed == .dachshund || breed.largeDogGait != nil
                let clothingFrame: DogSprites.Frame = grassMotion.map { $0.lowering > 0.4 ? .sniff : .idle }
                    ?? toyGesture.map { $0.dip >= 0.4 ? .sniff : .idle }
                    ?? ((lowering ?? 1) < 0.4 ? .idle : frame)
                DogClothes.draw(wardrobe, for: sprites, breed: breed, stage: stage, frame: clothingFrame, sleepArt: art,
                                motionArt: movingClothes ? tuck ?? motionArt : nil, in: c)
                c.restoreGState()
            }
            if leashOpacity > 0 {
                let collar = WalkCollar(breed: breed, mouth: sprites.standingMouth, lowered: sprites.drinkingMuzzle,
                                        amount: grassMotion?.lowering ?? 0)
                collar.draw(in: c, image: image, opacity: leashOpacity)
            }
            if opacity < 1 { c.endTransparencyLayer() }
            c.restoreGState()
        }
        if let chase, turnArt == nil {
            let nearSide = chase.nearSide
            if nearSide > 0 && nearSide < 1 {
                // Blend the two narrow views in a single layer so overlapping
                // fur stays opaque while the near side changes.
                c.saveGState()
                c.beginTransparencyLayer(auxiliaryInfo: nil)
                drawSprite(frame, art: nil, opacity: 1 - nearSide, mirrored: true)
                c.setBlendMode(.plusLighter)
                drawSprite(frame, art: nil, opacity: nearSide)
                c.endTransparencyLayer()
                c.restoreGState()
            } else {
                drawSprite(frame, art: nil, opacity: 1, mirrored: nearSide == 0)
            }
        } else if let rest, let previous = rest.fadingFrom {
            c.saveGState()
            c.beginTransparencyLayer(auxiliaryInfo: nil)
            drawSprite(previous, art: nil, opacity: 1 - rest.blend)
            c.setBlendMode(.plusLighter)
            drawSprite(frame, art: sleepArt, opacity: rest.blend)
            c.endTransparencyLayer()
            c.restoreGState()
        } else {
            drawSprite(frame, art: sleepArt, opacity: 1)
        }
        if let playToy, let toyGesture, toyGesture.held, let toyMouth {
            c.saveGState()
            let grip = toyMouth.grip(for: playToy, gesture: toyGesture)
            c.translateBy(x: grip.x, y: grip.y)
            c.scaleBy(x: 1 / (growth * scale), y: 1 / (heightGrowth * scale))
            playToy.draw(in: c, at: .zero, scale: toyMouth.scale, angle: toyGesture.shake * 0.048)
            c.restoreGState()
        } else if holdsLetter && (pose == .run || pose == .idle) {
            let grip: CGPoint
            if pose == .run {
                let center = sprites.ballCenterWhileRunning(breed: breed, stage: stage, frame: frame, time: time)
                grip = CGPoint(x: center.x - 4, y: center.y + 3)
            } else {
                let mouth = sprites.standingMouth
                grip = CGPoint(x: mouth.x / 2 - 46, y: 96 - mouth.y / 2)
            }
            let sway: CGFloat = pose == .run && time != 1 ? 0.055 * CGFloat(sin(time * 22)) : 0
            envelope(c, at: grip, sway: sway)
        } else if pose == .carryRun {
            let center = sprites.ballCenterWhileRunning(breed: breed, stage: stage, frame: frame, time: time)
            heldBall(c, centeredAt: center)
        } else if pose == .carry, sprites.drawsCarriedBall, let center = sprites.carriedBallCenter {
            heldBall(c, centeredAt: CGPoint(x: center.x / 2 - 48, y: 96 - center.y / 2))
        } else if pose == .boneRun {
            let center = sprites.ballCenterWhileRunning(breed: breed, stage: stage, frame: frame, time: time)
            DogDream.bone(in: c, at: center, size: 1, angle: -0.22)
        } else if pose == .chewBone {
            let mouth = bowMouth(breed: breed, stage: stage)
            let center = CGPoint(x: mouth.x / 2 - 44, y: 94 - mouth.y / 2)
            let size = BoneChew.portion(at: phase)
            if size > 0 { DogDream.bone(in: c, at: center, size: size, angle: -0.27 - 0.15 * boneChew) }
        }
        c.restoreGState()

        if inBed { bed(c, decoration: bedDecoration, front: true) }
        c.restoreGState()
    }

    private static func drawHouse(_ sprites: DogSprites, in c: CGContext, rect: CGRect, breed: Breed, stage: Int,
                                  facing: CGFloat, time: Double, decoration: BedDecoration, wardrobe: DogWardrobe,
                                  motion: DogHouse.Motion) {
        let house = DogHouse(breed: breed, stage: stage)
        let scale = min(rect.width / 120, rect.height / 98)
        let sleep = DogSleepPose.forHouse(breed, stage: stage)
        let doorway = house.door
        c.saveGState()
        c.translateBy(x: rect.midX, y: rect.maxY - 11 * scale)
        c.scaleBy(x: scale, y: scale)

        func cabin(opacity: CGFloat, front: Bool = false) {
            guard opacity > 0 else { return }
            c.saveGState()
            c.setAlpha(opacity)
            c.beginTransparencyLayer(auxiliaryInfo: nil)
            if front { house.threshold(c, color: decoration.color) }
            else { house.draw(c, color: decoration.color) }
            c.endTransparencyLayer()
            c.restoreGState()
        }

        func puppy(_ posture: DogRest.Motion, x: CGFloat, y: CGFloat, toward: CGFloat,
                   walk: Double? = nil, exterior: CGFloat = 0) {
            c.saveGState()
            if exterior < 1 {
                c.addPath(doorway)
                if exterior > 0 {
                    // As the dog steps inside, the near jamb covers its hindquarters last.
                    let edge = -house.doorBounds.width / 2 - 56 + 178 * exterior
                    let outside = facing > 0 ? CGRect(x: -145, y: -130, width: edge + 145, height: 150)
                        : CGRect(x: -edge, y: -130, width: edge + 145, height: 150)
                    c.addRect(outside)
                }
                c.clip()
            }
            drawDog(sprites, breed: breed, in: c, rect: CGRect(x: x - 60, y: y - 87, width: 120, height: 98),
                    stage: stage, pose: walk == nil ? .sleep : .walk, facing: toward, time: time, phase: 0,
                    visitor: false, inBed: false, bedDecoration: decoration, wardrobe: wardrobe,
                    showsBowl: false, tugShift: 0, tugStep: nil, bite: 0, diningDip: 0, dreamTwitch: 0,
                    rest: posture, walkStep: walk, holdsLetter: false, showsGround: exterior >= 1)
            c.restoreGState()
        }

        let insideEnd = house.doorBounds.width / 2 + 55
        let stride = breed.walkStride(stage: stage) * spriteGrowth(for: breed, stage: stage)
        switch motion {
        case .entering(let elapsed, let offset):
            cabin(opacity: 1)
            cabin(opacity: 1, front: true)
            if elapsed < 1.02 {
                let step = DogHouse.smooth(elapsed / 1.02)
                let duck = DogHouse.smooth((elapsed - 0.12) / 0.47)
                let depth = DogHouse.smooth((elapsed - 0.19) / 0.53)
                let reach = offset * (1 - step) + facing * insideEnd * step
                puppy(DogRest.Motion(frame: .idle, width: 1 - 0.17 * depth, height: 1 - 0.31 * duck),
                      x: reach, y: -5 * depth, toward: facing, walk: abs(reach - offset) / stride,
                      exterior: 1 - depth)
            } else {
                let turn = DogHouse.smooth((elapsed - 1.05) / 0.61)
                puppy(DogRest.Motion(sleepPose: sleep, width: 0.90 + 0.07 * turn, height: 0.87 + 0.07 * turn),
                      x: facing * insideEnd * (1 - turn), y: -7 - 2 * (1 - turn), toward: -facing)
            }
            if elapsed > 0.43 { cabin(opacity: DogHouse.smooth((elapsed - 0.43) / 0.3), front: true) }
        case .settled(let elapsed, let peekTime):
            let peek = peekTime.map {
                min(DogHouse.smooth($0 / 0.35), DogHouse.smooth((DogHouse.peekDuration - $0) / 0.45))
            } ?? 0
            let breath = time == 1 ? 0 : CGFloat(1 - cos(elapsed * 2.2)) * 0.008
            cabin(opacity: 1)
            let awake = peek > 0.35
            let posture = DogRest.Motion(frame: awake ? .bowRest : .sleep, sleepPose: awake ? nil : sleep,
                                         width: 0.97 - 0.07 * peek, height: (awake ? 0.76 : 0.94) + breath)
            puppy(posture, x: -facing * 8 * peek, y: -7 + 3 * peek, toward: -facing)
            cabin(opacity: 1, front: true)
        case .leaving(let elapsed):
            let outside = DogHouse.smooth((elapsed - 0.20) / 0.65)
            let stand = DogHouse.smooth((elapsed - 0.27) / 0.24)
            let cabinOpacity = 1 - DogHouse.smooth((elapsed - 0.60) / 0.31)
            cabin(opacity: cabinOpacity)
            cabin(opacity: cabinOpacity, front: true)
            let waking: DogRest.Motion
            if elapsed < 0.1 {
                waking = DogRest.Motion(sleepPose: sleep, width: 0.97, height: 0.94)
            } else if elapsed < 0.40 {
                waking = DogRest.Motion(frame: .bowRest, width: 0.90, height: 0.76)
            } else {
                waking = DogRest.Motion(frame: .idle, width: 0.90 + 0.10 * stand, height: 0.76 + 0.24 * stand)
            }
            puppy(waking, x: -facing * house.approach * outside, y: -7 * (1 - outside),
                  toward: -facing, walk: elapsed >= 0.40 ? house.approach * outside / stride : nil,
                  exterior: outside)
        }
        c.restoreGState()
    }

    static func drawBed(in c: CGContext, rect: CGRect, decoration: BedDecoration, breed: Breed, stage: Int) {
        let scale = min(rect.width / 120, rect.height / 98)
        c.saveGState()
        c.translateBy(x: rect.midX, y: rect.maxY - 11 * scale)
        c.scaleBy(x: scale, y: scale)
        if decoration.style == .house, breed != .cat {
            let house = DogHouse(breed: breed, stage: stage)
            house.draw(c, color: decoration.color)
            house.threshold(c, color: decoration.color)
        } else {
            bed(c, decoration: decoration, front: false)
            bed(c, decoration: decoration, front: true)
        }
        c.restoreGState()
    }

    private static func pawColor(_ breed: Breed, look: Look) -> UInt32 {
        switch breed {
        case .lab, .italianGreyhound: return look.fur
        case .australianShepherd: return 0xD7A577
        default: return look.light
        }
    }

    private static func drawLeg(_ c: CGContext, x: CGFloat, y: CGFloat, foot: CGFloat, lift: CGFloat,
                                width: CGFloat, fill: UInt32) {
        path(c, fill: fill, stroke: ink) { p in
            p.move(to: CGPoint(x: x - width, y: y))
            p.addQuadCurve(to: CGPoint(x: foot - width, y: -5 - lift),
                           control: CGPoint(x: x, y: -12 - lift))
            p.addQuadCurve(to: CGPoint(x: foot + width + 2, y: -3 - lift),
                           control: CGPoint(x: foot, y: -1 - lift))
            p.addQuadCurve(to: CGPoint(x: foot + width, y: -9 - lift),
                           control: CGPoint(x: foot + width + 5, y: -6 - lift))
            p.addLine(to: CGPoint(x: x + width, y: y))
            p.closeSubpath()
        }
    }

    private static func greyhoundLeg(_ c: CGContext, x: CGFloat, y: CGFloat, foot: CGFloat,
                                     lift: CGFloat, rear: Bool, fill: UInt32) {
        let joint = rear ? x + 5 : x + (foot - x) * 0.32
        let ankle = foot - (rear ? 4 : 0)
        let kneeY = y * 0.50 - lift * 0.5
        path(c, fill: fill, stroke: ink, line: 1.6) { p in
            p.move(to: CGPoint(x: x - (rear ? 6 : 3), y: y))
            p.addQuadCurve(to: CGPoint(x: joint - 2.5, y: kneeY),
                           control: CGPoint(x: x - 1, y: y * 0.72))
            p.addQuadCurve(to: CGPoint(x: ankle - 2, y: -10 - lift),
                           control: CGPoint(x: ankle, y: kneeY + 5))
            p.addQuadCurve(to: CGPoint(x: foot + 4, y: -3 - lift),
                           control: CGPoint(x: foot - 2, y: -3 - lift))
            p.addQuadCurve(to: CGPoint(x: foot + 5, y: -7 - lift),
                           control: CGPoint(x: foot + 8, y: -4 - lift))
            p.addLine(to: CGPoint(x: ankle + 2, y: -11 - lift))
            p.addQuadCurve(to: CGPoint(x: joint + 2.5, y: kneeY),
                           control: CGPoint(x: ankle + 4, y: kneeY + 5))
            p.addQuadCurve(to: CGPoint(x: x + 4, y: y),
                           control: CGPoint(x: joint + 6, y: y * 0.71))
            p.closeSubpath()
        }
    }

    private static func greyhoundNeck(_ c: CGContext, look: Look, shoulder: CGPoint, head: CGPoint,
                                     collar: UInt32, bent: Bool) {
        let nape = CGPoint(x: head.x - 9, y: head.y + 4)
        let jaw = CGPoint(x: head.x + 7, y: head.y + (bent ? 6 : 8))
        path(c, fill: look.fur, stroke: ink, line: 2) { p in
            p.move(to: CGPoint(x: shoulder.x - 8, y: shoulder.y - 8))
            p.addCurve(to: nape, control1: CGPoint(x: shoulder.x + 6, y: shoulder.y - 15),
                       control2: CGPoint(x: nape.x - 6, y: nape.y + 5))
            p.addLine(to: jaw)
            p.addCurve(to: CGPoint(x: shoulder.x + 10, y: shoulder.y + 6),
                       control1: CGPoint(x: jaw.x - 1, y: jaw.y + 10),
                       control2: CGPoint(x: shoulder.x + 12, y: shoulder.y - 4))
        }
        let bandX = head.x - 6
        let bandY = head.y + 10
        path(c, fill: collar, stroke: ink, line: 1.4) { p in
            p.move(to: CGPoint(x: bandX - 1, y: bandY - 1))
            p.addQuadCurve(to: CGPoint(x: bandX + 13, y: bandY + 1),
                           control: CGPoint(x: bandX + 6, y: bandY + 3))
            p.addLine(to: CGPoint(x: bandX + 13, y: bandY + 5))
            p.addQuadCurve(to: CGPoint(x: bandX - 3, y: bandY + 4),
                           control: CGPoint(x: bandX + 5, y: bandY + 8))
            p.closeSubpath()
        }
    }

    private static func tail(_ c: CGContext, breed: Breed, look: Look, x: CGFloat, y: CGFloat, wag: CGFloat) {
        c.saveGState()
        c.translateBy(x: x, y: y)
        c.rotate(by: wag)
        if breed == .cat {
            path(c, fill: look.fur, stroke: ink) { p in
                p.move(to: CGPoint(x: 4, y: 4))
                p.addCurve(to: CGPoint(x: -21, y: -29), control1: CGPoint(x: -18, y: 2),
                           control2: CGPoint(x: -30, y: -11))
                p.addCurve(to: CGPoint(x: -10, y: -26), control1: CGPoint(x: -14, y: -39),
                           control2: CGPoint(x: -4, y: -35))
                p.addCurve(to: CGPoint(x: -16, y: -24), control1: CGPoint(x: -13, y: -24),
                           control2: CGPoint(x: -13, y: -30))
                p.addQuadCurve(to: CGPoint(x: 4, y: -2), control: CGPoint(x: -22, y: -9))
                p.closeSubpath()
            }
            c.restoreGState()
            return
        }
        switch breed {
        case .italianGreyhound:
            path(c, fill: look.fur, stroke: ink, line: 1.4) { p in
                p.move(to: CGPoint(x: 3, y: -2))
                p.addCurve(to: CGPoint(x: -27, y: 26), control1: CGPoint(x: -13, y: 0),
                           control2: CGPoint(x: -9, y: 32))
                p.addCurve(to: CGPoint(x: 3, y: 3), control1: CGPoint(x: -8, y: 37),
                           control2: CGPoint(x: -12, y: 7))
                p.closeSubpath()
            }
        case .lab:
            path(c, fill: look.fur, stroke: ink) { p in
                p.move(to: CGPoint(x: 4, y: -4))
                p.addQuadCurve(to: CGPoint(x: -29, y: -2), control: CGPoint(x: -13, y: -2))
                p.addQuadCurve(to: CGPoint(x: -28, y: 2), control: CGPoint(x: -32, y: 1))
                p.addQuadCurve(to: CGPoint(x: 4, y: 7), control: CGPoint(x: -12, y: 8))
                p.closeSubpath()
            }
        case .goldenRetriever:
            path(c, fill: look.light, stroke: ink) { p in
                p.move(to: CGPoint(x: 4, y: -4))
                p.addQuadCurve(to: CGPoint(x: -29, y: -14), control: CGPoint(x: -16, y: -1))
                p.addQuadCurve(to: CGPoint(x: -22, y: -2), control: CGPoint(x: -31, y: -6))
                p.addQuadCurve(to: CGPoint(x: -14, y: 5), control: CGPoint(x: -23, y: 3))
                p.addQuadCurve(to: CGPoint(x: 4, y: 6), control: CGPoint(x: -9, y: 10))
                p.closeSubpath()
            }
        default:
            let length: CGFloat = [.australianShepherd, .blueHeelerMix, .sheepdog].contains(breed) ? 12 : breed == .yorkie ? 15 : 23
            path(c, fill: look.fur, stroke: ink) { p in
                p.move(to: CGPoint(x: 3, y: 5))
                p.addCurve(to: CGPoint(x: -length, y: -11),
                           control1: CGPoint(x: -9, y: 6), control2: CGPoint(x: -length, y: 1))
                p.addQuadCurve(to: CGPoint(x: -length + 5, y: -15),
                               control: CGPoint(x: -length - 2, y: -21))
                p.addQuadCurve(to: CGPoint(x: 4, y: -2), control: CGPoint(x: -length / 2, y: -2))
                p.closeSubpath()
            }
        }
        c.restoreGState()
    }

    private static func body(_ c: CGContext, breed: Breed, look: Look, half: CGFloat, top: CGFloat, belly: CGFloat) {
        switch breed {
        case .italianGreyhound:
            path(c, fill: look.fur, stroke: ink) { p in
                p.move(to: CGPoint(x: -half + 1, y: top + 11))
                p.addCurve(to: CGPoint(x: -half + 24, y: top + 1),
                           control1: CGPoint(x: -half + 7, y: top + 3), control2: CGPoint(x: -half + 17, y: top - 3))
                p.addQuadCurve(to: CGPoint(x: half - 8, y: top + 3), control: CGPoint(x: 4, y: top + 7))
                p.addCurve(to: CGPoint(x: half - 5, y: belly + 5),
                           control1: CGPoint(x: half + 4, y: top + 3), control2: CGPoint(x: half + 6, y: belly - 1))
                p.addCurve(to: CGPoint(x: -half + 12, y: belly - 12),
                           control1: CGPoint(x: half - 17, y: belly + 9), control2: CGPoint(x: -5, y: belly - 19))
                p.addQuadCurve(to: CGPoint(x: -half + 1, y: top + 11),
                               control: CGPoint(x: -half - 5, y: belly - 5))
                p.closeSubpath()
            }
            return
        case .yorkie:
            yorkieCoat(c, look: look, half: half, top: top, belly: belly)
            return
        case .sheepdog:
            sheepdogCoat(c, look: look, half: half, top: top, belly: belly)
            return
        default: break
        }
        path(c, fill: look.fur, stroke: ink) { p in
            p.move(to: CGPoint(x: -half + 5, y: top + 7))
            p.addCurve(to: CGPoint(x: half - 6, y: top + 3),
                       control1: CGPoint(x: -half + 19, y: top - 5), control2: CGPoint(x: half - 20, y: top + 1))
            p.addQuadCurve(to: CGPoint(x: half - 6, y: belly + 2), control: CGPoint(x: half + 10, y: belly - 9))
            p.addCurve(to: CGPoint(x: -half + 5, y: belly - 4),
                       control1: CGPoint(x: half - 19, y: belly + 9), control2: CGPoint(x: -half + 23, y: belly - 2))
            p.addQuadCurve(to: CGPoint(x: -half + 5, y: top + 7), control: CGPoint(x: -half - 8, y: belly - 15))
            p.closeSubpath()
        }
        if breed == .mixed || breed == .goldenRetriever {
            oval(c, x: half - 31, y: belly - 17, w: 27, h: 16, fill: look.light)
        }
        switch breed {
        case .cat:
            for (x, offset) in [(-12.0, CGFloat(4)), (-3.0, 0), (6.0, 2)] {
                path(c, stroke: look.dark, line: 2) { p in
                    p.move(to: CGPoint(x: x, y: top + 4 + offset))
                    p.addQuadCurve(to: CGPoint(x: x + 3, y: top + 11 + offset),
                                   control: CGPoint(x: x + 3, y: top + 7 + offset))
                }
            }
        case .australianShepherd:
            oval(c, x: -half + 7, y: top + 6, w: 15, h: 10, fill: look.dark)
            oval(c, x: -5, y: top + 4, w: 9, h: 7, fill: look.dark)
            oval(c, x: -half + 15, y: top + 17, w: 8, h: 4, fill: 0xCBCBD0)
            oval(c, x: -3, y: belly - 9, w: 8, h: 5, fill: look.dark)
            path(c, fill: look.light, stroke: ink, line: 1.6) { p in
                p.move(to: CGPoint(x: half - 22, y: top + 5))
                p.addQuadCurve(to: CGPoint(x: half, y: top + 7), control: CGPoint(x: half - 10, y: top))
                p.addQuadCurve(to: CGPoint(x: half - 3, y: belly + 1), control: CGPoint(x: half + 5, y: belly - 7))
                p.addLine(to: CGPoint(x: half - 10, y: belly + 6))
                p.addLine(to: CGPoint(x: half - 12, y: belly + 1))
                p.addLine(to: CGPoint(x: half - 20, y: belly + 4))
                p.addQuadCurve(to: CGPoint(x: half - 22, y: top + 5), control: CGPoint(x: half - 28, y: top + 16))
                p.closeSubpath()
            }
        case .goldenRetriever:
            path(c, fill: look.light, stroke: ink, line: 1.5) { p in
                p.move(to: CGPoint(x: -half + 4, y: belly - 12))
                p.addQuadCurve(to: CGPoint(x: half - 4, y: belly - 7),
                               control: CGPoint(x: -3, y: belly - 2))
                p.addQuadCurve(to: CGPoint(x: half - 13, y: belly + 5),
                               control: CGPoint(x: half - 3, y: belly + 5))
                p.addQuadCurve(to: CGPoint(x: half - 23, y: belly + 3),
                               control: CGPoint(x: half - 16, y: belly + 10))
                p.addQuadCurve(to: CGPoint(x: -half + 14, y: belly + 1),
                               control: CGPoint(x: 0, y: belly + 10))
                p.addQuadCurve(to: CGPoint(x: -half + 4, y: belly - 12),
                               control: CGPoint(x: -half + 4, y: belly + 3))
                p.closeSubpath()
            }
        default: break
        }
    }

    private static func yorkieCoat(_ c: CGContext, look: Look, half: CGFloat, top: CGFloat, belly: CGFloat) {
        path(c, fill: look.fur, stroke: ink, line: 2) { p in
            p.move(to: CGPoint(x: -half + 4, y: top + 5))
            p.addQuadCurve(to: CGPoint(x: half - 9, y: top + 3), control: CGPoint(x: -4, y: top - 2))
            p.addQuadCurve(to: CGPoint(x: half + 1, y: belly - 5), control: CGPoint(x: half + 3, y: top + 10))
            p.addQuadCurve(to: CGPoint(x: half - 12, y: belly + 1), control: CGPoint(x: half - 1, y: belly + 2))
            p.addQuadCurve(to: CGPoint(x: -half + 8, y: belly), control: CGPoint(x: 0, y: belly + 3))
            p.addQuadCurve(to: CGPoint(x: -half - 1, y: belly - 7), control: CGPoint(x: -half, y: belly + 1))
            p.addQuadCurve(to: CGPoint(x: -half + 4, y: top + 5), control: CGPoint(x: -half - 5, y: top + 12))
            p.closeSubpath()
        }
        path(c, stroke: look.dark, line: 1.3) { p in
            p.move(to: CGPoint(x: -half + 8, y: belly - 8))
            p.addQuadCurve(to: CGPoint(x: -half + 13, y: belly - 5), control: CGPoint(x: -half + 9, y: belly - 4))
            p.move(to: CGPoint(x: half - 10, y: top + 9))
            p.addQuadCurve(to: CGPoint(x: half - 8, y: top + 15), control: CGPoint(x: half - 6, y: top + 12))
        }
        path(c, fill: look.light, stroke: ink, line: 1.5) { p in
            p.move(to: CGPoint(x: half - 10, y: top + 5))
            p.addQuadCurve(to: CGPoint(x: half + 1, y: belly - 5), control: CGPoint(x: half + 5, y: top + 11))
            p.addQuadCurve(to: CGPoint(x: half - 4, y: belly + 1), control: CGPoint(x: half, y: belly))
            p.addLine(to: CGPoint(x: half - 8, y: belly - 3))
            p.addQuadCurve(to: CGPoint(x: half - 13, y: belly - 2), control: CGPoint(x: half - 12, y: belly + 1))
            p.addQuadCurve(to: CGPoint(x: half - 10, y: top + 5), control: CGPoint(x: half - 17, y: top + 13))
            p.closeSubpath()
        }
    }

    private static func sheepdogCoat(_ c: CGContext, look: Look, half: CGFloat, top: CGFloat, belly: CGFloat) {
        path(c, fill: look.fur, stroke: ink) { p in
            p.move(to: CGPoint(x: -half, y: top + 11))
            p.addQuadCurve(to: CGPoint(x: -half + 13, y: top + 2), control: CGPoint(x: -half + 1, y: top - 1))
            p.addQuadCurve(to: CGPoint(x: -7, y: top + 1), control: CGPoint(x: -half + 20, y: top - 4))
            p.addQuadCurve(to: CGPoint(x: half - 4, y: top + 6), control: CGPoint(x: half - 8, y: top - 2))
            p.addQuadCurve(to: CGPoint(x: half + 1, y: belly - 4), control: CGPoint(x: half + 6, y: top + 11))
            p.addQuadCurve(to: CGPoint(x: half - 13, y: belly + 5), control: CGPoint(x: half + 3, y: belly + 6))
            p.addQuadCurve(to: CGPoint(x: half - 26, y: belly + 3), control: CGPoint(x: half - 18, y: belly + 11))
            p.addQuadCurve(to: CGPoint(x: -10, y: belly + 4), control: CGPoint(x: half - 41, y: belly + 11))
            p.addQuadCurve(to: CGPoint(x: -half + 11, y: belly + 3), control: CGPoint(x: -17, y: belly + 9))
            p.addQuadCurve(to: CGPoint(x: -half + 1, y: belly - 7), control: CGPoint(x: -half - 3, y: belly + 7))
            p.addQuadCurve(to: CGPoint(x: -half, y: top + 11), control: CGPoint(x: -half - 7, y: belly - 14))
            p.closeSubpath()
        }
        path(c, fill: look.light, stroke: ink, line: 1.6) { p in
            p.move(to: CGPoint(x: half - 27, y: top + 3))
            p.addQuadCurve(to: CGPoint(x: half - 4, y: top + 6), control: CGPoint(x: half - 15, y: top - 2))
            p.addQuadCurve(to: CGPoint(x: half + 1, y: belly - 4), control: CGPoint(x: half + 6, y: top + 11))
            p.addQuadCurve(to: CGPoint(x: half - 13, y: belly + 5), control: CGPoint(x: half + 3, y: belly + 6))
            p.addQuadCurve(to: CGPoint(x: half - 25, y: belly + 2), control: CGPoint(x: half - 23, y: belly + 9))
            p.addQuadCurve(to: CGPoint(x: half - 27, y: belly - 9), control: CGPoint(x: half - 34, y: belly + 3))
            p.addQuadCurve(to: CGPoint(x: half - 27, y: top + 3), control: CGPoint(x: half - 39, y: top + 11))
            p.closeSubpath()
        }
    }

    private static func face(_ c: CGContext, breed: Breed, look: Look, age: Int,
                             eyesClosed: Bool, pose: Pose, time: Double, yawn: CGFloat) {
        let closed = eyesClosed || time.truncatingRemainder(dividingBy: 4.7) > 4.55
        let eye: CGFloat = [10.6, 9.2, 8.2][age]
        let nose: CGPoint
        switch breed {
        case .cat:
            catFace(c, look: look, age: age, eyesClosed: closed || pose == .loaf, yawn: yawn)
            return
        case .italianGreyhound, .borzoi:
            greyhoundFace(c, look: look, closed: closed, eye: eye)
            nose = CGPoint(x: 31, y: -2)
        case .yorkie:
            yorkieFace(c, look: look, closed: closed, eye: eye)
            nose = CGPoint(x: 17, y: -1.5)
        case .lab, .goldenRetriever, .boxer, .dachshund, .mastiff, .greatDane:
            retrieverFace(c, look: look, blocky: breed == .lab || breed == .boxer || breed.largeDogGait != nil, closed: closed, eye: eye)
            nose = CGPoint(x: look.muzzle - 3, y: 0)
        case .australianShepherd, .blueHeelerMix, .borderCollie:
            shepherdFace(c, look: look, closed: closed, eye: eye)
            nose = CGPoint(x: 26, y: 0)
        case .sheepdog:
            sheepdogFace(c, look: look, closed: closed, eye: eye)
            nose = CGPoint(x: 19, y: 2)
        case .mixed, .corgi, .pug:
            oval(c, x: -22, y: -24, w: 45, h: 40, fill: look.fur, stroke: ink)
            path(c, fill: look.dark, stroke: ink) { p in
                p.move(to: CGPoint(x: -9, y: -20))
                p.addCurve(to: CGPoint(x: -21, y: 9), control1: CGPoint(x: -26, y: -25), control2: CGPoint(x: -31, y: 2))
                p.addQuadCurve(to: CGPoint(x: -12, y: 7), control: CGPoint(x: -14, y: 17))
                p.addQuadCurve(to: CGPoint(x: -7, y: -15), control: CGPoint(x: -10, y: -7))
                p.closeSubpath()
            }
            oval(c, x: 4, y: -3, w: look.muzzle, h: 17, fill: look.light, stroke: ink)
            dogEye(c, x: 4, y: -14, size: eye, closed: closed)
            nose = CGPoint(x: look.muzzle - 1, y: 0)
        }
        drawMouth(c, nose: nose, small: breed == .yorkie || breed == .italianGreyhound,
                  pose: pose, yawn: yawn, smile: breed == .yorkie && pose == .idle && !closed)
    }

    private static func dogEye(_ c: CGContext, x: CGFloat, y: CGFloat, size: CGFloat, closed: Bool, looksUp: Bool = false) {
        if closed {
            path(c, stroke: ink, line: 1.7) { p in
                p.move(to: CGPoint(x: x, y: y + 6))
                p.addQuadCurve(to: CGPoint(x: x + size, y: y + 6),
                               control: CGPoint(x: x + size / 2, y: y + 10))
            }
        } else {
            let pupilHeight = size + (looksUp ? 0.7 : 2)
            if looksUp {
                oval(c, x: x, y: y, w: size, h: size + 2, fill: 0xFBE6CD)
            }
            oval(c, x: x, y: y, w: size, h: pupilHeight, fill: eyeInk)
            eyeHighlights(c, x: x, y: y, width: size, height: pupilHeight)
            cheek(c, x: x - 5, y: y + size + 3)
        }
    }

    private static func eyeHighlights(_ c: CGContext, x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) {
        oval(c, x: x + width * 0.23, y: y + height * 0.68, w: width * 0.54, h: height * 0.21, fill: 0x925F55)
        oval(c, x: x + width * 0.17, y: y + height * 0.15, w: width * 0.38, h: width * 0.38, fill: 0xFFFBEB)
        oval(c, x: x + width * 0.66, y: y + height * 0.53, w: 1.4, h: 1.4, fill: 0xFFE9C5)
    }

    private static func cheek(_ c: CGContext, x: CGFloat, y: CGFloat) {
        c.saveGState()
        c.setAlpha(0.48)
        oval(c, x: x, y: y, w: 8, h: 4.5, fill: 0xE68B79)
        c.restoreGState()
    }

    private static func drawMouth(_ c: CGContext, nose: CGPoint, small: Bool, pose: Pose, yawn: CGFloat, smile: Bool) {
        c.saveGState()
        c.translateBy(x: nose.x, y: nose.y)
        let width: CGFloat = small ? 8 : 11
        let height: CGFloat = small ? 6.5 : 8
        oval(c, x: -4, y: -4, w: width, h: height, fill: eyeInk)
        oval(c, x: -2, y: -3, w: 4, h: 2, fill: 0xBE9285)
        if yawn > 0.05 {
            drawYawn(c, x: -10, y: height - 3, amount: yawn)
        } else if smile {
            path(c, fill: eyeInk, stroke: ink, line: 1.6) { p in
                p.move(to: CGPoint(x: -11, y: 7))
                p.addQuadCurve(to: CGPoint(x: 2, y: 5), control: CGPoint(x: -4, y: 10))
                p.addQuadCurve(to: CGPoint(x: -11, y: 7), control: CGPoint(x: -3, y: 17))
                p.closeSubpath()
            }
            oval(c, x: -7, y: 8.8, w: 4.5, h: 2.5, fill: 0xE58993)
        } else {
            path(c, stroke: ink, line: 1.5) { p in
                p.move(to: CGPoint(x: 0, y: height - 3))
                p.addQuadCurve(to: CGPoint(x: -9, y: height - 0.5),
                               control: CGPoint(x: -4, y: height + 3))
            }
        }
        if pose == .play || pose == .eat {
            oval(c, x: -5, y: height, w: 6, h: 6, fill: 0xEA8D94, stroke: ink)
        }
        if pose == .carry || pose == .carryRun { heldBall(c, centeredAt: CGPoint(x: 5.5, y: 12.5)) }
        c.restoreGState()
    }

    private static func envelope(_ c: CGContext, at grip: CGPoint, sway: CGFloat) {
        c.saveGState()
        c.translateBy(x: grip.x, y: grip.y)
        c.rotate(by: -0.22 + sway)
        path(c, fill: 0xFDEDD0, stroke: 0x755446, line: 1.05) {
            $0.addRoundedRect(in: CGRect(x: -1, y: -11, width: 20, height: 11), cornerWidth: 1, cornerHeight: 1)
        }
        path(c, stroke: 0xC8A27C, line: 0.6) {
            $0.move(to: CGPoint(x: 0, y: -10))
            $0.addLine(to: CGPoint(x: 8, y: -4))
            $0.addLine(to: CGPoint(x: 18, y: -10))
        }
        path(c, fill: 0xFFF5DE, stroke: 0xAB8566, line: 0.65) {
            $0.move(to: CGPoint(x: 0, y: -0.4))
            $0.addLine(to: CGPoint(x: 8.8, y: -6.1))
            $0.addLine(to: CGPoint(x: 18, y: -0.4))
        }
        oval(c, x: 7, y: -7.2, w: 3.6, h: 3.6, fill: 0xBB6C60)
        c.restoreGState()
    }

    private static func heldBall(_ c: CGContext, centeredAt center: CGPoint) {
        oval(c, x: center.x - 6, y: center.y - 6, w: 12, h: 12, fill: 0xBBDA5A, stroke: 0x536930)
        path(c, stroke: 0xFFFAEC, line: 1.15) { p in
            p.move(to: CGPoint(x: center.x - 3, y: center.y + 4.2))
            p.addQuadCurve(to: CGPoint(x: center.x + 3.6, y: center.y - 3.2),
                           control: CGPoint(x: center.x - 0.2, y: center.y - 1.5))
        }
    }

    private static func drawYawn(_ c: CGContext, x: CGFloat, y: CGFloat, amount: CGFloat) {
        let height = 2 + amount * 8
        oval(c, x: x, y: y, w: 12, h: height, fill: 0x653B3F, stroke: ink)
        if amount > 0.3 {
            oval(c, x: x + 3, y: y + height * 0.58, w: 6, h: height * 0.30, fill: 0xE58993)
        }
    }

    private static func greyhoundFace(_ c: CGContext, look: Look, closed: Bool, eye: CGFloat) {
        path(c, fill: look.fur, stroke: ink, line: 2) { p in
            p.move(to: CGPoint(x: -17, y: -8))
            p.addCurve(to: CGPoint(x: 9, y: -12), control1: CGPoint(x: -13, y: -22),
                       control2: CGPoint(x: 2, y: -20))
            p.addQuadCurve(to: CGPoint(x: 33, y: -5), control: CGPoint(x: 22, y: -8))
            p.addQuadCurve(to: CGPoint(x: 29, y: 5), control: CGPoint(x: 37, y: 2))
            p.addQuadCurve(to: CGPoint(x: -2, y: 12), control: CGPoint(x: 8, y: 12))
            p.addQuadCurve(to: CGPoint(x: -17, y: -8), control: CGPoint(x: -16, y: 8))
            p.closeSubpath()
        }
        path(c, fill: look.dark, stroke: ink, line: 1.6) { p in
            p.move(to: CGPoint(x: -3, y: -13))
            p.addQuadCurve(to: CGPoint(x: -15, y: -17), control: CGPoint(x: -10, y: -20))
            p.addQuadCurve(to: CGPoint(x: -23, y: -8), control: CGPoint(x: -20, y: -11))
            p.addQuadCurve(to: CGPoint(x: -12, y: -7), control: CGPoint(x: -23, y: -3))
            p.addQuadCurve(to: CGPoint(x: -3, y: -13), control: CGPoint(x: -9, y: -13))
            p.closeSubpath()
        }
        path(c, stroke: look.light, line: 1.3) { p in
            p.move(to: CGPoint(x: -15, y: -14))
            p.addQuadCurve(to: CGPoint(x: -12, y: -9), control: CGPoint(x: -11, y: -13))
        }
        if closed {
            dogEye(c, x: 0, y: -13, size: eye + 2, closed: true)
        } else {
            path(c, fill: eyeInk) { p in
                p.move(to: CGPoint(x: -2, y: -6))
                p.addCurve(to: CGPoint(x: eye + 2, y: -7), control1: CGPoint(x: 1, y: -17),
                           control2: CGPoint(x: eye - 1, y: -16))
                p.addQuadCurve(to: CGPoint(x: -2, y: -6), control: CGPoint(x: eye / 2, y: 1))
                p.closeSubpath()
            }
            eyeHighlights(c, x: -1, y: -14, width: eye + 2, height: 11)
            cheek(c, x: -5, y: -1)
        }
    }

    private static func yorkieFace(_ c: CGContext, look: Look, closed: Bool, eye: CGFloat) {
        let ears: [CGFloat] = [-14, 5]
        for x in ears {
            path(c, fill: 0xBD8559, stroke: ink, line: 1.9) { p in
                p.move(to: CGPoint(x: x - 8, y: -13))
                p.addQuadCurve(to: CGPoint(x: x - 7, y: -33), control: CGPoint(x: x - 10, y: -31))
                p.addQuadCurve(to: CGPoint(x: x + 9, y: -17), control: CGPoint(x: x + 1, y: -31))
                p.closeSubpath()
            }
            path(c, fill: 0x8B5349) { p in
                p.move(to: CGPoint(x: x - 5, y: -17))
                p.addLine(to: CGPoint(x: x - 5, y: -28))
                p.addLine(to: CGPoint(x: x + 3, y: -18))
                p.closeSubpath()
            }
        }
        path(c, fill: look.light, stroke: ink, line: 2) { p in
            p.move(to: CGPoint(x: -21, y: -1))
            p.addQuadCurve(to: CGPoint(x: -19, y: -12), control: CGPoint(x: -27, y: -1))
            p.addQuadCurve(to: CGPoint(x: -24, y: -14), control: CGPoint(x: -21, y: -14))
            p.addQuadCurve(to: CGPoint(x: -12, y: -19), control: CGPoint(x: -22, y: -19))
            p.addQuadCurve(to: CGPoint(x: 1, y: -22), control: CGPoint(x: -8, y: -23))
            p.addQuadCurve(to: CGPoint(x: 9, y: -25), control: CGPoint(x: 7, y: -27))
            p.addQuadCurve(to: CGPoint(x: 8, y: -21), control: CGPoint(x: 10, y: -23))
            p.addQuadCurve(to: CGPoint(x: 18, y: -19), control: CGPoint(x: 15, y: -24))
            p.addLine(to: CGPoint(x: 15, y: -18))
            p.addQuadCurve(to: CGPoint(x: 23, y: -5), control: CGPoint(x: 21, y: -15))
            p.addQuadCurve(to: CGPoint(x: 26, y: 2), control: CGPoint(x: 29, y: -2))
            p.addQuadCurve(to: CGPoint(x: 24, y: 7), control: CGPoint(x: 30, y: 6))
            p.addQuadCurve(to: CGPoint(x: 11, y: 14), control: CGPoint(x: 20, y: 13))
            p.addQuadCurve(to: CGPoint(x: -3, y: 14), control: CGPoint(x: 2, y: 17))
            p.addQuadCurve(to: CGPoint(x: -9, y: 11), control: CGPoint(x: -9, y: 17))
            p.addQuadCurve(to: CGPoint(x: -17, y: 9), control: CGPoint(x: -15, y: 15))
            p.addQuadCurve(to: CGPoint(x: -21, y: -1), control: CGPoint(x: -24, y: 10))
            p.closeSubpath()
        }
        oval(c, x: -4, y: -3, w: 28, h: 16, fill: 0xF3C183)
        dogEye(c, x: -9, y: -12, size: eye, closed: closed, looksUp: true)
        dogEye(c, x: 10, y: -15, size: eye * 0.73, closed: closed, looksUp: true)
        if !closed {
            path(c, stroke: ink, line: 1.5) { p in
                p.move(to: CGPoint(x: -10, y: -15))
                p.addQuadCurve(to: CGPoint(x: -1, y: -17), control: CGPoint(x: -7, y: -20))
                p.move(to: CGPoint(x: 9, y: -17))
                p.addQuadCurve(to: CGPoint(x: 15, y: -18.5), control: CGPoint(x: 11, y: -21.5))
            }
        }
    }

    private static func retrieverFace(_ c: CGContext, look: Look, blocky: Bool, closed: Bool, eye: CGFloat) {
        let nose = look.muzzle - 3
        let crown: CGFloat = blocky ? -22 : -24
        let chin: CGFloat = blocky ? 14 : 11
        path(c, fill: look.fur, stroke: ink) { p in
            p.move(to: CGPoint(x: -22, y: 0))
            p.addQuadCurve(to: CGPoint(x: -14, y: crown), control: CGPoint(x: -25, y: crown + 2))
            p.addQuadCurve(to: CGPoint(x: 13, y: -11), control: CGPoint(x: 13, y: crown - 2))
            p.addQuadCurve(to: CGPoint(x: nose + 3, y: -4), control: CGPoint(x: 16, y: -5))
            p.addQuadCurve(to: CGPoint(x: nose - 4, y: chin - 2), control: CGPoint(x: nose + 6, y: chin - 1))
            p.addQuadCurve(to: CGPoint(x: -15, y: chin), control: CGPoint(x: 0, y: chin + 3))
            p.addQuadCurve(to: CGPoint(x: -22, y: 0), control: CGPoint(x: -23, y: chin - 2))
            p.closeSubpath()
        }
        path(c, fill: look.dark, stroke: ink, line: 1.8) { p in
            p.move(to: CGPoint(x: -11, y: crown + 4))
            p.addQuadCurve(to: CGPoint(x: -27, y: blocky ? 5 : 11), control: CGPoint(x: -29, y: crown))
            if !blocky {
                p.addQuadCurve(to: CGPoint(x: -18, y: 18), control: CGPoint(x: -29, y: 17))
                p.addQuadCurve(to: CGPoint(x: -13, y: 13), control: CGPoint(x: -15, y: 19))
            }
            p.addQuadCurve(to: CGPoint(x: -10, y: 5), control: CGPoint(x: -17, y: 16))
            p.addQuadCurve(to: CGPoint(x: -11, y: crown + 4), control: CGPoint(x: -4, y: -8))
            p.closeSubpath()
        }
        if !blocky {
            oval(c, x: 10, y: 1, w: 15, h: 8, fill: look.light)
        }
        dogEye(c, x: 3, y: -15, size: eye, closed: closed)
    }

    private static func shepherdFace(_ c: CGContext, look: Look, closed: Bool, eye: CGFloat) {
        path(c, fill: look.fur, stroke: ink) { p in
            p.move(to: CGPoint(x: -20, y: -5))
            p.addQuadCurve(to: CGPoint(x: 6, y: -24), control: CGPoint(x: -21, y: -25))
            p.addQuadCurve(to: CGPoint(x: 17, y: -9), control: CGPoint(x: 15, y: -22))
            p.addQuadCurve(to: CGPoint(x: 28, y: -4), control: CGPoint(x: 23, y: -6))
            p.addQuadCurve(to: CGPoint(x: 21, y: 11), control: CGPoint(x: 31, y: 8))
            p.addQuadCurve(to: CGPoint(x: -14, y: 13), control: CGPoint(x: 9, y: 18))
            p.addQuadCurve(to: CGPoint(x: -20, y: -5), control: CGPoint(x: -24, y: 8))
            p.closeSubpath()
        }
        path(c, fill: look.dark, stroke: ink, line: 1.8) { p in
            p.move(to: CGPoint(x: -8, y: -17))
            p.addQuadCurve(to: CGPoint(x: -21, y: -24), control: CGPoint(x: -16, y: -29))
            p.addLine(to: CGPoint(x: -26, y: -5))
            p.addQuadCurve(to: CGPoint(x: -13, y: 1), control: CGPoint(x: -22, y: -1))
            p.closeSubpath()
        }
        path(c, fill: look.light) { p in
            p.move(to: CGPoint(x: 8, y: -22))
            p.addQuadCurve(to: CGPoint(x: 17, y: -9), control: CGPoint(x: 14, y: -17))
            p.addQuadCurve(to: CGPoint(x: 27, y: -3), control: CGPoint(x: 21, y: -6))
            p.addQuadCurve(to: CGPoint(x: 19, y: 10), control: CGPoint(x: 29, y: 7))
            p.addQuadCurve(to: CGPoint(x: 5, y: 8), control: CGPoint(x: 9, y: 13))
            p.addQuadCurve(to: CGPoint(x: 13, y: -6), control: CGPoint(x: 9, y: -2))
            p.closeSubpath()
        }
        oval(c, x: 0, y: -19, w: 8, h: 3, fill: 0xD7A577)
        dogEye(c, x: 2, y: -14, size: eye, closed: closed)
    }

    private static func sheepdogFace(_ c: CGContext, look: Look, closed: Bool, eye: CGFloat) {
        path(c, fill: look.light, stroke: ink) { p in
            p.move(to: CGPoint(x: -27, y: -6))
            p.addQuadCurve(to: CGPoint(x: -20, y: -19), control: CGPoint(x: -31, y: -17))
            p.addQuadCurve(to: CGPoint(x: -7, y: -23), control: CGPoint(x: -18, y: -27))
            p.addQuadCurve(to: CGPoint(x: 9, y: -23), control: CGPoint(x: 1, y: -29))
            p.addQuadCurve(to: CGPoint(x: 21, y: -13), control: CGPoint(x: 19, y: -27))
            p.addQuadCurve(to: CGPoint(x: 26, y: 0), control: CGPoint(x: 30, y: -12))
            p.addQuadCurve(to: CGPoint(x: 24, y: 13), control: CGPoint(x: 33, y: 11))
            p.addQuadCurve(to: CGPoint(x: 11, y: 18), control: CGPoint(x: 21, y: 21))
            p.addQuadCurve(to: CGPoint(x: -4, y: 18), control: CGPoint(x: 4, y: 24))
            p.addQuadCurve(to: CGPoint(x: -18, y: 14), control: CGPoint(x: -15, y: 22))
            p.addQuadCurve(to: CGPoint(x: -27, y: -6), control: CGPoint(x: -30, y: 15))
            p.closeSubpath()
        }
        dogEye(c, x: 6, y: -12, size: eye - 1, closed: closed)
        path(c, fill: look.light, stroke: look.dark, line: 1.45) { p in
            p.move(to: CGPoint(x: -19, y: -15))
            p.addQuadCurve(to: CGPoint(x: -11, y: 1), control: CGPoint(x: -21, y: -1))
            p.addQuadCurve(to: CGPoint(x: -5, y: -4), control: CGPoint(x: -6, y: 1))
            p.addQuadCurve(to: CGPoint(x: 5, y: -2), control: CGPoint(x: -2, y: 2))
            p.addLine(to: CGPoint(x: 8, y: -7))
            p.addQuadCurve(to: CGPoint(x: 17, y: -7), control: CGPoint(x: 15, y: -4))
            p.addQuadCurve(to: CGPoint(x: 14, y: -21), control: CGPoint(x: 20, y: -15))
        }
        oval(c, x: 10, y: 1, w: 16, h: 11, fill: 0xE2DCD1)
    }

    private static func catFace(_ c: CGContext, look: Look, age: Int, eyesClosed: Bool, yawn: CGFloat) {
        for x in [-12.0, 12.0] {
            path(c, fill: look.fur, stroke: ink) { p in
                p.move(to: CGPoint(x: x - 10, y: -12))
                p.addQuadCurve(to: CGPoint(x: x - 3, y: -31), control: CGPoint(x: x - 9, y: -33))
                p.addLine(to: CGPoint(x: x + 9, y: -15))
                p.closeSubpath()
            }
            path(c, fill: 0xD7999A) { p in
                p.move(to: CGPoint(x: x - 5, y: -17))
                p.addLine(to: CGPoint(x: x - 3, y: -26))
                p.addLine(to: CGPoint(x: x + 3, y: -17))
                p.closeSubpath()
            }
        }
        oval(c, x: -22, y: -24, w: 47, h: 37, fill: look.fur, stroke: ink)
        for x in [-5.0, 3.0, 10.0] {
            path(c, stroke: look.dark, line: 1.9) { p in
                p.move(to: CGPoint(x: x, y: -21))
                p.addQuadCurve(to: CGPoint(x: x + 2, y: -16), control: CGPoint(x: x + 2, y: -18))
            }
        }
        let eye: CGFloat = age == 0 ? 9.4 : 7.7
        for x in [-7.0, 10.0] {
            if eyesClosed {
                path(c, stroke: ink, line: 1.6) { p in
                    p.move(to: CGPoint(x: x, y: -8))
                    p.addQuadCurve(to: CGPoint(x: x + eye, y: -8), control: CGPoint(x: x + eye / 2, y: -5))
                }
            } else {
                oval(c, x: x, y: -13, w: eye, h: eye + 1.5, fill: eyeInk)
                eyeHighlights(c, x: x, y: -13, width: eye, height: eye + 1.5)
            }
        }
        oval(c, x: 0, y: -4, w: 23, h: 14, fill: look.light)
        if !eyesClosed { cheek(c, x: -9, y: -1) }
        path(c, fill: 0xA56869, stroke: ink, line: 1.2) { p in
            p.move(to: CGPoint(x: 9, y: -2))
            p.addQuadCurve(to: CGPoint(x: 16, y: -2), control: CGPoint(x: 12.5, y: -4))
            p.addQuadCurve(to: CGPoint(x: 12.5, y: 2), control: CGPoint(x: 14, y: 1))
            p.closeSubpath()
        }
        if yawn > 0.05 {
            drawYawn(c, x: 6.5, y: 2, amount: yawn)
        } else {
            path(c, stroke: ink, line: 1.35) { p in
                p.move(to: CGPoint(x: 12.5, y: 2))
                p.addQuadCurve(to: CGPoint(x: 7, y: 5), control: CGPoint(x: 11, y: 7))
                p.move(to: CGPoint(x: 12.5, y: 2))
                p.addQuadCurve(to: CGPoint(x: 17, y: 5), control: CGPoint(x: 15, y: 7))
            }
        }
        path(c, stroke: ink, line: 1.35) { p in
            for y in [-1.0, 4.0] {
                p.move(to: CGPoint(x: 0, y: y + 3))
                p.addLine(to: CGPoint(x: -12, y: y))
                p.move(to: CGPoint(x: 22, y: y + 3))
                p.addLine(to: CGPoint(x: 32, y: y))
            }
        }
    }

    private static func bed(_ c: CGContext, decoration: BedDecoration, front: Bool) {
        if BedSprites.draw(decoration, front: front, in: c) { return }
        let color = decoration.color.fabric
        if !front {
            oval(c, x: -58, y: -1, w: 116, h: 10, fill: 0xBBC5BB)
            round(c, rect: CGRect(x: -55, y: -28, width: 110, height: 34), radius: 17,
                  fill: color.mid, stroke: color.trim)
            round(c, rect: CGRect(x: -47, y: -23, width: 94, height: 24), radius: 12,
                  fill: color.light, stroke: decoration.color == .sage ? 0x78927C : color.shade)
            round(c, rect: CGRect(x: 13, y: -31, width: 36, height: 17), radius: 8,
                  fill: 0xF6D8A7, stroke: 0x835E50)
        } else {
            round(c, rect: CGRect(x: -55, y: -9, width: 110, height: 15), radius: 7,
                  fill: color.shade, stroke: color.trim)
            path(c, stroke: decoration.color == .sage ? 0xBBD4AC : color.mid, line: 1.5) { p in
                p.move(to: CGPoint(x: -43, y: -3))
                p.addLine(to: CGPoint(x: 43, y: -3))
            }
        }
    }

    private static func bowl(_ c: CGContext, facing: CGFloat) {
        c.saveGState()
        c.scaleBy(x: facing, y: 1)
        c.translateBy(x: 42, y: 0)
        path(c, fill: 0x63A996, stroke: ink) { p in
            p.move(to: CGPoint(x: -10, y: -1))
            p.addQuadCurve(to: CGPoint(x: 10, y: -1), control: CGPoint(x: 0, y: 3))
            p.addLine(to: CGPoint(x: 8, y: -8))
            p.addLine(to: CGPoint(x: -8, y: -8))
            p.closeSubpath()
        }
        oval(c, x: -7, y: -10, w: 14, h: 4, fill: 0xF7C683)
        c.restoreGState()
    }

    static func color(_ rgb: UInt32) -> CGColor {
        CGColor(red: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }

    private static func oval(_ c: CGContext, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat,
                             fill: UInt32, stroke: UInt32? = nil) {
        path(c, fill: fill, stroke: stroke) { $0.addEllipse(in: CGRect(x: x, y: y, width: w, height: h)) }
    }

    private static func round(_ c: CGContext, rect: CGRect, radius: CGFloat, fill: UInt32, stroke: UInt32) {
        path(c, fill: fill, stroke: stroke, line: 1.8) {
            $0.addRoundedRect(in: rect, cornerWidth: radius, cornerHeight: radius)
        }
    }

    private static func path(_ c: CGContext, fill: UInt32? = nil, stroke: UInt32? = nil,
                             line: CGFloat = 2.1, _ make: (CGMutablePath) -> Void) {
        let path = CGMutablePath()
        make(path)
        c.addPath(path)
        c.setLineWidth(line)
        c.setLineJoin(.round)
        c.setLineCap(.round)
        if let fill { c.setFillColor(color(fill)) }
        if let stroke { c.setStrokeColor(color(stroke)) }
        c.drawPath(using: fill == nil ? .stroke : stroke == nil ? .fill : .fillStroke)
    }
}

final class PuppyCanvas: NSView {
    static let artHeight: CGFloat = 98
    static let headroom: CGFloat = 30

    override var isFlipped: Bool { true }
    var artBounds: CGRect {
        CGRect(x: bounds.minX, y: bounds.maxY - Self.artHeight, width: bounds.width, height: Self.artHeight)
    }
    var coat = 0
    var breed = Breed.mixed
    var dogLook = DogLook.classic
    var stage = 0
    var pose = Pose.idle
    var facing: CGFloat = 1
    var time = 1.0
    var phase = 0.0
    var visitor = false
    var inBed = false
    var onSharedCushion = false
    var bedNudge: CGFloat = 0
    var rest: DogRest.Motion?
    var house: DogHouse.Motion?
    var showsBowl = true
    var showsGround = true
    var turnProgress: CGFloat?
    var tugShift: CGFloat = 0
    var tugStep: Double?
    var tugStance: TugStance?
    var tugResting = false
    var walkStep: Double?
    var leashOpacity: CGFloat = 0
    var grassMotion: GrassMotion?
    var holdsLetter = false
    var bite: CGFloat = 0
    var diningDip: CGFloat = 0
    var drinking: DrinkingMotion?
    var meal: MealMotion?
    var playToy: DogToy?
    var toyGesture: ToyGesture?
    var sleepElapsed = 0.0
    var waking = false
    var bedDecoration = BedDecoration()
    var wardrobe = DogWardrobe()
    var caption = ""
    var click: (() -> Void)?
    var contextClick: (() -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { click?() }
    override func rightMouseDown(with event: NSEvent) { contextClick?() }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let dream = DogDream(elapsed: sleepElapsed)
        let asleepInHouse: Bool
        if case .settled(_, let peek) = house { asleepInHouse = peek == nil } else { asleepInHouse = false }
        let sleepingDog = pose == .sleep && !waking && breed != .cat
            && (inBed && bedDecoration.style == .house ? asleepInHouse : rest == nil || rest?.sleepPose != nil)
        PuppyArt.draw(in: context, rect: artBounds, coat: coat, stage: stage, pose: pose,
                      facing: facing, time: time, phase: phase, visitor: visitor,
                      breed: breed, inBed: inBed, bedDecoration: bedDecoration, wardrobe: wardrobe,
                      showsBowl: showsBowl, tugShift: tugShift, tugStep: tugStep,
                      tugStance: tugStance, tugResting: tugResting, bite: bite, diningDip: diningDip,
                      drinking: drinking, meal: meal,
                      dreamTwitch: sleepingDog && time != 1 ? dream.twitch : 0, rest: rest,
                      walkStep: walkStep, holdsLetter: holdsLetter, dogLook: dogLook,
                      onSharedCushion: onSharedCushion, bedNudge: bedNudge, house: house, showsGround: showsGround, turnProgress: turnProgress,
                      leashOpacity: leashOpacity, grassMotion: grassMotion, playToy: playToy, toyGesture: toyGesture)
        if sleepingDog && caption.isEmpty {
            context.saveGState()
            context.translateBy(x: 0, y: artBounds.minY)
            dream.draw(in: context, bounds: artBounds, facing: facing, reduced: time == 1)
            context.restoreGState()
        }
        let label = caption.isEmpty ? (pose == .sleep && !waking && !inBed && !sleepingDog ? "z z" : pose == .shy ? "…" : "") : caption
        guard !label.isEmpty else { return }
        let paper = NSColor(srgbRed: 1, green: 0.98, blue: 0.93, alpha: 0.98)
        let ink = NSColor(srgbRed: 0.24, green: 0.17, blue: 0.17, alpha: 1)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        let text = NSAttributedString(string: label, attributes: [
            .font: NSFont.systemFont(ofSize: 10, weight: .semibold), .foregroundColor: ink, .paragraphStyle: paragraph
        ])
        let width = min(124, ceil(text.size().width))
        let labelTop: CGFloat = breed.largeDogGait == nil ? artBounds.minY + 4 : 4
        let pill = CGRect(x: bounds.midX - width / 2 - 6, y: labelTop, width: width + 12, height: 17)
        paper.setFill()
        NSBezierPath(roundedRect: pill, xRadius: 7, yRadius: 7).fill()
        text.draw(with: CGRect(x: pill.minX + 6, y: pill.minY + 2.5, width: width, height: 14),
                  options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }
}
