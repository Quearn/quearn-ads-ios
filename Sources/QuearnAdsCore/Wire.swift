import Foundation

/// One ad as the serve endpoint sends it (publisher network contract v1, section 5).
public struct NetworkAd: Codable, Equatable {
    public struct Size: Codable, Equatable { public let w: Int; public let h: Int }
    public struct Advertiser: Codable, Equatable {
        public let name: String
        public let logo: String?
        public let domain: String
    }
    public struct Media: Codable, Equatable {
        public let url: String
        public let mime: String
        public let w: Int?
        public let h: Int?
        public let durationMs: Int?
    }
    public struct Viewable: Codable, Equatable { public let area: Double; public let ms: Int }
    public struct Reward: Codable, Equatable {
        public let seconds: Int
        public let label: String
        public let amount: Int
    }

    public let id: String
    public let token: String
    public let format: String
    public let size: Size?
    public let headline: String
    public let body: String
    public let cta: String
    public let advertiser: Advertiser
    public let media: Media?
    public let poster: String?
    public let click: String
    public let events: String
    public let expiresIn: Int
    public let viewable: Viewable
    public let reward: Reward?
    public let minGapSec: Int?
    public let about: String
    public let test: Bool

    public var isVideo: Bool { media?.mime.hasPrefix("video/") == true }
    /// The still picture: the media itself, or a video's poster.
    public var imageURL: URL? {
        let s = isVideo ? poster : media?.url
        return s.flatMap { QuearnWire.webURL($0) }
    }
    public var videoURL: URL? { isVideo ? media.flatMap { QuearnWire.webURL($0.url) } : nil }
}

public struct ServeResponse: Decodable {
    public let ad: NetworkAd?
    public let reason: String?
    public let retryAfter: Int?
}

/// The reward a rewarded ad grants.
public struct QuearnReward: Equatable {
    public let amount: Int
    public let label: String
    public init(amount: Int, label: String) { self.amount = amount; self.label = label }
}

/// Reason codes. Server codes pass through unchanged (no_fill, property_pending, …).
public struct QuearnAdError: Error, Equatable, CustomStringConvertible {
    public let code: String
    public init(_ code: String) { self.code = code }
    public var description: String { "QuearnAdError(\(code))" }

    public static let noFill = QuearnAdError("no_fill")
    public static let slowDown = QuearnAdError("slow_down")
    public static let notStarted = QuearnAdError("not_started")
    public static let invalidUnit = QuearnAdError("invalid_unit")
    public static let consentDeclined = QuearnAdError("consent_declined")
    public static let wrongFormat = QuearnAdError("wrong_format")
    public static let network = QuearnAdError("network_error")
    public static let badResponse = QuearnAdError("bad_response")
    public static let alreadyShowing = QuearnAdError("already_showing")
    public static let tooSoon = QuearnAdError("too_soon")
    public static let expired = QuearnAdError("expired")
    public static let noViewController = QuearnAdError("no_view_controller")
}

public enum QuearnWire {
    public static let sdkName = "ios-1.0.0"
    public static let sdkVersion = "1.0.0"
    public static let defaultBase = "https://quearn.com"
    public static let defaultAbout = "https://quearn.com/advertise/"

    /// Only http(s) addresses are ever opened or loaded.
    public static func webURL(_ s: String) -> URL? {
        guard let u = URL(string: s), let scheme = u.scheme?.lowercased(), scheme == "https" || scheme == "http" else { return nil }
        return u
    }

    /// `^qpub-\d+/\d+$` is how unit ids look; be lenient about digits but strict about the shape.
    public static func isUnit(_ s: String) -> Bool {
        let parts = s.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0].hasPrefix("qpub-"), parts[0].count > 5 else { return false }
        return parts[1].count > 0 && parts[1].allSatisfy { $0.isNumber }
    }
}

/// Banner sizes (points). They match the sizes a banner unit can have in the publisher account.
public struct QuearnAdSize: Equatable {
    public let width: Int
    public let height: Int
    /// Nil for adaptive banners, which send their own width and height instead.
    public let wire: String?
    private init(_ w: Int, _ h: Int, wire: Bool = true) { width = w; height = h; self.wire = wire ? "\(w)x\(h)" : nil }

    public static let banner320x50 = QuearnAdSize(320, 50)
    public static let largeBanner320x100 = QuearnAdSize(320, 100)
    public static let mediumRectangle300x250 = QuearnAdSize(300, 250)
    public static let leaderboard728x90 = QuearnAdSize(728, 90)
    public static let halfPage300x600 = QuearnAdSize(300, 600)
    public static let billboard970x250 = QuearnAdSize(970, 250)
    /// The full width of the container, 50 to 90 points high.
    public static let adaptive = QuearnAdSize(0, 0, wire: false)
}
