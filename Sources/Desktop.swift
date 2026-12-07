import AppKit
import Foundation

enum SoloPlay { case fetch, cursor, tug, bone, walk, toy, hiddenTreat }
enum PlayPlacement { case ball, treat }

@MainActor
final class DogWindow {
    let window: NSPanel
    let canvas = PuppyCanvas(frame: NSRect(x: 0, y: 0, width: 144,
                                           height: PuppyCanvas.artHeight + PuppyCanvas.headroom))
    var x = CGFloat.zero
    var target: CGFloat?
    var speed: CGFloat = 62
    var pose = Pose.idle
    var until = 0.0
    var duration = 1.0
    var arrival: Pose?
    var arrivalDuration = 1.0
    private var arrivalFacing: CGFloat?
    private var slowArrival = false
    var travelPose = Pose.run
    var captionUntil = 0.0
    private(set) var rest: DogRest?
    private var startsSettled = false
    var sharedPillow: (x: CGFloat, rise: CGFloat)?
    var fetchLaneHeight: CGFloat = 0
    private var sleepFacing: CGFloat?
    private var wakingAt: Double?
    private var approachBed: NSPanel?
    private var walkCycle = 0.0
    var guidedWalkStep: Double?
    private var houseEntry: (center: CGFloat, offset: CGFloat)?
    private var leavingHouseAt: Double?
    private var leavingBedAt: Double?
    private var departedBed: (x: CGFloat, until: Double)?
    private var peekingAt: Double?
    private var nextPeekAt = 0.0
    private var mouseAtDoor = false
    private let reduceMotion: () -> Bool
    private var sit: DogSit?
    private var sitTreatAvailable = false
    var onSitWaitEnded: (() -> Void)?

    var isResting: Bool {
        rest != nil || departedBed != nil || (canvas.breed == .cat && pose == .sleep && target == nil
                       && until > ProcessInfo.processInfo.systemUptime)
    }
    var isLeavingBed: Bool { wakingAt != nil || leavingBedAt != nil || leavingHouseAt != nil || departedBed != nil }

    init(visitor: Bool = false,
         reduceMotion: @escaping () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }) {
        self.reduceMotion = reduceMotion
        window = NSPanel(contentRect: canvas.bounds, styleMask: [.borderless, .nonactivatingPanel],
                         backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenNone, .ignoresCycle]
        window.contentView = canvas
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        canvas.visitor = visitor
    }

    func act(_ pose: Pose, for seconds: Double, now: Double) {
        clearSit()
        self.pose = pose
        duration = seconds
        until = now + seconds
        target = nil
        arrival = nil
        if pose != .sleep {
            clearRest()
        }
    }

    func move(to x: CGFloat, speed: CGFloat, then pose: Pose = .idle, seconds: Double = 1,
              traveling: Pose = .run, facing: CGFloat? = nil, slowArrival: Bool = false) {
        clearSit()
        clearRest()
        arrivalFacing = facing
        self.slowArrival = slowArrival
        if target == nil && (traveling == .walk || canvas.breed == .dachshund) {
            walkCycle = 0
        }
        target = x
        self.speed = speed
        arrival = pose
        arrivalDuration = seconds
        travelPose = traveling
    }

    func beginSit(at time: Double) {
        act(.sit, for: .infinity, now: time)
        sit = DogSit()
        sitTreatAvailable = true
    }

    func rewardSit(at time: Double) -> Bool {
        sit?.giveTreat(at: time) == true
    }

    func cancelSit(at time: Double) {
        if sit != nil { act(.idle, for: 0, now: time) }
    }

    func cancelSitWait(at time: Double) {
        if sit?.awaitsTreat(at: time) == true { cancelSit(at: time) }
    }

    private func clearSit() {
        if sit != nil {
            pose = .idle
            until = 0
        }
        sit = nil
        finishSitWait()
    }

    private func finishSitWait() {
        guard sitTreatAvailable else { return }
        sitTreatAvailable = false
        onSitWaitEnded?()
    }

    func goToBed(at bedX: CGFloat, for seconds: Double, now: Double, alreadyTuckedIn: Bool = false,
                 sharedRest: DogRest? = nil, facing: CGFloat? = nil) {
        departedBed = nil
        hideApproachBed()
        let style = sharedRest == nil ? canvas.bedDecoration.style : .classic
        let nextRest = sharedRest ?? DogRest(
            pose: style == .house ? DogSleepPose.forHouse(canvas.breed, stage: canvas.stage)
                : DogSleepPose.choose(for: canvas.breed, stage: canvas.stage),
            style: style
        )
        clearRest()
        startsSettled = alreadyTuckedIn || reduceMotion()
        let direction: CGFloat = bedX == x ? canvas.facing : bedX > x ? 1 : -1
        let offset = style == .house && !startsSettled
            ? -direction * min(abs(bedX - x), DogHouse(breed: canvas.breed, stage: canvas.stage).approach) : 0
        let arrivalX = bedX + offset
        let duration = seconds + (startsSettled ? 0 : nextRest.settleDuration)
        if startsSettled || abs(arrivalX - x) < 2 {
            if style == .house && !startsSettled { canvas.facing = direction }
            x = bedX
            act(.sleep, for: duration, now: now)
        } else {
            let pace: CGFloat
            switch canvas.breed {
            case .boxer: pace = canvas.stage <= 0 ? 41 : 49
            case .dachshund: pace = canvas.stage <= 0 ? 44 : 52
            case .yorkie, .corgi, .pug: pace = 76
            default: pace = canvas.breed.largeDogGait?.walkPace ?? 88
            }
            move(to: arrivalX, speed: max(pace, abs(arrivalX - x) / 6.5),
                 then: .sleep, seconds: duration, traveling: .walk)
        }
        rest = nextRest
        sleepFacing = facing
        if style == .house { houseEntry = (bedX, offset) }
    }

    private func clearRest() {
        rest = nil
        wakingAt = nil
        sleepFacing = nil
        houseEntry = nil
        leavingHouseAt = nil
        leavingBedAt = nil
        peekingAt = nil
        mouseAtDoor = false
    }

    @discardableResult
    func leaveBed(at time: Double) -> Bool {
        guard let rest, pose == .sleep, target == nil else { return false }
        if isLeavingBed { return true }
        if reduceMotion() {
            act(.idle, for: 0.8, now: time)
            return true
        }
        if rest.style == .house { leavingHouseAt = time }
        else { leavingBedAt = time }
        peekingAt = nil
        return true
    }

    func beginWaking(at time: Double) {
        wakingAt = time
    }

    func settling(at time: Double) -> Bool {
        if peekingAt != nil || isLeavingBed { return true }
        guard let rest, !startsSettled, !reduceMotion() else { return false }
        return target != nil || time - until + duration < rest.settleDuration
    }

    func extendRest(to seconds: Double) {
        if target != nil {
            arrivalDuration = max(arrivalDuration, seconds)
        } else {
            let extra = max(0, seconds - duration)
            duration += extra
            until += extra
        }
    }

    func hideApproachBed() {
        if approachBed?.isVisible == true { approachBed?.orderOut(nil) }
    }

    private func showApproachBed(at x: CGFloat, floor: CGFloat) {
        if approachBed == nil {
            let bedRect = NSRect(origin: .zero, size: canvas.artBounds.size)
            let bed = NSPanel(contentRect: bedRect, styleMask: [.borderless, .nonactivatingPanel],
                              backing: .buffered, defer: false)
            bed.isOpaque = false
            bed.backgroundColor = .clear
            bed.hasShadow = false
            bed.hidesOnDeactivate = false
            bed.level = window.level
            bed.collectionBehavior = window.collectionBehavior
            bed.ignoresMouseEvents = true
            bed.contentView = ApproachingBedCanvas(frame: bedRect)
            approachBed = bed
        }
        guard let bed = approachBed, let art = bed.contentView as? ApproachingBedCanvas else { return }
        art.decoration = canvas.bedDecoration
        art.breed = canvas.breed
        art.stage = canvas.stage
        bed.setFrameOrigin(NSPoint(x: x - canvas.bounds.width / 2, y: floor))
        if !bed.isVisible { bed.order(.below, relativeTo: window.windowNumber) }
    }

    func say(_ words: String, for seconds: Double, now: Double) {
        canvas.caption = words
        captionUntil = now + seconds
    }

    private var tugStride = 0.0

    func tugStep(to position: CGFloat, moving: Bool) {
        let distance = (position - x) * canvas.facing
        x = position
        if moving && abs(distance) > 0.10 {
            let stride: CGFloat
            switch canvas.breed {
            case .boxer: stride = 18
            case .dachshund:
                stride = 12 * PuppyArt.spriteGrowth(for: .dachshund, stage: canvas.stage)
            default:
                stride = canvas.breed.largeDogGait.map {
                    $0.tugStride * PuppyArt.spriteGrowth(for: canvas.breed, stage: canvas.stage)
                } ?? 32
            }
            tugStride = (tugStride + Double(distance / stride)).truncatingRemainder(dividingBy: 1)
            canvas.tugStep = tugStride
        } else {
            canvas.tugStep = nil
        }
    }

    func draw(floor: CGFloat, now: Double, delta: Double, bedFloor: CGFloat? = nil,
              allowsClick: Bool = true, airborne: Bool = false) {
        let reduced = reduceMotion()
        canvas.sit = nil
        if var sit, !airborne {
            sit.start(at: now)
            self.sit = sit
            if let frame = sit.frame(at: now, reduced: reduced) {
                canvas.sit = frame
                if !sit.awaitsTreat(at: now) { finishSitWait() }
            } else {
                act(.idle, for: 0.5, now: now)
            }
        }
        var current = pose
        canvas.walkStep = guidedWalkStep
        if let target {
            let difference = target - x
            let requestedPace = travelPose == .walk ? min(speed, max(32, abs(difference) * 2.2))
                : slowArrival ? min(speed, max(38, abs(difference) * 5)) : speed
            let breed = canvas.breed
            let growth = PuppyArt.spriteGrowth(for: breed, stage: canvas.stage)
            let walkStride = breed.walkStride(stage: canvas.stage) * growth
            let runPace = breed.largeDogGait.map { $0.walkPace * 1.5 } ?? (breed == .boxer ? 65 : .infinity)
            let pace: CGFloat
            if breed == .dachshund {
                pace = min(requestedPace, 168 * growth)
            } else if travelPose == .walk && runPace.isInfinite && breed != .cat {
                // Short-legged breeds take more steps without racing through the walk cycle.
                pace = min(requestedPace, walkStride * (canvas.stage <= 0 ? 3.2 : 2.8))
            } else {
                pace = requestedPace
            }
            let stride = pace * delta
            if abs(difference) <= stride || reduced {
                x = houseEntry?.center ?? target
                if let arrivalFacing { canvas.facing = arrivalFacing }
                act(arrival ?? .idle, for: arrivalDuration, now: now)
                current = pose
            } else {
                canvas.facing = difference < 0 ? -1 : 1
                x += difference < 0 ? -stride : stride
                current = slowArrival && travelPose == .run && pace < 85 ? .walk : travelPose
                if breed == .dachshund {
                    if current == .walk && pace > 64 * growth { current = .run }
                    let length = current == .walk ? walkStride : 35 * growth
                    walkCycle = (walkCycle + stride / length).truncatingRemainder(dividingBy: 1)
                    canvas.walkStep = walkCycle
                } else if current == .walk {
                    if pace > runPace {
                        current = .run
                    } else {
                        walkCycle = (walkCycle + stride / walkStride).truncatingRemainder(dividingBy: 1)
                        canvas.walkStep = walkCycle
                    }
                }
            }
        } else if let leavingHouseAt {
            if now - leavingHouseAt >= DogHouse.leaveDuration || reduced {
                x -= canvas.facing * DogHouse(breed: canvas.breed, stage: canvas.stage).approach
                canvas.facing = -canvas.facing
                act(.stretch, for: 1.2, now: now)
                current = .stretch
            }
        } else if let leavingBedAt, let rest {
            if now - leavingBedAt >= rest.wakeDuration || reduced {
                let bedX = x
                let shared = sharedPillow != nil
                let stride = min(42, max(24, canvas.breed.walkStride(stage: canvas.stage) * 0.8))
                if let frame = window.screen?.visibleFrame,
                   !(frame.minX + 60...frame.maxX - 60).contains(x + canvas.facing * stride) {
                    canvas.facing = -canvas.facing
                }
                move(to: x + canvas.facing * stride, speed: 48, seconds: 1.2, traveling: .walk)
                if !shared { departedBed = (bedX, now + 1.8) }
                current = .walk
            }
        } else if now >= until {
            if !leaveBed(at: now) {
                pose = .idle
                clearRest()
            }
            current = pose
        }
        let cushionRise = sharedPillow.map { VisitNap.rise(at: x, toward: $0) } ?? 0
        let origin = NSPoint(x: x - canvas.bounds.width / 2, y: floor + cushionRise + fetchLaneHeight)
        if window.frame.origin != origin { window.setFrameOrigin(origin) }
        if let target, rest != nil, sharedPillow == nil {
            approachBed?.alphaValue = 1
            showApproachBed(at: houseEntry?.center ?? target, floor: bedFloor ?? floor)
        } else if let departedBed, now < departedBed.until {
            showApproachBed(at: departedBed.x, floor: bedFloor ?? floor)
            approachBed?.alphaValue = min(1, max(0, (departedBed.until - now) / 0.55))
        } else { departedBed = nil; hideApproachBed() }

        let mouse = NSEvent.mouseLocation
        let sleeping = current == .sleep
        if sleeping, let sleepFacing { canvas.facing = sleepFacing }
        let inBed = sleeping && !canvas.visitor && sharedPillow == nil
        let petHeight: CGFloat = canvas.breed.largeDogGait != nil ? 103
            : canvas.breed == .italianGreyhound ? 88 : 76
        let house = inBed && canvas.bedDecoration.style == .house
        let door = house ? DogHouse(breed: canvas.breed, stage: canvas.stage).doorBounds : .null
        let clickRect = house ? NSRect(x: x + door.minX, y: floor + 11 - door.maxY, width: door.width, height: door.height)
            : inBed ? NSRect(x: x - 55, y: floor + 3, width: 110, height: 53)
            : NSRect(x: x - 51, y: floor + 8 + (canvas.tugStance?.lift ?? 0), width: 102, height: petHeight)
        let interactive = allowsClick && !airborne && canvas.leashOpacity == 0 && canvas.click != nil && clickRect.contains(mouse)
        if window.ignoresMouseEvents == interactive { window.ignoresMouseEvents = !interactive }

        canvas.time = reduced ? 1 : now
        canvas.showsGround = !airborne
        canvas.pose = airborne ? .pounce
            : reduced && [.run, .walk, .play, .spin, .roll, .pounce, .tailChase].contains(current) ? .idle : current
        canvas.inBed = inBed
        canvas.waking = isLeavingBed
        canvas.house = nil
        canvas.onSharedCushion = cushionRise > 4
        if sleeping, let rest {
            let age = max(0, now - until + duration) + (startsSettled ? rest.settleDuration : 0)
            let elapsed = age
            if let wakeStart = leavingBedAt ?? wakingAt {
                canvas.rest = rest.wakingMotion(at: max(0, now - wakeStart), breed: canvas.breed,
                                               reduced: reduced, bedRise: sharedPillow == nil ? 9 : 0)
            } else {
                canvas.rest = rest.motion(at: elapsed, breed: canvas.breed, reduced: reduced)
            }
            if house {
                if let leavingHouseAt {
                    canvas.house = .leaving(elapsed: now - leavingHouseAt)
                } else if !reduced && elapsed < DogHouse.entryDuration {
                    canvas.house = .entering(elapsed: elapsed, offset: houseEntry?.offset ?? 0)
                } else {
                    let atDoor = clickRect.contains(mouse)
                    if !reduced && atDoor && !mouseAtDoor && now >= nextPeekAt {
                        nextPeekAt = now + 12
                        if Double.random(in: 0...1) < 0.55 { peekingAt = now }
                    }
                    mouseAtDoor = atDoor
                    if let peekingAt, now - peekingAt >= DogHouse.peekDuration { self.peekingAt = nil }
                    canvas.house = .settled(elapsed: max(0, elapsed - DogHouse.entryDuration),
                                            peek: reduced ? nil : peekingAt.map { now - $0 })
                }
            }
        } else { canvas.rest = nil }
        canvas.phase = current == .sit || (reduced && (current == .stretch || current == .bow))
            ? 0.5 : min(1, max(0, (now - until + duration) / duration))
        let settleTime = startsSettled || reduced ? 0 : rest?.settleDuration ?? 0
        canvas.sleepElapsed = current == .sleep && !isLeavingBed
            ? max(0, now - until + duration - settleTime) : 0
        if now >= captionUntil { canvas.caption = "" }
        canvas.needsDisplay = true
    }
}

