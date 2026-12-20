import Foundation

/// Settings and shared state of the kit. The UIKit layer fills it in `QuearnAds.start()`.
public final class QuearnConfig {
    public static let shared = QuearnConfig()

    private let lock = NSLock()
    private var _publisherId: String?
    private var _bundle: String?
    private var _base = QuearnWire.defaultBase
    private var _testMode: Bool?
    private var _childDirected = false
    private var _reduceMotion = false
    private var _userAgent: String?
    private var _consent: QuearnConsentOverride?
    private var _quietUntil: TimeInterval = 0

    public init() {}

    private func read<T>(_ f: () -> T) -> T { lock.lock(); defer { lock.unlock() }; return f() }
    private func write(_ f: () -> Void) { lock.lock(); f(); lock.unlock() }

    public var publisherId: String? { get { read { _publisherId } } set { write { _publisherId = newValue } } }
    /// The app's bundle id; defaults to `Bundle.main.bundleIdentifier`.
    public var bundle: String { get { read { _bundle } ?? Bundle.main.bundleIdentifier ?? "" } set { write { _bundle = newValue } } }
    public var base: String { get { read { _base } } set { write { _base = newValue } } }
    public var childDirected: Bool { get { read { _childDirected } } set { write { _childDirected = newValue } } }
    /// Own switch: calmer ads (no autoplay motion). The device's reduced-motion setting is never read.
    public var reduceMotion: Bool { get { read { _reduceMotion } } set { write { _reduceMotion = newValue } } }
    public var consent: QuearnConsentOverride? { get { read { _consent } } set { write { _consent = newValue } } }
    public var userAgentOverride: String? { get { read { _userAgent } } set { write { _userAgent = newValue } } }
    /// Seconds (monotonic) until which serve requests wait after a 429.
    public var quietUntil: TimeInterval { get { read { _quietUntil } } set { write { _quietUntil = newValue } } }

    /// Test ads: on in debug builds by default, overridable.
    public var testMode: Bool {
        get {
            read {
                if let t = _testMode { return t }
                #if DEBUG
                return true
                #else
                return false
                #endif
            }
        }
        set { write { _testMode = newValue } }
    }

    public var userAgent: String { userAgentOverride ?? QuearnUserAgent.current() }
}

/// What the app's own consent tool says, when the app wants to say it directly.
public struct QuearnConsentOverride: Equatable {
    public var gdprApplies: Bool?
    public var tcString: String?
    public var usPrivacy: String?
    public var allowStorage: Bool?
    /// False: no ads are requested at all.
    public var allowAds: Bool
    public init(gdprApplies: Bool? = nil, tcString: String? = nil, usPrivacy: String? = nil, allowStorage: Bool? = nil, allowAds: Bool = true) {
        self.gdprApplies = gdprApplies; self.tcString = tcString; self.usPrivacy = usPrivacy
        self.allowStorage = allowStorage; self.allowAds = allowAds
    }
}

public enum QuearnUserAgent {
    /// "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) QuearnSDK/1.0.0 (iOS)" built from the real system version.
    public static func make(osVersion: OperatingSystemVersion, device: String = "iPhone") -> String {
        let v = osVersion.patchVersion > 0 ? "\(osVersion.majorVersion)_\(osVersion.minorVersion)_\(osVersion.patchVersion)" : "\(osVersion.majorVersion)_\(osVersion.minorVersion)"
        let cpu = device == "iPad" ? "CPU OS" : "CPU iPhone OS"
        return "Mozilla/5.0 (\(device); \(cpu) \(v) like Mac OS X) QuearnSDK/\(QuearnWire.sdkVersion) (iOS)"
    }

    public static func current(device: String = "iPhone") -> String {
        make(osVersion: ProcessInfo.processInfo.operatingSystemVersion, device: device)
    }
}
