import Foundation

/// IAB TCF v2 and US privacy strings, as a consent tool saves them in UserDefaults.standard.
public enum QuearnConsent {
    struct Iab { var gdpr: Bool?; var tcf: String?; var usp: String?; var storage: Bool? }

    static func iab(_ defaults: UserDefaults) -> Iab {
        var gdpr: Bool?
        if let n = defaults.object(forKey: "IABTCF_gdprApplies") {
            if let i = n as? Int { gdpr = i == 1 }
            else if let b = n as? Bool { gdpr = b }
            else if let s = n as? String { gdpr = s == "1" || s.lowercased() == "true" }
        }
        let tcf = (defaults.string(forKey: "IABTCF_TCString")).flatMap { $0.isEmpty ? nil : $0 }
        let usp = (defaults.string(forKey: "IABUSPrivacy_String")).flatMap { $0.isEmpty ? nil : $0 }
        // TCF purpose 1 is "store and access information on a device".
        var storage: Bool?
        if gdpr == true, let p = defaults.string(forKey: "IABTCF_PurposeConsents") { storage = p.hasPrefix("1") }
        return Iab(gdpr: gdpr, tcf: tcf, usp: usp, storage: storage)
    }

    public static func storageAllowed(_ config: QuearnConfig, defaults: UserDefaults = .standard) -> Bool {
        let i = iab(defaults)
        if let s = config.consent?.allowStorage { return s }
        if let s = i.storage { return s }
        return !(config.consent?.gdprApplies == true || i.gdpr == true)
    }

    public static func adsAllowed(_ config: QuearnConfig) -> Bool { config.consent?.allowAds != false }

    /// The `consent` object of a serve request, or nil when nothing is known.
    public static func json(_ config: QuearnConfig, defaults: UserDefaults = .standard) -> [String: Any]? {
        let c = config.consent
        let i = iab(defaults)
        let gdpr = c?.gdprApplies ?? i.gdpr
        let tcf = c?.tcString ?? i.tcf
        let usp = c?.usPrivacy ?? i.usp
        let storage: Bool? = c?.allowStorage ?? i.storage ?? (gdpr == true ? false : nil)
        if gdpr == nil && tcf == nil && usp == nil && storage == nil { return nil }
        var o: [String: Any] = [:]
        if let g = gdpr { o["gdpr"] = g }
        if let t = tcf, t.count <= 2000 { o["tcf"] = t }
        if let u = usp, u.count <= 64 { o["usp"] = u }
        if let s = storage { o["storage"] = s }
        return o
    }

    /// The kit's own random id for this install, for frequency caps. Never an account, email or advertising id.
    /// Only with storage consent and never in apps for children; deleted when consent goes away.
    public static func viewer(_ config: QuearnConfig, defaults: UserDefaults = .standard) -> String? {
        let key = "com.quearn.ads.viewer"
        if config.childDirected || !storageAllowed(config, defaults: defaults) {
            if defaults.object(forKey: key) != nil { defaults.removeObject(forKey: key) }
            return nil
        }
        if let v = defaults.string(forKey: key) { return v }
        let chars = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-")
        var g = SystemRandomNumberGenerator()
        let id = String((0..<16).map { _ in chars[Int(g.next() % UInt64(chars.count))] })
        defaults.set(id, forKey: key)
        return id
    }
}
