import Foundation

public enum QuearnAdKind { case banner, native, interstitial, rewarded }

/// Asks the serve endpoint for an ad, with the network's manners: no retry of a no_fill within 30 seconds for the
/// same slot, a pause after slow_down, and the last 12 shown ads sent as `exclude`.
public final class QuearnLoader {
    public static let shared = QuearnLoader()

    public static let noFillBackoff: TimeInterval = 30
    public static let bannerRefresh: TimeInterval = 60

    private let config: QuearnConfig
    private let transport: QuearnTransport
    private let now: () -> TimeInterval
    private let defaults: UserDefaults
    private let lock = NSLock()
    private var noFillAt: [String: TimeInterval] = [:]
    private var shown: [String] = []

    public init(config: QuearnConfig = .shared,
                transport: QuearnTransport = QuearnURLSessionTransport(),
                defaults: UserDefaults = .standard,
                now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.config = config; self.transport = transport; self.now = now; self.defaults = defaults
    }

    private func recentNoFill(_ key: String, at t: TimeInterval) -> Bool {
        lock.lock(); defer { lock.unlock() }
        if let at = noFillAt[key] { return t - at < Self.noFillBackoff }
        return false
    }

    private func rememberNoFill(_ key: String, at t: TimeInterval) {
        lock.lock(); noFillAt[key] = t; lock.unlock()
    }

    private func recentShown() -> [String] {
        lock.lock(); defer { lock.unlock() }
        return Array(shown.suffix(12))
    }

    public func markShown(_ id: String) {
        guard !id.isEmpty else { return }
        lock.lock(); defer { lock.unlock() }
        shown.removeAll { $0 == id }
        shown.append(id)
        if shown.count > 12 { shown.removeFirst(shown.count - 12) }
    }

    /// The JSON body of a serve request.
    public func serveBody(unit: String, size: QuearnAdSize?, width: Int, height: Int) -> Data {
        var o: [String: Any] = ["unit": unit, "platform": "ios", "sdk": QuearnWire.sdkName, "bundle": config.bundle]
        if let wire = size?.wire {
            o["size"] = wire
        } else if width > 0 && height > 0 {
            o["width"] = min(max(width, 50), 4000)
            o["height"] = min(max(height, 50), 4000)
        }
        if let v = QuearnConsent.viewer(config, defaults: defaults) { o["viewer"] = v }
        if let c = QuearnConsent.json(config, defaults: defaults) { o["consent"] = c }
        let ex = recentShown()
        if !ex.isEmpty { o["exclude"] = ex }
        o["lang"] = Locale.preferredLanguages.first ?? "en"
        if config.testMode { o["test"] = true }
        return (try? JSONSerialization.data(withJSONObject: o)) ?? Data()
    }

    public func load(unit rawUnit: String, kind: QuearnAdKind, size: QuearnAdSize? = nil, width: Int = 0, height: Int = 0) async throws -> NetworkAd {
        let unit = rawUnit.trimmingCharacters(in: .whitespacesAndNewlines)
        guard QuearnWire.isUnit(unit) else { throw QuearnAdError.invalidUnit }
        guard QuearnConsent.adsAllowed(config) else { throw QuearnAdError.consentDeclined }
        let t = now()
        if t < config.quietUntil { throw QuearnAdError.slowDown }
        let key = unit + "|" + String(describing: kind)
        if recentNoFill(key, at: t) { throw QuearnAdError.noFill }

        guard let url = URL(string: config.base + "/api/net/v1/serve/") else { throw QuearnAdError.badResponse }
        let body = serveBody(unit: unit, size: size, width: width, height: height)
        let a = await transport.post(url, body: body, userAgent: config.userAgent)
        if let f = a.failure { throw QuearnAdError(f) }
        let json = a.json()
        if a.status == 429 {
            let wait = (json?["retryAfter"] as? Int) ?? a.retryAfter
            config.quietUntil = now() + Double(wait > 0 ? wait : 30)
            throw QuearnAdError.slowDown
        }
        if a.status >= 500 { throw QuearnAdError("server_error") }
        guard let json = json else { throw a.status >= 400 ? QuearnAdError("bad_request") : QuearnAdError.badResponse }
        if let adJSON = json["ad"], !(adJSON is NSNull) {
            guard let data = try? JSONSerialization.data(withJSONObject: adJSON),
                  let ad = try? JSONDecoder().decode(NetworkAd.self, from: data),
                  QuearnWire.webURL(ad.click) != nil, QuearnWire.webURL(ad.events) != nil, !ad.token.isEmpty
            else { throw QuearnAdError.badResponse }
            guard Self.fits(ad, kind) else { throw QuearnAdError.wrongFormat }
            return ad
        }
        let reason = (json["reason"] as? String) ?? (a.status >= 400 ? "bad_request" : "no_fill")
        if reason == "no_fill" { rememberNoFill(key, at: now()) }
        throw QuearnAdError(reason)
    }

    /// The ad suits the way it was loaded (a unit id pasted into the wrong kind of call shows up here).
    public static func fits(_ ad: NetworkAd, _ kind: QuearnAdKind) -> Bool {
        switch kind {
        case .rewarded: return ad.reward != nil || ad.format == "rewarded"
        case .interstitial: return ad.format != "banner" && ad.format != "anchor" && ad.format != "rewarded"
        case .banner, .native: return ad.format != "interstitial" && ad.format != "rewarded"
        }
    }
}

/// Full-screen gap: at least 60 s between two full-screen ads, and the unit's own `minGapSec` (180 when unset).
public final class QuearnFullScreenGap {
    public static let shared = QuearnFullScreenGap()
    private let now: () -> TimeInterval
    private var lastEnded: TimeInterval?
    private let lock = NSLock()
    public init(now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) { self.now = now }

    public func secondsLeft(minGapSec: Int?) -> Int {
        lock.lock(); defer { lock.unlock() }
        guard let last = lastEnded else { return 0 }
        let need = max(60, (minGapSec ?? 0) > 0 ? minGapSec! : 180)
        return max(0, need - Int(now() - last))
    }
    public func ended() { lock.lock(); lastEnded = now(); lock.unlock() }
}