private final class ApproachingBedCanvas: NSView {
    override var isFlipped: Bool { true }
    var decoration = BedDecoration() {
        didSet { needsDisplay = true }
    }
    var breed = Breed.mixed
    var stage = 0

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        PuppyArt.drawBed(in: context, rect: bounds, decoration: decoration, breed: breed, stage: stage)
    }
}

@MainActor
final class Desktop {
    private enum Game {
        case fetchReady(landing: CGFloat)
        case fetch(FetchRound)
        case cursor(until: Double, spontaneous: Bool)
        case cursorAmbush(CursorAmbush.Round)
        case tug(TugRound)
        case boneReady
        case bone
        case walk(LeashWalk)
        case toy(ToyRound)
        case toyFollow(until: Double)
        case hiddenTreat(HiddenTreatTrail)
    }

    private enum BedtimeArrival { case walk, tuckedIn }

    private struct Refreshment {
        let contents: DishContents
        let direction: CGFloat
        var startedAt: Double?
    }

    private struct Courier {
        let id: String
        let dog: DogWindow
        let exit: CGFloat
        let wait: Double
        let onArrival: () -> Void
        var leavesAt: Double?
        var leaving = false
    }

    let home: DogWindow
    private var guest: DogWindow?
    private var courier: Courier?
    private var activeVisit: String?
    private var visitCompanion: (pet: Playmate, bond: Int)?
    private var visitFavorite: VisitActivity?
    private var scheduledRoutine: (activity: VisitActivity, at: Double)?
    private var departing = false
    private var timer: Timer?
    private var clockGeneration = 0
    private var slowClock = false
    private var screen: NSScreen?
    private var ledge: WindowLedge? { didSet { approachingLedge = nil } }
    private var approachingLedge: WindowLedge?
    private var ledgeCheck = 0.0
    private var homeFloor: CGFloat?
    private var pendingBedtime: BedtimeArrival?
    private var quietAfterPlay: Pet?
    private let ball = TennisBall()
    private let treatMarker = HiddenTreatMarker()
    private let rope = TugRope()
    private let toyWindow = ToyWindow()
    private var deskToy: DogToy? {
        didSet { if oldValue != deskToy { onDeskToy?(deskToy) } }
    }
    private var toyOfferStatus: ToyOfferStatus? {
        didSet { if oldValue != toyOfferStatus { onToyOfferStatus?(toyOfferStatus) } }
    }
    private var toyInterest: ToyInterest?
    private var toyThrow: (x: CGFloat, at: Double)?
    private var toyWiggle = ToyWiggle()
    private let dish = DiningBowl()
    private let walkScenery = WalkScenery()
    private var automaticWalk = false
    private var game: Game?
    private var refreshment: Refreshment?
    private var placement: PlayPlacement? {
        didSet { if oldValue != placement { onPlayPlacement?(placement) } }
    }
    private var pettingGesture = PettingGesture()
    private var offersBelly = false
    private var tosses: [VisitToss] = []
    private var visitSceneAfterLanding: VisitActivity?
    private var visitScene: VisitScene?
    private let visitBed = VisitBed()
    private var visitNap: VisitNap?
    private var usedVisitNudge = false
    private var visitFetch: VisitFetchRound?
    private var elapsed = ProcessInfo.processInfo.systemUptime
    private var nextWalk = 0.0
    private var pacing = ActivityPacing()
    private var mealPending = false
    private var lastRestState = (resting: false, waking: false)
    private var nextCursorChase = 0.0
    private var cursorAmbush = CursorAmbush()
    private var cursorGlanceEndsAt: Double?
    private var nextNap = 0.0
    private var nextHabit = 0.0
    private var nextBark = 0.0
    private var nextLonely = 0.0
    private var nextSurprise = 0.0
    private var nextMealReminder = 0.0
    private var playEffort = 0.0
    private lazy var barkSound: NSSound? = Bundle.main.url(forResource: "Woof", withExtension: "wav", subdirectory: "Sounds")
        .flatMap { NSSound(contentsOf: $0, byReference: true) }
    private var nextWater = 0.0
    private var nextOuting = 0.0
    private var outingEnds: Double?
    private(set) var isVisiting = false
    private var visitDeparture: CGFloat?
    private var pet = Pet()
    var onRestState: ((Bool, Bool) -> Void)?
    var isResting: Bool { home.isResting || visitNap != nil }
    var onHabit: ((Habit) -> Void)?
    var onOuting: ((String?) -> Void)?
    var onSoloPlay: ((SoloPlay?) -> Void)?
    var onPlayPlacement: ((PlayPlacement?) -> Void)?
    var onDeskToy: ((DogToy?) -> Void)?
    var onWalkEnding: (() -> Void)?
    var onRoutineActivity: ((VisitActivity, Bool) -> Void)?
    var onToyOfferStatus: ((ToyOfferStatus?) -> Void)?
    private var now: Double { ProcessInfo.processInfo.systemUptime }

    init(home: DogWindow? = nil) {
        self.home = home ?? DogWindow()
    }

    func update(with pet: Pet, moveToPerch: Bool = false, visiting: Bool = false) {
        let prior = self.pet
        let wasVisiting = isVisiting
        let desired = Self.findScreen(pet.display)
        let relocated = screen != desired || moveToPerch
        if pet.quiet && pet.showsBedtimePet && !relocated && !visiting && !wasVisiting && playNeedsLanding {
            quietAfterPlay = pet
            requestEndSoloPlay()
            return
        }
        quietAfterPlay = nil
        self.pet = pet
        isVisiting = visiting
        if pet.quiet || moveToPerch || pet.kind != prior.kind || pet.appearance != prior.appearance {
            mealPending = false
        }
        if !pet.quiet || !pet.showsBedtimePet { pendingBedtime = nil }
        let dogChanged = pet.appearance != prior.appearance || pet.stage != prior.stage
        if pet.quiet || dogChanged || pet.dogLook != prior.dogLook || pet.kind != prior.kind || moveToPerch {
            putToyAway()
        }
        if dogChanged {
            if case .walk = game { endSoloPlay() }
            if case .hiddenTreat = game { endSoloPlay() }
            stopVisitScene()
            clearDish()
        }
        if pet.quiet || pet.kind != prior.kind || moveToPerch {
            scheduledRoutine = nil
            stopVisitScene()
            clearVisitBall()
            endSoloPlay()
            clearDish()
        }
        home.canvas.coat = pet.coat
        home.canvas.breed = pet.appearance
        home.canvas.dogLook = pet.dogLook
        home.canvas.stage = pet.stage
        home.canvas.bedDecoration = pet.bedroom
        home.canvas.wardrobe = pet.wardrobe
        if relocated {
            putToyAway()
            endSoloPlay()
            clearDish()
            clearCourier()
            stopVisitScene()
            clearVisitBall()
            screen = desired
            ledge = nil
            homeFloor = nil
            if let desired {
                home.x = point(pet.perch, on: desired)
                home.act(.idle, for: 1, now: now)
                if let guest {
                    guest.x = clamp(home.x - 100, on: desired)
                    guest.target = nil
                }
            }
        }
        if visiting {
            if !wasVisiting { prepareVisitDeparture(animate: !relocated && !pet.quiet) }
            else if relocated || (pet.quiet && visitDeparture != nil) { finishVisitDeparture() }
            return
        }
        guard let screen else { return }
        if wasVisiting {
            visitDeparture = nil
            if !pet.quiet && !relocated {
                home.move(to: point(pet.perch, on: screen), speed: 270, then: .happy, seconds: 1.7)
            }
        }
        if !pet.exploresWindows { ledge = nil }
        let changedPet = pet.appearance != prior.appearance
        let changedBedStyle = pet.bedroom.style != prior.bedroom.style
        if changedPet && !pet.quiet && home.rest != nil { home.act(.idle, for: 1, now: now) }
        if pet.kind != prior.kind || pet.quiet { comeHome() }
        if prior.quiet != pet.quiet {
            timer?.invalidate()
            timer = nil
        }
        if pet.quiet {
            clearCourier()
            guest?.window.orderOut(nil)
            ball.clear()
            tosses.removeAll()
            if !pet.showsBedtimePet {
                home.window.orderOut(nil)
                home.hideApproachBed()
                home.act(.idle, for: 0, now: now)
                home.window.ignoresMouseEvents = true
                timer?.invalidate()
                timer = nil
                lastRestState = (false, false)
                onRestState?(false, false)
                return
            }
            ledge = nil
            if pet.kind == .cat || home.rest == nil || changedPet || changedBedStyle || pet.perch != prior.perch {
                if pendingBedtime == nil { home.act(.idle, for: 0, now: now) }
                pendingBedtime = relocated ? .tuckedIn : pendingBedtime ?? (prior.quiet ? .tuckedIn : .walk)
                home.say("", for: 0, now: now)
            } else if !prior.quiet {
                home.extendRest(to: 365 * 86_400)
                home.say("", for: 0, now: now)
            }
            home.window.orderFrontRegardless()
            step()
            let slow = pendingBedtime == nil && !home.settling(at: now)
            if timer == nil || slowClock != slow { startClock(slow: slow) }
        } else if timer == nil {
            if prior.quiet {
                if !home.leaveBed(at: now) { home.act(.idle, for: 1.2, now: now) }
                pacing.begin(.nap)
            } else { pacing.reset(at: now) }
            elapsed = now
            nextWalk = now + 5
            nextCursorChase = now + 30
            nextNap = now + 60
            nextHabit = now + Double.random(in: 40...70)
            nextBark = now + 90
            nextLonely = now + Double.random(in: 205...310)
            nextSurprise = now + Double.random(in: 170...300)
            nextWater = now + Double.random(in: 210...480)
            nextMealReminder = max(nextMealReminder, now + 75)
            nextOuting = now + 120
            step()
            home.window.orderFrontRegardless()
            guest?.window.orderFrontRegardless()
            startClock(slow: false)
        }
    }

