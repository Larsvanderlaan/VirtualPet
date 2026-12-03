import CoreGraphics

struct PettingGesture {
    private var extreme: CGFloat?
    private var direction: CGFloat = 0
    private var lastMotion = 0.0
    private var previous: CGFloat?
    private var strokes = 0

    mutating func sample(_ x: CGFloat?, at time: Double) -> Int? {
        guard let x else { self = Self(); return nil }
        if time - lastMotion > 0.65 {
            self = Self()
            lastMotion = time
        }
        if let previous, abs(x - previous) < 1 { return nil }
        previous = x
        lastMotion = time
        guard let extreme else { self.extreme = x; return nil }
        let travel = x - extreme
        if direction == 0 {
            if abs(travel) >= 10 {
                direction = travel > 0 ? 1 : -1
                self.extreme = x
            }
        } else if travel * direction > 0 {
            self.extreme = x
        } else if abs(travel) >= 11 {
            direction = -direction
            self.extreme = x
            strokes += 1
            return strokes >= 2 ? strokes : nil
        }
        return nil
    }
}
