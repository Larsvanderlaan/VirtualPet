import AppKit

enum Pose {
    case idle, run, walk, sleep, eat, spin, shy, play, sniff, carry, carryRun, stretch, bow
    case paw, roll, loaf, pounce, tug, bark, petting, bellyRub, happy, pant, lonely, chew
    case sneeze, tailChase, boneRun, chewBone, mealDip, curious, sleepy, yawn, excited, drink, scent, sit
}

struct PuppyArt {
    private static let ink: UInt32 = 0x483433
    private static let eyeInk: UInt32 = 0x34252A

    private struct CatCoat {
        let fur: UInt32
        let dark: UInt32
        let light: UInt32

        init(_ coat: Int) {
            let colors: [(UInt32, UInt32, UInt32)] = [
                (0xD39459, 0x966140, 0xF8DDB4), (0x8A91A5, 0x57617C, 0xECDCE2),
                (0xB98C76, 0x78584A, 0xF5DED1), (0xAF9B71, 0x7F704F, 0xFFF1D3)
            ]
            (fur, dark, light) = colors[min(colors.count - 1, max(0, coat))]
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
                     playToy: DogToy? = nil, toyGesture: ToyGesture? = nil, sit: DogSit.Frame? = nil) {
        if breed == .cat {
            drawCat(in: context, rect: rect, coat: coat, stage: stage, pose: pose, facing: facing,
                    time: time, phase: phase, inBed: inBed, bedDecoration: bedDecoration,
                    showsBowl: showsBowl, showsGround: showsGround, bite: bite)
            return
        }

        guard let sprites = DogSprites.forPet(breed, stage: stage, look: dogLook) else { return }
        if inBed && bedDecoration.style == .house {
            drawHouse(sprites, in: context, rect: rect, breed: breed, stage: stage, facing: facing, time: time,
                      decoration: bedDecoration, wardrobe: wardrobe, motion: house ?? .settled(elapsed: 0))
            return
        }
        drawDog(sprites, breed: breed, in: context, rect: rect, stage: stage, pose: pose,
                facing: facing, time: time, phase: phase, visitor: visitor, inBed: inBed,
                bedDecoration: bedDecoration, wardrobe: wardrobe, showsBowl: showsBowl, tugShift: tugShift,
                tugStep: tugStep, tugStance: tugStance, tugResting: tugResting,
                bite: bite, diningDip: diningDip, drinking: drinking, meal: meal,
                dreamTwitch: dreamTwitch, rest: rest, walkStep: walkStep, holdsLetter: holdsLetter,
                onSharedCushion: onSharedCushion, bedNudge: bedNudge, showsGround: showsGround,
                turnProgress: turnProgress, leashOpacity: leashOpacity, grassMotion: grassMotion,
                playToy: playToy, toyGesture: toyGesture, sit: sit)
    }

