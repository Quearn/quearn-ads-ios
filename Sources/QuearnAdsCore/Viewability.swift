import Foundation

/// Viewability math, as the network counts it. Feed it the visible share of the ad (0...1) every now and then.
///
/// - impression: drawn and at least a sliver on screen (fires once);
/// - viewable: at least `area` visible continuously for `needMs` (fires once, with the milliseconds in view).
public struct QuearnViewability {
    public let area: Double
    public let needMs: Int
    public private(set) var impressed = false
    public private(set) var viewable = false
    private var since: TimeInterval?

    public init(area: Double, needMs: Int) { self.area = area; self.needMs = needMs }

    public enum Fire: Equatable { case none, impression, viewable(ms: Int), both(ms: Int) }

    /// `fraction` is the visible share of the ad; `inForeground` is false while the app or window is not shown.
    public mutating func update(fraction: Double, at t: TimeInterval, inForeground: Bool = true) -> Fire {
        var imp = false
        if !impressed && inForeground && fraction > 0 { impressed = true; imp = true }
        var view: Int?
        if !viewable {
            if inForeground && fraction >= area {
                if since == nil { since = t }
                let ms = Int((t - (since ?? t)) * 1000)
                if ms >= needMs { viewable = true; view = ms }
            } else {
                since = nil   // a break restarts the clock
            }
        }
        switch (imp, view) {
        case (true, let v?): return .both(ms: v)
        case (true, nil): return .impression
        case (false, let v?): return .viewable(ms: v)
        default: return .none
        }
    }

    /// Share of `ad` (width x height) inside `visible`; ads larger than the screen count against the screen.
    public static func fraction(adWidth: Double, adHeight: Double, visibleWidth: Double, visibleHeight: Double, screenWidth: Double, screenHeight: Double) -> Double {
        let area = adWidth * adHeight
        guard area > 0 else { return 0 }
        let denom = min(area, screenWidth * screenHeight)
        return denom > 0 ? min(1, visibleWidth * visibleHeight / denom) : 0
    }
}