    private func startClock(slow: Bool = false, framesPerSecond: Double = 30) {
        timer?.invalidate()
        slowClock = slow
        let interval = 1 / (slow ? 8 : framesPerSecond)
        clockGeneration &+= 1
        let generation = clockGeneration
        let clock = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.timer != nil, self.clockGeneration == generation else { return }
                self.step()
            }
        }
        RunLoop.main.add(clock, forMode: .common)
        timer = clock
    }

    @discardableResult
    func cue(_ trick: Trick, learned: Bool) -> Bool {
        guard let screen, !pet.quiet, !home.isResting, game == nil else { return false }
        if trick == .sit && (pet.kind != .dog || isVisiting || guest != nil || placement != nil) { return false }
        pacing.begin(.interaction)
        approachingLedge = nil
        stopVisitScene()
        clearVisitBall()
        endSoloPlay()
        clearDish()
        noticeAttention(at: now)
        nextWalk = now + 5
        nextHabit = max(nextHabit, now + 7)
        switch trick {
        case .sit:
            ledge = nil
            let offset = NSEvent.mouseLocation.x - home.x
            if abs(offset) >= 12 { home.canvas.facing = offset < 0 ? -1 : 1 }
            pettingGesture = PettingGesture()
            home.beginSit(at: now)
        case .come:
            ledge = nil
            let x = clamp(NSEvent.mouseLocation.x, on: screen)
            home.move(to: x, speed: learned ? 330 : 200, then: learned ? .play : .sniff, seconds: 1)
            home.say(learned ? "Here!" : "Coming…", for: 2, now: now)
        case .spin:
            home.act(learned ? .spin : .play, for: 1.15, now: now)
            home.say(learned ? "✦" : "Trying!", for: 1.25, now: now)
        case .tailChase:
            ledge = nil
            let seconds = startTailChase(at: now)
            nextSurprise = max(nextSurprise, now + 300)
            if !learned { home.say("Trying!", for: min(seconds, 1.25), now: now) }
        case .bow, .highFive, .rollOver:
            home.act(learned || trick != .rollOver ? trick.pose : .stretch, for: 1.35, now: now)
            home.say(learned ? trick.label : "Trying!", for: 1.6, now: now)
        }
        return true
    }

    func rewardSit() -> Bool {
        guard !isVisiting, guest == nil, game == nil, !pet.quiet, !home.isResting else { return false }
        return home.rewardSit(at: now)
    }

    func cancelSitWait() {
        home.cancelSitWait(at: now)
    }

    @discardableResult
    private func startTailChase(at time: Double) -> Double {
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let duration = reduced ? 1.25 : DogTailChase.duration(for: home.canvas.breed, stage: home.canvas.stage)
        home.act(reduced ? .curious : .tailChase, for: duration, now: time)
        nextWalk = max(nextWalk, time + duration + 2)
        return duration
    }

    func react(_ pose: Pose, _ words: String, seconds: Double = 1.7) {
        guard !pet.quiet, !home.isResting else { return }
        pacing.begin(.interaction)
        approachingLedge = nil
        stopVisitScene()
        clearVisitBall()
        endSoloPlay()
        clearDish()
        comeHome()
        home.act(pose == .play && pet.kind == .dog ? .excited : pose, for: seconds, now: now)
        noticeAttention(at: now)
        home.say(words, for: seconds, now: now)
        nextWalk = now + seconds + 3
        nextHabit = max(nextHabit, now + seconds + 6)
    }

    func wakeFromNap() {
        guard !pet.quiet, home.isResting, !home.isLeavingBed else { return }
        if var nap = visitNap, let guest {
            home.beginWaking(at: now)
            guest.beginWaking(at: now)
            nap.phase = .waking(until: now + max(nap.homeRest.wakeDuration, nap.guestRest.wakeDuration))
            visitNap = nap
            return
        }
        pacing.begin(.nap)
        if !home.leaveBed(at: now) { home.act(.idle, for: 1.2, now: now) }
        nextHabit = max(nextHabit, now + 45)
    }

    func serveMeal() {
        guard let screen, !pet.quiet else { return }
        if playNeedsLanding {
            mealPending = true
            requestEndSoloPlay()
            return
        }
        if isResting {
            mealPending = true
            wakeFromNap()
            return
        }
        if !homeHasLanded(on: screen.visibleFrame.minY + 3) {
            mealPending = true
            endSoloPlay()
            ledge = nil
            home.act(.idle, for: 0, now: now)
            return
        }
        mealPending = false
        serve(.kibble, on: screen, at: now)
    }

    private func serve(_ contents: DishContents, on screen: NSScreen, at time: Double) {
        guard !isResting else { return }
        pacing.begin(contents == .water ? .water : .interaction)
        stopVisitScene()
        clearVisitBall()
        endSoloPlay()
        clearDish()
        ledge = nil
        approachingLedge = nil
        let direction: CGFloat = home.x < screen.visibleFrame.midX ? 1 : -1
        let bowlX = clamp(home.x + direction * (contents == .kibble ? 150 : 122), on: screen)
        let layout = PuppyArt.diningBowlLayout(contents, breed: home.canvas.breed,
                                              stage: home.canvas.stage, in: home.canvas.artBounds)
        let bowlOffset = layout?.forward
            ?? (PuppyArt.diningMuzzle(breed: home.canvas.breed, stage: home.canvas.stage, in: home.canvas.artBounds) + 3)
        let stop = clamp(bowlX - direction * bowlOffset, on: screen)
        refreshment = Refreshment(contents: contents, direction: direction)
        home.canvas.showsBowl = false
        dish.show(contents, at: stop + direction * bowlOffset, floor: screen.visibleFrame.minY + 3,
                  scale: layout?.scale ?? 1)
        let pace: CGFloat = pet.kind == .dog ? (contents == .kibble ? 112 : 98) : 220
        home.move(to: stop, speed: pace, then: .idle, traveling: pet.kind == .dog ? .walk : .run, facing: direction)
        if contents == .kibble { noticeAttention(at: time) }
        nextWalk = time + 8
        nextWater = max(nextWater, time + 180)
    }

    private func stepDish(at time: Double, floor: CGFloat) {
        guard var refreshment, home.target == nil else { return }
        guard homeHasLanded(on: floor) else { return }
        let startedAt = refreshment.startedAt ?? time
        refreshment.startedAt = startedAt
        self.refreshment = refreshment
        let elapsed = time - startedAt
        let breed = home.canvas.breed
        let duration = refreshment.contents == .water ? DrinkingMotion.duration(for: breed) : MealMotion.duration
        if elapsed >= duration {
            clearDish()
            if refreshment.contents == .kibble {
                if pet.kind == .dog { home.act(.happy, for: 1.2, now: time) }
                home.say("Yum!", for: 1.1, now: time)
            }
            return
        }
        home.canvas.facing = refreshment.direction
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if refreshment.contents == .water {
            let motion = DrinkingMotion(elapsed: elapsed, breed: breed, reduced: reduced)
            home.canvas.drinking = motion
            if home.pose != .drink { home.act(.drink, for: duration - elapsed, now: time) }
            dish.update(contactAge: motion.contactAge)
            return
        }
        let motion = MealMotion(elapsed: elapsed, reduced: reduced)
        if pet.kind == .dog {
            home.canvas.meal = motion
            if home.pose != .eat { home.act(.eat, for: duration - elapsed, now: time) }
        } else {
            let pose: Pose = motion.lowering > 0.5 ? .eat : .idle
            if home.pose != pose || home.until <= time { home.act(pose, for: 0.6, now: time) }
        }
        dish.update(remaining: motion.remaining)
    }

    private func clearDish() {
        guard refreshment != nil else { return }
        refreshment = nil
        home.canvas.showsBowl = true
        home.canvas.bite = 0
        home.canvas.diningDip = 0
        home.canvas.drinking = nil
        home.canvas.meal = nil
        home.act(.idle, for: 0.6, now: now)
        dish.clear()
    }

    var canShowDelivery: Bool {
        screen != nil && !pet.quiet && !isVisiting && guest == nil && courier == nil && game == nil
            && refreshment == nil && placement == nil && !home.isResting && home.pose != .sit
    }

    func deliver(_ delivery: DogDelivery, onArrival: @escaping () -> Void, open: @escaping () -> Void) {
        guard canShowDelivery, let screen else { return }
        let dog = DogWindow(visitor: true)
        let frame = screen.visibleFrame
        let fromLeft = home.x > frame.midX
        let exit = fromLeft ? frame.minX - 75 : frame.maxX + 75
        let approach = clamp(home.x + (fromLeft ? -84 : 84), on: screen)
        let hasNote = delivery.note != nil
        let profile = delivery.dog
        dog.x = exit
        dog.canvas.breed = profile.breed.flatMap(Breed.init(rawValue:)) ?? .mixed
        dog.canvas.coat = profile.coat
        dog.canvas.stage = profile.stage
        dog.canvas.facing = fromLeft ? 1 : -1
        dog.canvas.dogLook = profile.dogLook ?? .classic
        dog.canvas.holdsLetter = hasNote
        dog.canvas.click = hasNote ? open : nil
        let wait = hasNote ? 17.0 : 2.6
        let distance = abs(approach - exit)
        dog.move(to: approach, speed: max(210, distance / 4.2), then: hasNote ? .idle : .bark, seconds: 0.9)
        courier = Courier(id: delivery.id, dog: dog, exit: exit, wait: wait, onArrival: onArrival)
        dog.say(hasNote ? "\(profile.name) · ✉" : "\(profile.name) says hi!", for: 4.5 + wait, now: now)
        stepCourier(at: now, delta: 0, floor: frame.minY + 3)
        dog.window.orderFrontRegardless()
    }

    func sendCourierHome(_ id: String? = nil) {
        guard var delivery = courier, !delivery.leaving, id == nil || delivery.id == id else { return }
        delivery.leaving = true
        courier = delivery
        delivery.dog.canvas.click = nil
        delivery.dog.canvas.holdsLetter = false
        delivery.dog.say("", for: 0, now: now)
        delivery.dog.move(to: delivery.exit, speed: 270)
    }

    func clearCourier() {
        courier?.dog.window.orderOut(nil)
        courier = nil
    }

    private func stepCourier(at time: Double, delta: Double, floor: CGFloat) {
        guard var delivery = courier else { return }
        delivery.dog.draw(floor: floor, now: time, delta: delta)
        guard delivery.dog.target == nil else { return }
        if delivery.leaving {
            clearCourier()
        } else if let leave = delivery.leavesAt {
            if time >= leave { sendCourierHome(delivery.id) }
        } else {
            delivery.leavesAt = time + delivery.wait
            courier = delivery
            delivery.onArrival()
        }
    }

    private var visitTemperament: VisitTemperament? {
        guard let visitCompanion else { return nil }
        return VisitTemperament(home: pet.temperament, guest: visitCompanion.pet,
                                homeBreed: pet.appearance, bond: visitCompanion.bond)
    }

    @discardableResult
    func greet(_ visitor: Playmate, id: String, bond: Int, favorite: Activity? = nil, routine: VisitActivity? = nil,
               wardrobe: DogWardrobe = DogWardrobe()) -> Bool {
        guard let screen, activeVisit != id, visitor.breed != Breed.cat.rawValue,
              !pet.quiet, !isResting else { return false }
        pacing.begin(.interaction)
        sendCourierHome()
        stopVisitScene()
        clearVisitBall()
        endSoloPlay()
        clearDish()
        comeHome()
        ledge = nil
        guest?.window.orderOut(nil)
        let guest = DogWindow(visitor: true)
        self.guest = guest
        activeVisit = id
        visitCompanion = (visitor, bond)
        visitFavorite = routine
        let shy = visitTemperament?.hangsBack == true
        let canStartRoutine = routine.map { !shy || $0 == .sniff || $0 == .space } ?? false
        scheduledRoutine = canStartRoutine && pet.kind == .dog && Double.random(in: 0..<1) < 0.65
            ? routine.map { ($0, now + 10) } : nil
        usedVisitNudge = false
        departing = false
        let frame = screen.visibleFrame
        let fromLeft = home.x > frame.midX
        guest.x = fromLeft ? frame.minX - 4 : frame.maxX + 4
        let guestIsShy = shy && visitor.social <= pet.temperament.social
        let gap: CGFloat = shy ? 122 : 86
        let end = clamp(home.x + (fromLeft ? -gap : gap), on: screen)
        guest.canvas.coat = visitor.coat
        guest.canvas.breed = visitor.breed.flatMap(Breed.init(rawValue:)) ?? .mixed
        guest.canvas.dogLook = visitor.dogLook ?? .classic
        guest.canvas.stage = visitor.stage
        guest.canvas.wardrobe = wardrobe
        guest.canvas.bedDecoration = BedDecoration(color: pet.bedroom.color == .lilac ? .sage : .lilac)
        guest.say(visitor.name, for: 6, now: now)
        let familiar: Pose
        switch bond >= 4 ? favorite : nil {
        case .space: familiar = .stretch
        case .sniff: familiar = .sniff
        case .fetch: familiar = .carry
        case .play: familiar = .play
        case nil: familiar = visitor.playful > 0.60 ? .excited : .happy
        }
        guest.move(to: end, speed: guestIsShy ? 125 : 190, then: guestIsShy ? .shy : familiar,
                   seconds: guestIsShy ? 5 : 2.5)
        let curiousGreeting: Pose = pet.kind == .dog ? .curious : .sniff
        let pleased: Pose = pet.kind == .dog && pet.temperament.playful > 0.64 ? .excited : .happy
        let homeGreeting: Pose = shy && !guestIsShy ? .shy : pet.temperament.curious > 0.56 ? curiousGreeting : pleased
        home.act(homeGreeting, for: 3, now: now)
        noticeAttention(at: now)
        nextWalk = now + 9
        if !pet.quiet {
            step()
            guest.window.orderFrontRegardless()
        }
        return true
    }

    func cancelVisitRoutine() {
        scheduledRoutine = nil
        stopVisitScene()
        clearVisitBall()
    }

    func showTrick(_ trick: Trick) {
        guard trick != .sit, let guest, !departing, !home.isResting, !guest.isResting, let screen else { return }
        cancelVisitRoutine()
        if trick == .come {
            let side: CGFloat = guest.x <= home.x ? -1 : 1
            guest.move(to: clamp(home.x + side * 70, on: screen), speed: 240, then: .play, seconds: 1.3)
        } else {
            let seconds = trick == .tailChase
                ? DogTailChase.duration(for: guest.canvas.breed, stage: guest.canvas.stage) : 1.2
            guest.act(trick.pose, for: seconds, now: now)
        }
        guest.say(trick.label, for: 2, now: now)
    }

    @discardableResult
    func activity(_ activity: VisitActivity, receptive: Bool) -> VisitActivity {
        guard let guest, !departing, let screen else { return activity }
        if visitNap != nil || home.isResting || guest.isResting { return .nap }
        cancelVisitRoutine()
        let bothDogs = home.canvas.breed != .cat && guest.canvas.breed != .cat
        let scene = activity == .play && bothDogs && receptive
            ? visitTemperament?.playScene(favorite: visitFavorite) ?? .play : activity
        let side: CGFloat = guest.x <= home.x ? -1 : 1
        switch scene {
        case .space:
            guest.move(to: clamp(home.x + side * 118, on: screen), speed: 100, then: .idle)
            home.act(.idle, for: 1.2, now: now)
        case .sniff:
            guest.move(to: clamp(home.x + side * 67, on: screen), speed: 115, then: .sniff, seconds: 1.4)
            home.act(.sniff, for: 1.5, now: now)
        case .fetch:
            if bothDogs {
                toss(fromHome: true, sequence: Int.random(in: 1...Int.max))
            }
        case .play, .tug, .nap:
            if bothDogs && (scene.needsTwoDogs || receptive) {
                startVisitScene(scene, guest: guest, on: screen)
            } else if !scene.needsTwoDogs {
                guest.act(receptive ? .play : .shy, for: 1.7, now: now)
                home.act(receptive ? .play : .idle, for: 1.7, now: now)
                guest.say(receptive ? "✦" : "…", for: 1.7, now: now)
            }
        }
        return scene
    }

    private func startVisitScene(_ activity: VisitActivity, guest: DogWindow, on screen: NSScreen) {
        clearDish()
        ledge = nil
        let frame = screen.visibleFrame
        guard homeHasLanded(on: frame.minY + 3) else {
            home.act(.idle, for: 0, now: now)
            visitSceneAfterLanding = activity
            return
        }
        if activity == .nap {
            let pair = visitTemperament
            let nap = VisitNap(home: (home.canvas.breed, home.canvas.stage, home.x),
                               guest: (guest.canvas.breed, guest.canvas.stage, guest.x), visible: frame,
                               playfulWake: !usedVisitNudge && Double.random(in: 0..<1) < (pair?.napNudgeChance ?? 0.15),
                               homeWakesFirst: Double.random(in: 0..<1) < (pair?.homeNudgesFirstChance ?? 0.5))
            visitNap = nap
            for (dog, x, rise, rest, facing) in [(home, nap.homeX, nap.homeRise, nap.homeRest, nap.facing),
                                                 (guest, nap.guestX, nap.guestRise, nap.guestRest, -nap.facing)] {
                dog.sharedPillow = (x, rise)
                dog.say("", for: 0, now: now)
                dog.goToBed(at: x, for: 120, now: now, sharedRest: rest, facing: facing)
            }
            return
        }
        let scene = VisitScene(activity: activity, homeX: home.x, guestX: guest.x,
                               bounds: point(0, on: screen)...point(1, on: screen))
        visitScene = scene
        home.move(to: scene.homeSpot, speed: 135, traveling: .walk)
        guest.move(to: scene.guestSpot, speed: 135, traveling: .walk)
    }

    private func stepVisitScene(on screen: NSScreen, floor: CGFloat, at time: Double) {
        guard var scene = visitScene, let guest, !departing else { return }
        guard home.target == nil, guest.target == nil, homeHasLanded(on: floor) else { return }
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if scene.startedAt == nil {
            scene.startedAt = time
            visitScene = scene
            let pose: Pose = scene.activity == .tug ? .tug : reduced ? .happy : .play
            home.act(pose, for: scene.duration, now: time)
            guest.act(pose, for: scene.duration, now: time)
        }
        let age = time - (scene.startedAt ?? time)
        guard age < scene.duration else { stopVisitScene(); return }
        let motion = scene.motion(at: age, reduced: reduced)
        home.canvas.facing = motion.homeFacing
        guest.canvas.facing = motion.guestFacing
        let tugging = scene.activity == .tug && !reduced
        home.tugStep(to: motion.homeX, moving: tugging)
        guest.tugStep(to: motion.guestX, moving: tugging)
        if scene.activity == .tug {
            home.canvas.tugShift = motion.homeBrace
            guest.canvas.tugShift = motion.guestBrace
            func mouth(_ dog: DogWindow) -> CGPoint {
                let canvas = dog.canvas
                let offset = PuppyArt.tugMuzzle(breed: canvas.breed, stage: canvas.stage, in: canvas.artBounds)
                return CGPoint(x: dog.x + canvas.facing * (offset.x - canvas.tugShift), y: floor + offset.y)
            }
            let points = VisitScene.rope(from: mouth(home), to: mouth(guest), sag: motion.ropeSag, floor: floor)
            let visible = screen.visibleFrame
            let frame = CGRect(x: visible.minX, y: floor, width: visible.width, height: 76).integral
            rope.draw(points, in: frame, heldByDogs: true)
        }
    }

    private func stepVisitNap(on screen: NSScreen, floor: CGFloat, at time: Double) {
        guard var nap = visitNap, let guest else { return }
        visitBed.show(nap, floor: floor, color: pet.bedroom.color, behind: home.window, and: guest.window)
        let first = nap.homeWakesFirst ? home : guest
        let second = nap.homeWakesFirst ? guest : home
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        switch nap.phase {
        case .settling:
            guard !home.settling(at: time), !guest.settling(at: time) else { return }
            nap.phase = .asleep(until: time + (nap.earlyWakeAt ?? 22))
        case .asleep(let until):
            guard time >= until else { return }
            first.beginWaking(at: time)
            if nap.earlyWakeAt != nil && !reduced {
                usedVisitNudge = true
                nap.phase = .nudge(until: time + (first.rest?.wakeDuration ?? 2.6) + 0.84)
            } else {
                second.beginWaking(at: time + 0.18)
                nap.phase = .waking(until: time + max(nap.homeRest.wakeDuration, nap.guestRest.wakeDuration) + 0.18)
            }
        case .nudge(let until):
            let duration = (nap.homeWakesFirst ? nap.homeRest : nap.guestRest).wakeDuration
            let age = time - (until - duration - 0.84)
            if age >= duration, first.pose != .sniff { first.act(.sniff, for: 1.8, now: time) }
            first.canvas.bedNudge = 5 * sin(.pi * min(1, max(0, (age - duration) / 0.84)))
            guard time >= until else { return }
            first.canvas.bedNudge = 0
            second.beginWaking(at: time)
            nap.phase = .waking(until: time + (second.rest?.wakeDuration ?? 2.6))
        case .waking(let until):
            guard time >= until else { return }
            home.move(to: clamp(nap.homeX - nap.facing * 49, on: screen), speed: 78, traveling: .walk)
            guest.move(to: clamp(nap.guestX + nap.facing * 49, on: screen), speed: 78, traveling: .walk)
            nap.phase = .leaving
        case .leaving:
            if home.target == nil && guest.target == nil { stopVisitScene() }
            return
        }
        visitNap = nap
    }

    private func stopVisitScene() {
        visitSceneAfterLanding = nil
        guard visitScene != nil || visitNap != nil else { return }
        visitScene = nil
        visitNap = nil
        visitBed.clear()
        rope.clear()
        for dog in [home, guest].compactMap({ $0 }) {
            dog.sharedPillow = nil
            dog.canvas.bedNudge = 0
            dog.canvas.tugShift = 0
            dog.canvas.tugStep = nil
            dog.hideApproachBed()
            dog.act(.idle, for: 0, now: now)
        }
    }

    private func clearVisitBall() {
        tosses.removeAll()
        guard visitFetch != nil else { return }
        visitFetch = nil
        ball.clear()
        home.fetchLaneHeight = 0
        guest?.fetchLaneHeight = 0
        home.act(.idle, for: 0, now: now)
        guest?.act(.idle, for: 0, now: now)
    }

    func sendHome(_ sticker: Sticker? = nil) {
        cancelVisitRoutine()
        ball.clear()
        tosses.removeAll()
        guard let screen, let guest else { return }
        if pet.quiet {
            guest.window.orderOut(nil)
            self.guest = nil
            activeVisit = nil
            visitCompanion = nil
            visitFavorite = nil
            return
        }
        let frame = screen.visibleFrame
        if let sticker { guest.say(sticker.icon, for: 2.4, now: now) }
        guest.move(to: guest.x <= frame.midX ? frame.minX - 75 : frame.maxX + 75, speed: 230)
        departing = true
    }

    func clearVisit() {
        cancelVisitRoutine()
        if guest != nil { ball.clear() }
        tosses.removeAll()
        guest?.window.orderOut(nil)
        guest = nil
        activeVisit = nil
        visitCompanion = nil
        visitFavorite = nil
        departing = false
    }

    func currentPerch() -> (Double, UInt32?)? {
        guard let screen else { return nil }
        let frame = screen.visibleFrame
        let value = (home.x - frame.minX - 60) / max(1, frame.width - 120)
        return (min(1, max(0, value)), Self.displayID(screen))
    }

    func toss(fromHome: Bool, sequence: Int) {
        guard guest != nil, !pet.quiet, !departing else { return }
        tosses.append(VisitToss(fromHome: fromHome, sequence: sequence))
    }

    func aimPlay(_ item: PlayPlacement, at landing: Double) {
        guard canStartSoloPlay, let screen else { return }
        if placement != item { clearPlayPlacement() }
        placement = item
        let x = point(landing, on: screen)
        let floor = screen.visibleFrame.minY + 3
        switch item {
        case .ball: ball.mark(at: x, floor: floor)
        case .treat: treatMarker.show(at: x, floor: floor, preview: true)
        }
    }

    func clearPlayPlacement() {
        switch placement {
        case .ball: ball.clear()
        case .treat: treatMarker.clear()
        case nil: return
        }
        placement = nil
    }

    func throwBall(at landing: Double) {
        guard canStartSoloPlay, let screen else { return }
        start(.fetchReady(landing: point(landing, on: screen)), kind: .fetch)
        home.act(.idle, for: 0, now: now)
    }

    func hideTreat(at landing: Double) {
        guard canStartSoloPlay, placement == .treat, let screen else { return }
        let trail = HiddenTreatTrail(spot: point(landing, on: screen), from: home.x,
                                     within: point(0, on: screen)...point(1, on: screen))
        start(.hiddenTreat(trail), kind: .hiddenTreat)
        home.act(.idle, for: 0, now: now)
    }

    func chaseCursor() {
        guard canStartSoloPlay else { return }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            home.canvas.facing = NSEvent.mouseLocation.x < home.x ? -1 : 1
            react(.curious, "", seconds: 0.7)
            return
        }
        start(.cursor(until: now + 7, spontaneous: false), kind: .cursor)
        home.act(.idle, for: 0, now: now)
    }

    func playTug() {
        guard canStartSoloPlay else { return }
        approachingLedge = nil
        start(.tug(TugRound(startX: home.x, startsAt: now, playfulness: pet.temperament.playful)), kind: .tug)
        home.act(.idle, for: 0.3, now: now)
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { startClock(framesPerSecond: 60) }
    }

    func walkDog(automatic: Bool = false) {
        guard canStartSoloPlay, let screen else { return }
        approachingLedge = nil
        let frame = screen.visibleFrame
        let direction: CGFloat = home.x < frame.midX ? 1 : -1
        let grassX = min(frame.maxX - 120, max(frame.minX + 120, home.x + direction * min(230, frame.width * 0.28)))
        let pointer = automatic ? CGPoint(x: grassX, y: frame.minY + 100)
            : frame.contains(NSEvent.mouseLocation) ? NSEvent.mouseLocation
            : CGPoint(x: home.x + direction * 80, y: frame.minY + 100)
        let walk = LeashWalk(x: home.x, facing: home.canvas.facing, grassX: grassX, pointer: pointer,
                             at: now, breed: pet.appearance, stage: pet.stage, temperament: pet.temperament,
                             waitingForGround: !homeHasLanded(on: frame.minY + 3))
        start(.walk(walk), kind: .walk)
        automaticWalk = automatic
        home.act(.idle, for: 1, now: now)
        home.say(automatic ? "Time for a stroll" : "Lead me to the grass", for: 3.5, now: now)
        walkScenery.end = { [weak self] in self?.requestEndSoloPlay() }
        walkScenery.clean = { [weak self] in
            guard let self, case .walk(var walk) = self.game else { return }
            walk.cleanUp()
            self.game = .walk(walk)
            self.home.say("All clean!", for: 1.4, now: self.now)
        }
    }

    func giveBone() {
        guard canStartSoloPlay else { return }
        start(.boneReady, kind: .bone)
        home.act(.idle, for: 0, now: now)
    }

    func offerToy(_ toy: DogToy) {
        guard canStartSoloPlay, placement == nil, let screen,
              let mouth = PuppyArt.toyMouthLayout(for: home.canvas) else { return }
        let side: CGFloat = home.x <= screen.visibleFrame.midX ? 1 : -1
        let distance: CGFloat = toy == .tennisBall ? 165 : 130
        let spot = clamp(home.x + side * distance, on: screen)
        toyWindow.offer(toy, at: spot, floor: screen.visibleFrame.minY + 3, scale: mouth.scale,
                        playground: screen.visibleFrame, onGrab: { [weak self] in
            guard let self else { return }
            self.toyWiggle = ToyWiggle()
            if case .toy = self.game { self.endSoloPlay() }
        }, onRelease: { [weak self] in self?.releaseToy($0) })
        deskToy = toy
        toyThrow = nil
        toyInterest = ToyInterest(offeredAt: now)
        toyOfferStatus = .offered
        home.say("A toy!", for: 1.4, now: now)
        noticeAttention(at: now)
    }

    func putToyAway() {
        guard deskToy != nil else { return }
        deskToy = nil
        toyInterest = nil
        toyThrow = nil
        toyOfferStatus = nil
        toyWindow.clear()
        switch game {
        case .toy, .toyFollow: endSoloPlay()
        default: break
        }
    }

    private func canReactToToy(floor: CGFloat, at time: Double, duringPerk: Bool = false) -> Bool {
        canStartSoloPlay && placement == nil && refreshment == nil && courier == nil && !mealPending
            && home.target == nil && approachingLedge == nil && homeHasLanded(on: floor)
            && (time >= home.until || home.pose == .idle || (duringPerk && toyWiggle.perked && home.pose == .curious))
    }

    private func stepHeldToy(floor: CGFloat, at time: Double) {
        guard let point = toyWindow.heldPosition else { return }
        let dog = CGPoint(x: home.x, y: floor)
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        switch toyWiggle.update(to: point, near: dog, at: time,
                                ready: canReactToToy(floor: floor, at: time), reduced: reduced) {
        case .perk:
            home.canvas.facing = point.x < home.x ? -1 : 1
            home.act(.curious, for: 0.45, now: time)
            pacing.begin(.interaction)
            noticeAttention(at: time)
        case .follow:
            toyOfferStatus = .playing
            start(.toyFollow(until: time + 2.5), kind: .toy)
        case nil: break
        }
    }

    private func stopFollowingToy(at time: Double) {
        finishSoloPlay()
        home.act(.idle, for: 0.15, now: time)
    }

    private func releaseToy(_ release: ToyRelease) {
        let time = now
        if case .toyFollow = game { stopFollowingToy(at: time) }
        noticeAttention(at: time)
        guard release.isFlick else { return }
        toyThrow = (release.point.x, time)
        toyInterest = ToyInterest(offeredAt: time)
        toyOfferStatus = .offered
        guard deskToy == .tennisBall, let screen,
              canReactToToy(floor: screen.visibleFrame.minY + 3, at: time, duringPerk: true),
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              let mouth = PuppyArt.toyMouthLayout(for: home.canvas) else { return }
        let affinity = DogToy.tennisBall.affinity(for: pet)
        toyInterest = ToyInterest(offeredAt: time, delay: 0)
        _ = toyInterest?.investigate(at: time, affinity: affinity, roll: 0)
        startToyRound(.tennisBall, affinity: affinity, at: release.landingX, mouth: mouth,
                      on: screen, time: time, chasingToss: true)
    }

    private func considerToy(on screen: NSScreen, floor: CGFloat, at time: Double) {
        guard let toy = deskToy, toyWindow.isParked, let interest = toyInterest, time >= interest.nextCheck,
              game == nil, placement == nil, refreshment == nil, guest == nil, courier == nil,
              home.target == nil, !isResting, time >= home.until,
              approachingLedge == nil, interest.isNewOffer || time < nextWater,
              let mouth = PuppyArt.toyMouthLayout(for: home.canvas) else { return }
        let toyX = toyWindow.x
        if ledge != nil {
            guard interest.isNewOffer else { return }
            ledge = nil
            pacing.begin(.interaction)
            home.canvas.facing = home.x < toyX ? 1 : -1
            home.act(.curious, for: 0.7, now: time)
            return
        }
        guard homeHasLanded(on: floor) else { return }
        let affinity = toy.affinity(for: pet)
        guard toyInterest?.investigate(at: time, affinity: affinity) == true else {
            if interest.isNewOffer {
                toyOfferStatus = .leftForLater
                pacing.begin(.interaction)
                home.canvas.facing = home.x < toyX ? 1 : -1
                home.act(.curious, for: 1.2, now: time)
                home.say("Maybe later", for: 1.5, now: time)
            }
            return
        }
        startToyRound(toy, affinity: affinity, at: toyX, mouth: mouth, on: screen, time: time)
    }

    private func startToyRound(_ toy: DogToy, affinity: Double, at toyX: CGFloat, mouth: ToyMouthLayout,
                               on screen: NSScreen, time: Double, chasingToss: Bool = false) {
        let forward = mouth.desktopGrip(for: toy, gesture: ToyGesture(dip: 1)).x
        var facing: CGFloat = home.x < toyX ? 1 : -1
        if clamp(toyX - facing * forward, on: screen) != toyX - facing * forward { facing *= -1 }
        let stop = clamp(toyX - facing * forward, on: screen)
        let breed = pet.breed.temperament
        let distance = abs(stop - home.x)
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let stalking = toy == .plush && distance > 60 && !reduced
            && Double.random(in: 0..<1) < min(0.78, 0.15 + 0.42 * pet.temperament.curious * breed.chasing)
        let paradeSide: CGFloat = stop < screen.visibleFrame.midX ? 1 : -1
        let paradeLength: CGFloat = 58 + 103 * affinity
        let pointer = NSEvent.mouseLocation
        let throwOrigin = toyThrow.flatMap { time - $0.at < 35 ? $0.x : nil }
        let ownerX = throwOrigin ?? (screen.visibleFrame.contains(pointer) ? pointer.x : home.x)
        let invitesPlay = toy == pet.favoriteToy && abs(ownerX - stop) < 390
            && Double.random(in: 0..<1) < (throwOrigin == nil ? 0.16 + 0.33 * affinity : 0.62 + 0.33 * affinity)
        let returnSide: CGFloat = ownerX > stop ? 1 : -1
        let dropAt = invitesPlay ? ownerX - returnSide * 58 : stop + paradeSide * paradeLength
        toyThrow = nil
        let round = ToyRound(began: time, affinity: affinity, stalking: stalking,
                             dropAt: clamp(dropAt, on: screen),
                             approachTo: stop, facing: facing,
                             shouldShake: toy != .tennisBall && !reduced
                                && Double.random(in: 0..<1) < 0.32 + 0.65 * affinity,
                             invitingPlay: invitesPlay, chasingToss: chasingToss)
        toyOfferStatus = .playing
        start(.toy(round), kind: .toy, countsAsAttention: false)
        let approach = stalking ? clamp(stop - facing * 34, on: screen) : stop
        let runs = chasingToss ? distance > 28 : !stalking && distance > 58 && (toy == .tennisBall || affinity > 0.53)
        let pace = runs ? min(260, max(145, distance / 2.5)) * CGFloat(breed.activity)
            : (stalking ? 43 : 89) * CGFloat(breed.activity)
        home.move(to: approach, speed: pace, then: .idle, seconds: 0.1,
                  traveling: runs ? .run : .walk, facing: facing)
    }

    private func stepToy(_ round: ToyRound, on screen: NSScreen, floor: CGFloat, at time: Double) {
        guard let toy = deskToy, let mouth = PuppyArt.toyMouthLayout(for: home.canvas) else {
            endSoloPlay()
            return
        }
        var round = round
        let age = time - round.began
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let heavy = home.canvas.breed.largeDogGait != nil
        let reach = heavy ? 0.65 : 0.46
        let lift = heavy ? 0.53 : 0.40
        switch round.phase {
        case .approach:
            if round.chasingToss && !toyWindow.stepDrop(at: time, floor: floor, reduced: reduced) { return }
            guard home.target == nil else { return }
            if round.stalking && !reduced {
                home.act(.bow, for: 0.47, now: time)
                round.begin(.crouch, at: time)
            } else {
                home.act(.idle, for: 1.5, now: time)
                round.begin(.reach, at: time)
            }
        case .crouch:
            guard time >= home.until else { return }
            home.move(to: round.approachTo, speed: 175, then: .pounce, seconds: 0.34, facing: round.facing)
            round.begin(.pounce, at: time)
        case .pounce:
            guard home.target == nil, time >= home.until else { return }
            home.act(.idle, for: 1.5, now: time)
            round.begin(.reach, at: time)
        case .reach:
            let dip = reduced ? 1 : ToyGesture.ease(age / reach)
            home.canvas.playToy = toy
            home.canvas.toyGesture = ToyGesture(dip: dip, opensMouth: !reduced && age >= reach)
            if age >= reach + 0.18 {
                toyWindow.hold()
                home.canvas.toyGesture = ToyGesture(dip: 1, held: true)
                round.begin(.lift, at: time)
            }
        case .lift:
            let dip = reduced ? 0 : 1 - ToyGesture.ease(age / lift)
            home.canvas.toyGesture = ToyGesture(dip: dip, held: true)
            if age >= lift {
                home.act(.idle, for: 1.2, now: time)
                round.begin(.shake, at: time)
            }
        case .shake:
            let duration = heavy ? 0.69 : 0.57
            if round.shouldShake && !reduced && age < duration {
                let phase = min(1, age / duration)
                let shake = sin(phase * 4 * .pi) * sin(phase * .pi) * (heavy ? 8.0 : 10.0)
                home.canvas.toyGesture = ToyGesture(shake: CGFloat(shake), held: true)
            } else {
                home.canvas.toyGesture = ToyGesture(held: true)
                let breed = home.canvas.breed
                let pace: CGFloat
                switch breed {
                case .boxer: pace = 51
                case .dachshund: pace = 48 * PuppyArt.spriteGrowth(for: breed, stage: home.canvas.stage)
                default: pace = breed.largeDogGait?.walkPace ?? 77
                }
                home.move(to: round.dropAt, speed: pace * CGFloat(0.88 + 0.3 * round.affinity), then: .idle,
                          seconds: 0.5, traveling: .walk)
                round.begin(.parade, at: time)
            }
        case .parade:
            guard home.target == nil else { return }
            home.act(.excited, for: 0.8 + 2.5 * round.affinity, now: time)
            round.begin(.show, at: time)
        case .show:
            guard time >= home.until else { return }
            let grip = mouth.desktopGrip(for: toy, gesture: ToyGesture())
            let x = home.x + home.canvas.facing * grip.x
            let start = CGPoint(x: x, y: floor + grip.y)
            let travel: CGFloat = toy == .tennisBall ? 33 : 5
            let edges = (screen.visibleFrame.minX + 20)...(screen.visibleFrame.maxX - 20)
            let end = min(edges.upperBound, max(edges.lowerBound, x + home.canvas.facing * travel))
            home.canvas.toyGesture = nil
            home.act(.idle, for: 0.9, now: time)
            toyWindow.drop(from: start, to: end, at: time)
            _ = toyWindow.stepDrop(at: time, floor: floor, reduced: reduced)
            round.begin(.drop, at: time)
        case .drop:
            if toyWindow.stepDrop(at: time, floor: floor, reduced: reduced) {
                finishSoloPlay()
                if round.invitingPlay {
                    home.act(reduced ? .happy : .bow, for: 1.2, now: time)
                    home.say("Play?", for: 1.6, now: time)
                }
                nextWalk = time + Double.random(in: 5...10)
                return
            }
        }
        game = .toy(round)
    }

    func endSoloPlay() {
        clearPlayPlacement()
        guard game != nil else { return }
        finishSoloPlay()
        home.act(.idle, for: 1, now: now)
    }

    private var playNeedsLanding: Bool {
        switch game {
        case .tug: return true
        case .cursor, .cursorAmbush: return home.pose == .pounce && (now < home.until || home.target != nil)
        default: return false
        }
    }

    func requestEndSoloPlay() {
        if case .walk(var walk) = game {
            if !walk.wantsToFinish { onWalkEnding?() }
            walk.end()
            game = .walk(walk)
        } else if case .tug(var round) = game {
            round.end()
            game = .tug(round)
        } else if case .cursor(_, let spontaneous) = game, playNeedsLanding {
            game = .cursor(until: now, spontaneous: spontaneous)
        } else if case .cursorAmbush(var round) = game, playNeedsLanding {
            round.end(at: now)
            game = .cursorAmbush(round)
        } else { endSoloPlay() }
    }

    private var canStartSoloPlay: Bool {
        screen != nil && pet.kind == .dog && !pet.quiet && !isVisiting && !home.isResting && guest == nil && game == nil
    }

    private func start(_ game: Game, kind: SoloPlay, countsAsAttention: Bool = true) {
        home.cancelSit(at: now)
        pacing.begin(.play)
        sendCourierHome()
        clearPlayPlacement()
        clearDish()
        pettingGesture = PettingGesture()
        playEffort = 0
        if countsAsAttention { noticeAttention(at: now) }
        ledge = nil
        self.game = game
        onSoloPlay?(kind)
    }

    private func finishSoloPlay() {
        if case .tug = game, !pet.quiet { startClock() }
        if case .fetch = game {
            home.canvas.turnProgress = nil
            home.canvas.playToy = nil
            home.canvas.toyGesture = nil
        }
        if case .hiddenTreat = game {
            treatMarker.clear()
            home.canvas.bite = 0
        }
        if case .toy(let round) = game {
            if let toy = deskToy, let screen {
                let heldGrip: CGFloat?
                if let gesture = home.canvas.toyGesture, gesture.held,
                   let mouth = PuppyArt.toyMouthLayout(for: home.canvas) {
                    let grip = mouth.desktopGrip(for: toy, gesture: gesture)
                    heldGrip = home.x + home.canvas.facing * grip.x
                } else {
                    heldGrip = nil
                }
                toyWindow.park(at: heldGrip, floor: screen.visibleFrame.minY + 3)
                toyInterest?.deferUntil(at: now, affinity: round.affinity)
                toyOfferStatus = .leftForLater
            }
            home.canvas.playToy = nil
            home.canvas.toyGesture = nil
        }
        if case .toyFollow = game, deskToy != nil { toyOfferStatus = .leftForLater }
        game = nil
        automaticWalk = false
        walkScenery.clear()
        home.guidedWalkStep = nil
        home.canvas.leashOpacity = 0
        home.canvas.grassMotion = nil
        playEffort = 0
        home.canvas.tugShift = 0
        home.canvas.tugStep = nil
        home.canvas.tugStance = nil
        home.canvas.tugResting = false
        rope.clear()
        ball.clear()
        nextWalk = now + 5
        onSoloPlay?(nil)
    }

    private func fetchSpeed(from: CGFloat, to: CGFloat) -> CGFloat {
        min(620, max(250, abs(to - from) / 2.7))
    }

    private func stepGame(on screen: NSScreen, floor: CGFloat, at timestamp: Double, delta: Double) {
        guard let game else { return }
        if [.run, .carryRun].contains(home.canvas.pose) { playEffort += delta }
        switch game {
        case .fetchReady(let landing):
            guard homeHasLanded(on: floor) else { return }
            guard let mouth = PuppyArt.toyMouthLayout(for: home.canvas) else {
                settleAfterPlay(at: timestamp)
                return
            }
            let origin = home.x
            let grip = mouth.desktopGrip(for: .tennisBall, gesture: ToyGesture(dip: 1)).x
            var facing: CGFloat = landing >= origin ? 1 : -1
            if clamp(landing - facing * grip, on: screen) != landing - facing * grip { facing *= -1 }
            let stop = clamp(landing - facing * grip, on: screen)
            self.game = .fetch(.chasing(returnTo: origin, facing: facing))
            ball.toss(from: origin, to: landing, at: timestamp, staysOnGround: true, groundScale: mouth.scale)
            home.move(to: stop, speed: fetchSpeed(from: origin, to: stop), then: .idle, facing: facing, slowArrival: true)
        case .fetch(let round):
            stepFetch(round, at: timestamp)
        case .cursor(let until, let spontaneous):
            // Finish the short hop before changing direction or leaving play.
            if home.pose == .pounce && timestamp < home.until { return }
            let pointer = NSEvent.mouseLocation
            guard timestamp < until, screen.visibleFrame.contains(pointer),
                  !spontaneous || (pet.chasesCursorAutomatically && pointer.y <= floor + 150
                                     && abs(pointer.x - home.x) < 260) else {
                settleAfterPlay(at: timestamp)
                return
            }
            guard homeHasLanded(on: floor), !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
            let target = clamp(pointer.x, on: screen)
            let gap = abs(target - home.x)
            if gap > 16 {
                home.move(to: target, speed: min(225, 3.5 * gap), then: .idle,
                          traveling: gap >= 34 ? .run : .walk)
            } else if home.target != nil {
                home.act(.idle, for: 0.16, now: timestamp)
            } else if timestamp >= home.until, pointer.y > floor + 60, pointer.y < floor + 115 {
                home.canvas.facing = pointer.x < home.x ? -1 : 1
                home.act(.pounce, for: 0.55, now: timestamp)
            }
        case .cursorAmbush(var round):
            if home.pose == .pounce && (timestamp < home.until || home.target != nil) { return }
            let pointer = NSEvent.mouseLocation
            let available = pet.chasesCursorAutomatically && NSEvent.pressedMouseButtons == 0
                && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && screen.visibleFrame.contains(pointer)
            let canvas = home.canvas
            let reach = CGSize(width: 53 * PuppyArt.spriteGrowth(for: canvas.breed, stage: canvas.stage),
                               height: 73 * PuppyArt.spriteHeightGrowth(for: canvas.breed, stage: canvas.stage))
            let action = round.action(for: available ? pointer : nil, near: CGPoint(x: home.x, y: floor),
                                      reach: reach, at: timestamp)
            self.game = .cursorAmbush(round)
            let offset = pointer.x - home.x
            let direction: CGFloat = offset < 0 ? -1 : 1
            switch action {
            case .finish:
                settleAfterPlay(at: timestamp)
            case .bow:
                break
            case .watch:
                watchCursor(offset: offset, at: timestamp)
            case .pounce:
                if abs(offset) >= 12 { canvas.facing = direction }
                let duration = CursorAmbush.Round.pounceDuration
                let lunge = min(18, max(0, abs(offset) - reach.width * 0.55))
                let landing = clamp(home.x + direction * lunge, on: screen)
                let travel = abs(landing - home.x)
                home.act(.pounce, for: duration, now: timestamp)
                if travel > 1 {
                    home.move(to: landing, speed: travel / duration, then: .curious,
                              seconds: 0.45, traveling: .pounce)
                }
            case .stalk, .chase:
                let stop = action == .stalk ? reach.width * 0.68 : 38
                let target = clamp(home.x + direction * max(0, abs(offset) - stop), on: screen)
                let distance = abs(target - home.x)
                if distance > 6 {
                    let pace = action == .stalk ? min(72, max(34, distance * 2.8))
                        : round.pace(distance: distance, at: timestamp)
                    home.move(to: target, speed: pace, then: .curious, seconds: 0.45,
                              traveling: pace >= 95 ? .run : .walk)
                } else {
                    watchCursor(offset: offset, at: timestamp)
                }
            }
        case .tug(let round):
            stepTug(round, on: screen, floor: floor, at: timestamp, delta: delta)
        case .walk(let walk):
            stepWalk(walk, on: screen, floor: floor, at: timestamp)
        case .boneReady:
            guard homeHasLanded(on: floor) else { return }
            let direction: CGFloat = home.x < screen.visibleFrame.midX ? 1 : -1
            let spot = clamp(home.x + direction * 128, on: screen)
            self.game = .bone
            home.move(to: spot, speed: 142, then: .chewBone, seconds: BoneChew.duration, traveling: .boneRun)
        case .bone:
            if home.target == nil && timestamp >= home.until { settleAfterPlay(at: timestamp) }
        case .toy(let round):
            stepToy(round, on: screen, floor: floor, at: timestamp)
        case .toyFollow(let until):
            let dog = CGPoint(x: home.x, y: floor)
            guard timestamp < until, let point = toyWindow.heldPosition,
                  toyWiggle.canFollow(point, near: dog, at: timestamp),
                  !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
                stopFollowingToy(at: timestamp)
                return
            }
            let gap = point.x - home.x
            let target = clamp(home.x + (gap < 0 ? -1 : 1) * max(0, abs(gap) - 34), on: screen)
            let distance = abs(target - home.x)
            if distance > 6 {
                let pace = min(110 * CGFloat(pet.breed.temperament.activity), max(35, 2.6 * distance))
                home.move(to: target, speed: pace, seconds: 0.1, traveling: .walk, slowArrival: true)
            } else if home.target != nil {
                home.act(.idle, for: 0.15, now: timestamp)
            }
        case .hiddenTreat(let trail):
            stepHiddenTreat(trail, on: screen, floor: floor, at: timestamp)
        }
    }

    private func stepFetch(_ round: FetchRound, at time: Double) {
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        switch round {
        case .chasing(let origin, let facing):
            guard !ball.flying, home.target == nil else { return }
            home.canvas.facing = facing
            home.act(.idle, for: 1.1, now: time)
            home.canvas.playToy = .tennisBall
            home.canvas.toyGesture = ToyGesture()
            game = .fetch(.reaching(returnTo: origin, began: time))
        case .reaching(let origin, let began):
            let age = time - began
            let dip = reduced ? 1 : ToyGesture.ease(age / 0.34)
            home.canvas.toyGesture = ToyGesture(dip: dip, opensMouth: !reduced && age >= 0.27)
            guard reduced || age >= 0.43 else { return }
            ball.clear()
            home.canvas.toyGesture = ToyGesture(dip: 1, held: true)
            game = .fetch(.lifting(returnTo: origin, began: time))
        case .lifting(let origin, let began):
            let age = time - began
            home.canvas.toyGesture = ToyGesture(dip: reduced ? 0 : 1 - ToyGesture.ease(age / 0.34), held: true)
            guard reduced || age >= 0.44 else { return }
            let facing: CGFloat = origin < home.x ? -1 : 1
            if !reduced && abs(origin - home.x) > 2 && facing != home.canvas.facing {
                game = .fetch(.turning(returnTo: origin, began: time))
            } else {
                returnFromFetch(to: origin)
            }
        case .turning(let origin, let began):
            home.canvas.turnProgress = ToyGesture.ease((time - began) / 0.22)
            if time - began >= 0.22 || reduced {
                home.canvas.facing = origin < home.x ? -1 : 1
                returnFromFetch(to: origin)
            }
        case .returning:
            if home.target == nil && time >= home.until { settleAfterPlay(at: time) }
        }
    }

    private func returnFromFetch(to origin: CGFloat) {
        home.canvas.turnProgress = nil
        home.canvas.playToy = nil
        home.canvas.toyGesture = nil
        home.move(to: origin, speed: fetchSpeed(from: home.x, to: origin) * 0.85,
                  then: .carry, seconds: 1.4, traveling: .carryRun)
        game = .fetch(.returning)
    }

    private func stepHiddenTreat(_ current: HiddenTreatTrail, on screen: NSScreen, floor: CGFloat, at time: Double) {
        guard home.target == nil, homeHasLanded(on: floor) else { return }
        var trail = current
        if trail.phase == .chew && time < home.until {
            let elapsed = time - (home.until - home.duration)
            home.canvas.bite = CGFloat(pow(max(0, sin(25 * elapsed)), 2))
            return
        }
        let advanceAt = trail.phase == .finalSniff ? home.until - 0.47 : home.until
        guard time >= advanceAt else { return }
        switch trail.phase {
        case .landing:
            trail.phase = .firstSniff
            home.move(to: trail.firstStop, speed: 82, then: .scent, seconds: 0.85, traveling: .walk)
        case .firstSniff:
            trail.phase = .finalSniff
            let canvas = home.canvas
            let muzzle = PuppyArt.diningMuzzle(breed: canvas.breed, stage: canvas.stage, in: canvas.artBounds)
            let stop = clamp(trail.spot - trail.facing * muzzle, on: screen)
            home.move(to: stop, speed: 72, then: .scent, seconds: 1.12, traveling: .walk, facing: trail.facing)
        case .finalSniff:
            trail.phase = .reveal
            treatMarker.show(at: trail.spot, floor: floor, preview: false)
        case .reveal:
            trail.phase = .chew
            treatMarker.clear()
            home.act(.chew, for: 0.85, now: time)
        case .chew:
            settleAfterPlay(at: time)
            return
        }
        game = .hiddenTreat(trail)
    }

    private func stepWalk(_ current: LeashWalk, on screen: NSScreen, floor: CGFloat, at time: Double) {
        // Finish descending from a window perch before attaching a floor-level leash.
        guard homeHasLanded(on: floor) else { return }
        var walk = current
        let pointer = automaticWalk ? CGPoint(x: walk.grassX, y: floor + 97) : NSEvent.mouseLocation
        walk.advance(pointer: pointer, visible: screen.visibleFrame,
                     limits: point(0, on: screen)...point(1, on: screen), at: time,
                     reducedMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        if automaticWalk, case .stopping = walk.stage, !walk.wantsToFinish {
            walk.end()
            onWalkEnding?()
        }
        if walk.finished { settleAfterPlay(at: time); return }
        let moving = abs(walk.velocity) > 1
        let pose: Pose = moving ? .walk : .idle
        if home.pose != pose || time >= home.until { home.act(pose, for: 1, now: time) }
        home.x = walk.x
        home.canvas.facing = walk.facing
        home.guidedWalkStep = moving ? walk.cycle : nil
        home.canvas.grassMotion = walk.motion
        home.canvas.leashOpacity = walk.opacity
        if moving { playEffort += 1.0 / 30 }
        game = .walk(walk)
    }

    private func drawWalk(floor: CGFloat) {
        guard case .walk(let walk) = game,
              let sprites = DogSprites.forPet(home.canvas.breed, stage: home.canvas.stage, look: home.canvas.dogLook) else { return }
        let canvas = home.canvas
        let art = canvas.artBounds
        let rect = CGRect(x: home.window.frame.minX + art.minX,
                          y: home.window.frame.minY + canvas.bounds.maxY - art.maxY,
                          width: art.width, height: art.height)
        let collar = WalkCollar(breed: canvas.breed, mouth: sprites.standingMouth, lowered: sprites.drinkingMuzzle,
                                amount: walk.motion?.lowering ?? 0)
        let anchor = collar.leashAnchor(in: rect, facing: canvas.facing, breed: canvas.breed, stage: canvas.stage)
        walkScenery.draw(walk, anchor: anchor, floor: floor, below: home.window)
    }

    private func settleAfterPlay(at time: Double) {
        let tired = playEffort >= 1.2
        finishSoloPlay()
        home.act(tired ? .pant : .happy, for: tired ? 3.2 : 1.5, now: time)
    }

    private func watchCursor(offset: CGFloat, at time: Double) {
        if abs(offset) >= 12 { home.canvas.facing = offset < 0 ? -1 : 1 }
        if home.target != nil || home.pose != .curious || time >= home.until {
            home.act(.curious, for: 0.85, now: time)
        }
    }

    private func reactToCursor(on screen: NSScreen, floor: CGFloat, at time: Double,
                               available: Bool, ambientReady: Bool) -> Bool {
        let mouse = NSEvent.mouseLocation
        let pointer = screen.visibleFrame.contains(mouse) ? mouse : nil
        let canReact = available && game == nil && home.target == nil
            && pet.kind == .dog && pet.chasesCursorAutomatically
            && courier == nil && NSEvent.pressedMouseButtons == 0
        let canGlance = canReact && home.pose == .idle && time >= home.until
        let looking = home.pose == .curious && home.until == cursorGlanceEndsAt
        let canInvite = canReact && (canGlance || looking) && homeHasLanded(on: floor)
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let support = homeFloor ?? targetHeight(on: floor)
        guard let reaction = cursorAmbush.reaction(
            to: pointer, near: CGPoint(x: home.x, y: support), at: time,
            canGlance: canGlance, canInvite: canInvite,
            canChase: canInvite && ambientReady && time - home.until >= 3,
            chaseChance: (0.035 + 0.16 * pet.temperament.playful) * pet.appearance.temperament.chasing
        ), let pointer else { return false }
        switch reaction {
        case .glance:
            if abs(pointer.x - home.x) >= 12 { home.canvas.facing = pointer.x < home.x ? -1 : 1 }
            home.act(.curious, for: 1.25, now: time)
            cursorGlanceEndsAt = home.until
        case .chase(let invited):
            let round = CursorAmbush.Round(pointer: pointer, at: time, invited: invited)
            start(.cursorAmbush(round), kind: .cursor, countsAsAttention: invited)
            home.canvas.facing = pointer.x < home.x ? -1 : 1
            home.act(.bow, for: CursorAmbush.Round.bowDuration, now: time)
        }
        return true
    }

    private func stepTug(_ round: TugRound, on screen: NSScreen, floor: CGFloat, at time: Double, delta: Double) {
        guard homeHasLanded(on: floor) else { return }
        var round = round
        if time >= round.endsAt { round.end() }
        let canvas = home.canvas
        let dog = PuppyArt.tugDog(breed: canvas.breed, stage: canvas.stage, in: canvas.artBounds)
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let visible = screen.visibleFrame
        round.advance(pointer: NSEvent.mouseLocation, floor: floor, visible: visible,
                      dogLimits: point(0, on: screen)...point(1, on: screen),
                      dog: dog, delta: delta, reducedMotion: reduced)
        if round.finished { settleAfterPlay(at: time); return }
        if round.gripping || round.stance.lift > 0 { playEffort += delta }
        canvas.facing = round.facing
        let moving = abs(round.velocity) > (home.pose == .run ? 12 : 20)
        let stepping = !reduced && round.stance.jumpPhase == nil && (round.gripping || (round.bracing && moving))
        home.tugStep(to: round.x, moving: stepping)
        canvas.tugStance = round.stance
        canvas.tugResting = round.resting
        let pose: Pose = round.bracing ? .tug : moving ? .run : .idle
        if home.pose != pose || home.until <= time { home.act(pose, for: 1, now: time) }
        rope.draw(round.points, in: visible.integral, below: home.window, opacity: round.ropeOpacity)
        game = .tug(round)
    }

    private func detectPetting(at timestamp: Double, floor: CGFloat) {
        guard !home.isResting, home.pose != .sit, !toyWindow.isBeingDragged else { pettingGesture = PettingGesture(); return }
        let mouse = NSEvent.mouseLocation
        let base = homeFloor ?? floor
        let height: CGFloat = home.pose == .bellyRub ? 55 : 77
        let overDog = game == nil && refreshment == nil && placement == nil && home.target == nil
            && approachingLedge == nil && homeIsAtSupport(on: floor)
            && (home.pose != .tailChase || timestamp >= home.until)
            && abs(mouse.x - home.x) < 35 && (base + 11...base + height).contains(mouse.y)
        guard let strokes = pettingGesture.sample(overDog ? mouse.x : nil, at: timestamp) else { return }
        pacing.begin(.interaction)
        noticeAttention(at: timestamp)
        if strokes == 2 {
            offersBelly = false
            home.say("♥", for: 1.1, now: timestamp)
        } else if strokes == 5 && pet.ownerBond >= 0.38 {
            offersBelly = Double.random(in: 0...1) < 0.6
            if offersBelly { home.say("♥", for: 1.1, now: timestamp) }
        }
        home.act(offersBelly ? .bellyRub : .petting, for: 1.8, now: timestamp)
        nextWalk = timestamp + 5
    }

    private func noticeAttention(at time: Double) {
        nextLonely = max(nextLonely, time + 230)
    }

    func wander(status: String) {
        guard pet.kind == .cat, !pet.quiet, outingEnds == nil, guest == nil, let screen else { return }
        ledge = nil
        let frame = screen.visibleFrame
        let edge = home.x < frame.midX ? frame.minX - 80 : frame.maxX + 80
        outingEnds = now + Double(abs(edge - home.x) / 250) + 24
        home.move(to: edge, speed: 250)
        onOuting?(status)
    }

    func comeHome() {
        guard outingEnds != nil else { return }
        outingEnds = nil
        nextOuting = now + Double.random(in: 120...215)
        onOuting?(nil)
        guard let screen, !pet.quiet else { return }
        home.x = clamp(home.x, on: screen)
        home.move(to: point(pet.perch, on: screen), speed: 250)
        home.window.orderFrontRegardless()
    }

    private func prepareVisitDeparture(animate: Bool) {
        clearVisit()
        clearCourier()
        putToyAway()
        endSoloPlay()
        clearDish()
        comeHome()
        approachingLedge = nil
        ledge = nil
        home.act(.idle, for: 0, now: now)
        home.say("", for: 0, now: now)
        if let screen, animate, home.window.isVisible, timer != nil {
            let frame = screen.visibleFrame
            visitDeparture = home.x <= frame.midX ? frame.minX - 95 : frame.maxX + 95
        } else {
            finishVisitDeparture()
        }
    }

    private func finishVisitDeparture() {
        visitDeparture = nil
        home.window.orderOut(nil)
        home.hideApproachBed()
        timer?.invalidate()
        timer = nil
        lastRestState = (false, false)
        onRestState?(false, false)
    }

    private func startToss(_ toss: VisitToss, on screen: NSScreen, at timestamp: Double) {
        guard let guest, home.canvas.breed != .cat else { return }
        stopVisitScene()
        clearDish()
        ledge = nil
        let bounds = point(0, on: screen)...point(1, on: screen)
        visitFetch = VisitFetchRound(toss: toss, home: home, guest: guest, ball: ball,
                                     bounds: bounds, at: timestamp)
    }

    private func perform(_ habit: Habit, on screen: NSScreen, at timestamp: Double) {
        switch habit {
        case .ball:
            if pet.kind == .cat {
                let aim = home.x + (home.canvas.facing < 0 ? -32 : 32)
                home.move(to: ledge?.hold(aim) ?? clamp(aim, on: screen), speed: 145, then: .pounce, seconds: 1.6)
            } else {
                let favorite = point(pet.perch, on: screen)
                let destination = ledge?.hold(favorite) ?? favorite
                home.move(to: destination, speed: 165, then: .carry, seconds: 3.5, traveling: .carryRun)
            }
        case .stretch:
            home.act(pet.kind == .cat ? .loaf : .stretch, for: 2.5, now: timestamp)
        case .checkIn:
            let mouse = NSEvent.mouseLocation
            let howFar = pet.kind == .cat ? 0.18 + 0.65 * pet.ownerBond : 0.25 + 0.65 * pet.temperament.social
            let reach = home.x + (mouse.x - home.x) * howFar
            let bark = pet.kind == .dog && timestamp >= nextBark && screen.frame.contains(mouse)
                && abs(mouse.x - home.x) < 260
            if bark { nextBark = timestamp + Double.random(in: 180...300) }
            home.move(to: ledge?.hold(reach) ?? clamp(reach, on: screen), speed: 150,
                      then: bark ? .bark : pet.kind == .dog ? .happy : .sniff, seconds: bark ? 0.85 : 1.6)
        }
        home.say(habit.cue(for: pet.kind), for: 4.3, now: timestamp)
        onHabit?(habit)
    }

    private func updateLedge(on screen: NSScreen, at timestamp: Double) {
        guard !home.isResting, let current = ledge ?? approachingLedge else { return }
        let arrived = approachingLedge != nil && home.target == nil
        guard arrived || timestamp >= ledgeCheck else { return }
        ledgeCheck = timestamp + 2
        guard let updated = WindowLedge.visible(on: screen).first(where: { $0.id == current.id }) else {
            ledge = nil
            return
        }
        let entry = updated.hold(home.x)
        if approachingLedge != nil {
            if abs(home.x - entry) < 1, arrived {
                ledge = updated
                nextWalk = timestamp + 5
            } else {
                approachingLedge = updated
                if home.target != entry { home.move(to: entry, speed: 110, traveling: .walk) }
            }
        } else {
            ledge = updated
            if let target = home.target { home.target = updated.hold(target) }
            else if entry != home.x { home.move(to: entry, speed: 105, traveling: .walk) }
        }
    }

    private func roam(on screen: NSScreen, at timestamp: Double, activity: Double) {
        if ledge != nil && Double.random(in: 0...1) < 0.33 {
            ledge = nil
            return
        }
        pacing.begin(.walk)
        let temperament = pet.temperament
        if pet.exploresWindows && ledge == nil && Double.random(in: 0...1) < 0.19 + 0.18 * temperament.curious,
           let candidate = WindowLedge.visible(on: screen).first {
            approachingLedge = candidate
            home.move(to: candidate.hold(home.x), speed: 110, traveling: .walk)
            ledgeCheck = timestamp + 2
        } else {
            let span = 160 + 130 * temperament.curious
            let aim = home.x + CGFloat(Double.random(in: -span...span))
            let end = ledge?.hold(aim) ?? clamp(aim, on: screen)
            let investigates = pet.kind == .dog && ledge == nil && abs(end - home.x) > 14
                && Double.random(in: 0..<1) < 0.07 + 0.42 * temperament.curious
            let glances = investigates && Double.random(in: 0..<1) < 0.20 + 0.40 * temperament.curious
            home.move(to: end, speed: 53 + 48 * temperament.playful,
                      then: glances ? .curious : investigates ? .sniff : .idle, seconds: investigates ? 1.5 : 1,
                      traveling: .walk)
        }
        nextWalk = timestamp + Double.random(in: 7...14) / activity
    }

    private func targetHeight(on floor: CGFloat) -> CGFloat {
        ledge?.height ?? floor
    }

    private func homeIsAtSupport(on floor: CGFloat) -> Bool {
        abs((homeFloor ?? floor) - targetHeight(on: floor)) <= 0.5
    }

    private func homeHasLanded(on floor: CGFloat) -> Bool {
        ledge == nil && homeIsAtSupport(on: floor)
    }

    private func startBedtimeIfLanded(on screen: NSScreen, floor: CGFloat, at timestamp: Double) {
        guard let arrival = pendingBedtime, homeHasLanded(on: floor) else { return }
        pendingBedtime = nil
        let bedX = point(pet.perch, on: screen)
        let duration: Double = 365 * 86_400
        if pet.kind == .dog {
            home.goToBed(at: bedX, for: duration, now: timestamp, alreadyTuckedIn: arrival == .tuckedIn)
        } else {
            home.x = bedX
            home.act(.sleep, for: duration, now: timestamp)
        }
    }

    private func step() {
        guard let screen else { return }
        let timestamp = now
        let floor = screen.visibleFrame.minY + 3
        let delta = min(0.09, max(0, timestamp - elapsed))
        elapsed = timestamp
        if isVisiting {
            if let edge = visitDeparture {
                if homeHasLanded(on: floor), home.target == nil { home.move(to: edge, speed: 270) }
                drawHome(at: timestamp, delta: delta, floor: floor)
                if home.target == nil && homeHasLanded(on: floor) && home.x == edge { finishVisitDeparture() }
            }
            return
        }
        if pet.quiet {
            if pet.showsBedtimePet {
                startBedtimeIfLanded(on: screen, floor: floor, at: timestamp)
                drawHome(at: timestamp, delta: delta, floor: floor)
                let settling = pendingBedtime != nil || home.settling(at: timestamp)
                if timer != nil && slowClock == settling { startClock(slow: !settling) }
            }
            return
        }
        if let until = outingEnds {
            if timestamp >= until {
                comeHome()
            } else if home.target == nil {
                home.window.orderOut(nil)
                return
            }
        }
        if let routine = scheduledRoutine, let guest, timestamp >= routine.at, homeHasLanded(on: floor),
           home.target == nil, guest.target == nil, !home.isResting, !guest.isResting {
            scheduledRoutine = nil
            if pet.hunger() < 0.86 {
                let receptive = visitTemperament?.isReceptive(afterWarmup: true) == true
                let scene = activity(routine.activity, receptive: receptive)
                onRoutineActivity?(scene, receptive)
            }
        }
        updateLedge(on: screen, at: timestamp)
        if let activity = visitSceneAfterLanding, let guest, homeHasLanded(on: floor) {
            visitSceneAfterLanding = nil
            startVisitScene(activity, guest: guest, on: screen)
        }
        ball.step(at: timestamp, floor: floor)
        if let visitFetch {
            if !visitFetch.step(at: timestamp) { self.visitFetch = nil }
        } else if !tosses.isEmpty && !isResting && guest?.isResting != true && homeHasLanded(on: floor) {
            startToss(tosses.removeFirst(), on: screen, at: timestamp)
        }
        if case .toy = game {} else {
            _ = toyWindow.stepDrop(at: timestamp, floor: floor,
                                   reduced: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        }
        stepHeldToy(floor: floor, at: timestamp)
        stepGame(on: screen, floor: floor, at: timestamp, delta: delta)
        if game == nil, let quietAfterPlay {
            update(with: quietAfterPlay)
            return
        }
        stepDish(at: timestamp, floor: floor)
        stepVisitScene(on: screen, floor: floor, at: timestamp)
        stepVisitNap(on: screen, floor: floor, at: timestamp)
        if pet.kind == .dog && guest == nil { detectPetting(at: timestamp, floor: floor) }
        if home.target == nil, timestamp >= home.until, [.petting, .bellyRub].contains(home.pose) {
            home.act(.happy, for: 1.1, now: timestamp)
        }
        if home.target == nil, timestamp >= home.until, home.pose == .pant {
            home.act(.sleepy, for: 1.35, now: timestamp)
        }
        if mealPending && game == nil && !isResting && homeHasLanded(on: floor)
            && home.target == nil && timestamp >= home.until {
            serveMeal()
        }
        let engaged = home.target != nil || home.isResting
            || approachingLedge != nil || !homeIsAtSupport(on: floor)
            || guest != nil || outingEnds != nil || game != nil || refreshment != nil || placement != nil
        let busy = engaged || timestamp < home.until
        if let finished = pacing.update(at: timestamp, busy: busy, activity: pet.ambientActivity) {
            switch finished {
            case .habit:
                nextHabit = timestamp + max(45, Double.random(in: 60...105) / pet.ambientActivity)
            case .nap:
                nextNap = timestamp + Double.random(in: 180...300) / pet.ambientActivity
            case .water:
                nextWater = timestamp + Double.random(in: 430...780)
            case .surprise:
                nextSurprise = timestamp + Double.random(in: 300...620)
            default: break
            }
        }
        if !busy && (toyInterest?.isNewOffer == true || pacing.canStart(at: timestamp, busy: false)) {
            considerToy(on: screen, floor: floor, at: timestamp)
        }
        let ambientReady = pacing.canStart(at: timestamp, busy: busy)
        if !reactToCursor(on: screen, floor: floor, at: timestamp, available: !engaged && home.pose != .sit, ambientReady: ambientReady),
           timestamp >= nextWalk && game == nil && ambientReady {
            let height = pet.hunger()
            let temperament = pet.temperament
            let activity = pet.kind == .dog ? pet.ambientActivity : 1
            let mouse = NSEvent.mouseLocation
            let cursorDistance = abs(mouse.x - home.x)
            if ledge != nil {
                roam(on: screen, at: timestamp, activity: activity)
            } else if pet.canWander && height < 0.86 && timestamp >= nextOuting {
                wander(status: "Out exploring")
            } else if pet.kind == .dog && timestamp >= nextWater {
                nextWater = timestamp + Double.random(in: 430...780)
                serve(.water, on: screen, at: timestamp)
            } else if pet.kind == .dog && height >= 0.86 && timestamp >= nextMealReminder
                        && screen.frame.contains(mouse)
                        && min(CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .mouseMoved),
                               CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)) < 45 {
                nextMealReminder = timestamp + Double.random(in: 720...1_200)
                pacing.begin(.attention)
                home.canvas.facing = mouse.x < home.x ? -1 : 1
                home.act(.curious, for: 2.3, now: timestamp)
                home.say("Dinner?", for: 2.3, now: timestamp)
            } else if (pet.kind == .dog || height < 0.86) && timestamp >= nextHabit {
                pacing.begin(.habit)
                perform(pet.spontaneousHabit(), on: screen, at: timestamp)
                nextHabit = timestamp + max(45, Double.random(in: 60...105) / activity)
                nextWalk = timestamp + 6
            } else if pet.kind == .dog && timestamp >= nextLonely && screen.frame.contains(mouse)
                        && cursorDistance < 340 && CGEventSource.secondsSinceLastEventType(.combinedSessionState,
                                                                                        eventType: .mouseMoved) < 30 {
                home.canvas.facing = mouse.x < home.x ? -1 : 1
                pacing.begin(.attention)
                home.act(.lonely, for: 2.3, now: timestamp)
                nextLonely = timestamp + Double.random(in: 260...450)
                nextWalk = timestamp + 4
            } else if pet.kind == .dog && timestamp >= nextSurprise && ledge == nil
                        && timestamp >= home.until && home.rest == nil
                        && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                pacing.begin(.surprise)
                let chance = DogTailChase.chance(breed: pet.appearance, stage: pet.stage, playful: temperament.playful)
                if Double.random(in: 0..<1) < chance {
                    startTailChase(at: timestamp)
                } else {
                    home.act(.sneeze, for: 1.25, now: timestamp)
                    nextWalk = timestamp + 5
                }
                nextSurprise = timestamp + Double.random(in: 300...620)
            } else if pet.kind == .cat && pet.chasesCursorAutomatically && timestamp >= nextCursorChase
                        && temperament.playful > 0.46 && height < 0.86
                        && (30...140).contains(cursorDistance) && (floor...(floor + 120)).contains(mouse.y)
                        && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                        && Double.random(in: 0..<1) < 0.18 {
                nextCursorChase = timestamp + Double.random(in: 150...270)
                start(.cursor(until: timestamp + 2.4, spontaneous: true), kind: .cursor)
            } else if timestamp >= nextNap && (pet.kind == .dog
                        ? Double.random(in: 0..<1) < ActivityPacing.dogNapChance(activity: activity, hunger: height)
                        : Double.random(in: 0..<1) < 0.23 / activity || height >= 0.86) {
                let bedX = point(pet.perch, on: screen)
                pacing.begin(.nap)
                let duration = ActivityPacing.napDuration(activity: activity)
                if pet.kind == .dog { home.goToBed(at: bedX, for: duration, now: timestamp) }
                else { home.move(to: bedX, speed: 66, then: .sleep, seconds: duration) }
                if pet.kind == .cat && height >= 0.86 { home.say("Dinner?", for: 3, now: timestamp) }
                nextWalk = timestamp + 21
            } else if pet.kind == .dog && timestamp >= home.until
                        && Double.random(in: 0..<1) < 0.04 + 0.08 * (1 - temperament.playful) {
                let yawns = Double.random(in: 0..<1) < 0.35 + 0.25 * (1 - temperament.playful)
                pacing.begin(.attention)
                home.act(yawns ? .yawn : .sleepy, for: yawns ? 1.7 : 2.2, now: timestamp)
                nextWalk = timestamp + 5
            } else {
                roam(on: screen, at: timestamp, activity: activity)
            }
        }
        drawHome(at: timestamp, delta: delta, floor: floor)
        drawWalk(floor: floor)
        guest?.draw(floor: floor, now: timestamp, delta: delta)
        stepCourier(at: timestamp, delta: delta, floor: floor)
        if departing && guest?.target == nil { clearVisit() }
    }

    private func drawHome(at time: Double, delta: Double, floor: CGFloat) {
        let destination = targetHeight(on: floor)
        let oldFloor = homeFloor ?? floor
        let difference = destination - oldFloor
        let distance: CGFloat
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            distance = abs(difference)
        } else { distance = 450 * delta }
        let newFloor = oldFloor + max(-distance, min(distance, difference))
        homeFloor = newFloor
        let barkBeat = 0.10
        let beforeBark = home.canvas.pose != .bark || home.canvas.phase < barkBeat
        let beforeSneeze = home.canvas.pose == .sneeze && home.canvas.phase < 0.43
        let allowsClick: Bool
        if case .cursorAmbush = game { allowsClick = false } else { allowsClick = !isVisiting }
        let airborne = abs(newFloor - destination) > 0.5
        home.draw(floor: newFloor, now: time, delta: delta, bedFloor: floor, allowsClick: allowsClick,
                  airborne: airborne)
        let restState = (resting: isResting, waking: home.isLeavingBed)
        if restState != lastRestState {
            lastRestState = restState
            onRestState?(restState.resting, restState.waking)
        }
        if beforeBark && home.canvas.pose == .bark && home.canvas.phase >= barkBeat {
            home.say("Woof!", for: 1.1, now: time)
            if pet.barkSounds == true { barkSound?.play() }
        }
        if beforeSneeze && home.canvas.pose == .sneeze && home.canvas.phase >= 0.43 {
            home.say("Achoo!", for: 0.75, now: time)
        }
    }

    private func point(_ value: Double, on screen: NSScreen) -> CGFloat {
        let frame = screen.visibleFrame
        return frame.minX + 60 + CGFloat(value) * max(1, frame.width - 120)
    }

    private func clamp(_ x: CGFloat, on screen: NSScreen) -> CGFloat {
        min(point(1, on: screen), max(point(0, on: screen), x))
    }

    private static func displayID(_ screen: NSScreen) -> UInt32? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    private static func findScreen(_ id: UInt32?) -> NSScreen? {
        if let id, let exact = NSScreen.screens.first(where: { displayID($0) == id }) { return exact }
        return NSScreen.screens.first ?? NSScreen.main
    }
}

private extension Trick {
    var pose: Pose {
        switch self {
        case .sit: return .sit
        case .come: return .play
        case .spin: return .spin
        case .tailChase: return .tailChase
        case .bow: return .bow
        case .highFive: return .paw
        case .rollOver: return .roll
        }
    }
}