    private static func drawCat(in context: CGContext, rect: CGRect, coat: Int, stage: Int, pose: Pose,
                                facing: CGFloat, time: Double, phase: Double, inBed: Bool,
                                bedDecoration: BedDecoration, showsBowl: Bool, showsGround: Bool, bite: CGFloat) {
        let look = CatCoat(coat)
        let age = min(2, max(0, stage))
        let grow: CGFloat = [0.84, 0.94, 1.02][age] * 0.92
        let head: CGFloat = [1.10, 1.03, 0.98][age] * 0.94
        let adultLegs: CGFloat = [0.72, 0.92, 1.11][age] * 13
        let half: CGFloat = [0.45, 0.49, 0.52][age] * 60
        let scale = min(rect.width / 120, rect.height / 98)
        let sleeping = pose == .sleep
        let tucked = sleeping || pose == .loaf
        let belly = -(tucked ? 7 : adultLegs) - 5
        let top = belly - 25
        let lively = pose == .run || pose == .play || pose == .carryRun || pose == .walk
        let step = lively ? CGFloat(sin(time * 14)) : 0
        let hop = pose == .pounce ? CGFloat(sin(Double.pi * phase)) * 12
            : [.play, .spin].contains(pose) ? abs(CGFloat(sin(Double.pi * 2 * phase))) * 9 : 0
        let spin = pose == .spin ? CGFloat(cos(phase * .pi * 4)) : 1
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
        context.translateBy(x: 0, y: -(hop + bob) + (inBed ? -8 : 0) + (pose == .eat && time != 1 ? bite : 0))
        if pose == .roll || pose == .bellyRub {
            context.translateBy(x: 0, y: -29)
            context.scaleBy(x: 0.78, y: 0.78)
            context.rotate(by: pose == .bellyRub ? .pi : CGFloat(phase) * .pi * 2)
            context.translateBy(x: 0, y: 29)
        }
        context.scaleBy(x: (spin < 0 ? -facing : facing) * max(0.23, abs(spin)) * grow,
                        y: grow * (restingHeight + breath))

        catTail(context, look: look, x: -half + 3, y: top + 9 + torsoSlope * 3,
                wag: sleeping ? -0.42 : CGFloat(sin(time * (lively ? 19 : 8))) * 0.26)
        if !tucked {
            let placement: [CGFloat] = [-0.70, -0.29, 0.34, 0.72]
            for (index, position) in placement.enumerated() {
                let x = position * half
                let far = index.isMultiple(of: 2)
                let swing = step * (far ? 5 : -5)
                let reaching = pose == .paw && index == 3
                let lift = reaching ? CGFloat(13) : max(0, swing * 0.7)
                let foot = x + swing + (reaching ? 8 : 0) + stretch * (position > 0 ? 20 : -7)
                let legTop = belly - 8 + torsoSlope * (x + half)
                catLeg(context, x: x, y: legTop, foot: foot, lift: lift, fill: far ? look.dark : look.light)
            }
        }
        context.saveGState()
        context.concatenate(CGAffineTransform(a: 1, b: torsoSlope, c: 0, d: 1, tx: 0, ty: shoulderDrop / 2))
        catBody(context, look: look, half: half, top: top, belly: belly)
        context.restoreGState()
        if tucked {
            oval(context, x: half - 21, y: belly - 1, w: 21, h: 8, fill: look.light, stroke: ink)
        }
        if pose == .pounce {
            oval(context, x: half + 7, y: -8, w: 12, h: 10, fill: 0xC987A3, stroke: ink)
        }
        let lowering: CGFloat = sleeping ? 11 : pose == .eat ? 12 + abs(step) * 2 : pose == .sniff ? 7 : pose == .shy ? 4 : 0
        let headX = half - (sleeping ? 16 : 13) + stretch * 4
        let headY = top + lowering + torsoSlope * (headX + half) + stretch * 4
        let tilt: CGFloat = pose == .eat ? 0.26 : sleeping ? 0.16 : pose == .shy ? -0.12 : stretch * 0.17
        oval(context, x: headX - 9, y: headY + 8, w: 21, h: 10, fill: 0x5ABC9B, stroke: ink)
        if !sleeping { oval(context, x: headX + 6, y: headY + 14, w: 6, h: 7, fill: 0xFFE293, stroke: ink) }
        context.translateBy(x: headX, y: headY)
        context.rotate(by: tilt)
        context.scaleBy(x: head, y: head)
        let eyesClosed = sleeping || pose == .loaf || pose == .petting || yawn > 0.14
            || time.truncatingRemainder(dividingBy: 4.7) > 4.55
        catFace(context, look: look, age: age, eyesClosed: eyesClosed, yawn: yawn)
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
                                playToy: DogToy? = nil, toyGesture: ToyGesture? = nil, sit: DogSit.Frame? = nil) {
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
            oval(c, x: -width + chaseOffset.x * facing, y: -2 + chaseOffset.y, w: 2 * width, h: 9, fill: ink)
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
        let sittingArt = pose == .sit ? sit.flatMap(sprites.sittingArt) : nil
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
            if let sittingArt {
                motionArt = sittingArt
            } else if let grassMotion {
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
                    || sittingArt != nil
                let clothingFrame: DogSprites.Frame = sit.map { $0.seated > 0.5 ? .paw : .idle }
                    ?? grassMotion.map { $0.lowering > 0.4 ? .sniff : .idle }
                    ?? toyGesture.map { $0.dip >= 0.4 ? .sniff : .idle }
                    ?? ((lowering ?? 1) < 0.4 ? .idle : frame)
                DogClothes.draw(wardrobe, for: sprites, breed: breed, stage: stage, frame: clothingFrame, sleepArt: art,
                                motionArt: movingClothes ? tuck ?? motionArt : nil, in: c)
                c.restoreGState()
            }
            if pose == .sit, let age = sit?.treatAge, let mouth = sprites.sitFit?.muzzle {
                DogSitArt.drawTreat(in: c, at: mouth, age: age)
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

    private static func catLeg(_ c: CGContext, x: CGFloat, y: CGFloat, foot: CGFloat, lift: CGFloat, fill: UInt32) {
        let width: CGFloat = 6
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

    private static func catTail(_ c: CGContext, look: CatCoat, x: CGFloat, y: CGFloat, wag: CGFloat) {
        c.saveGState()
        c.translateBy(x: x, y: y)
        c.rotate(by: wag)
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
    }

    private static func catBody(_ c: CGContext, look: CatCoat, half: CGFloat, top: CGFloat, belly: CGFloat) {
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
        for (x, offset) in [(-12.0, CGFloat(4)), (-3.0, 0), (6.0, 2)] {
            path(c, stroke: look.dark, line: 2) { p in
                p.move(to: CGPoint(x: x, y: top + 4 + offset))
                p.addQuadCurve(to: CGPoint(x: x + 3, y: top + 11 + offset),
                               control: CGPoint(x: x + 3, y: top + 7 + offset))
            }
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

    private static func catFace(_ c: CGContext, look: CatCoat, age: Int, eyesClosed: Bool, yawn: CGFloat) {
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
    var sit: DogSit.Frame?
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
                      leashOpacity: leashOpacity, grassMotion: grassMotion, playToy: playToy,
                      toyGesture: toyGesture, sit: sit)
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
