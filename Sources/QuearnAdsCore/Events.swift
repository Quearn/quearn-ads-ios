import Foundation

/// Events after a serve (POST to the ad's `events` address): impression (drawn), viewable (what advertisers pay
/// for), reward (the answer says whether to grant) and click (the answer names the advertiser's page).
public final class QuearnEvents {
    public static let shared = QuearnEvents()
    private let config: QuearnConfig
    private let transport: QuearnTransport

    public init(config: QuearnConfig = .shared, transport: QuearnTransport = QuearnURLSessionTransport()) {
        self.config = config; self.transport = transport
    }

    func body(token: String, type: String, ms: Int) -> Data {
        var o: [String: Any] = ["token": token, "type": type]
        if ms > 0 { o["ms"] = ms }
        return (try? JSONSerialization.data(withJSONObject: o)) ?? Data()
    }

    @discardableResult
    private func send(_ ad: NetworkAd, _ type: String, ms: Int = 0, retry: Bool) async -> [String: Any]? {
        guard let url = QuearnWire.webURL(ad.events) else { return nil }
        let data = body(token: ad.token, type: type, ms: ms)
        var a = await transport.post(url, body: data, userAgent: config.userAgent)
        if retry && a.failure != nil {
            try? await Task.sleep(nanoseconds: 3_000_000_000)   // a phone moving between networks drops the odd request
            a = await transport.post(url, body: data, userAgent: config.userAgent)
        }
        return a.failure == nil && (200..<300).contains(a.status) ? a.json() : nil
    }

    public func impression(_ ad: NetworkAd) { Task { await self.send(ad, "impression", retry: true) } }
    public func viewable(_ ad: NetworkAd, ms: Int) { Task { await self.send(ad, "viewable", ms: ms, retry: true) } }

    /// True only when the answer says `rewarded: true`. A server that cannot be reached grants nothing.
    public func reward(_ ad: NetworkAd, playedMs: Int) async -> Bool {
        let j = await send(ad, "reward", ms: playedMs, retry: false)
        return j?["rewarded"] as? Bool == true
    }

    /// The advertiser's page from a `click` event, or the GET click link when the event did not answer.
    public func clickTarget(_ ad: NetworkAd, fallbackAfter: TimeInterval = 2.5) async -> URL? {
        let fallback = QuearnWire.webURL(ad.click)
        let answered: URL? = await withTaskGroup(of: URL?.self) { group in
            group.addTask {
                let j = await self.send(ad, "click", retry: false)
                return (j?["url"] as? String).flatMap { QuearnWire.webURL($0) }
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(fallbackAfter * 1_000_000_000))
                return nil
            }
            // First task to finish with a URL wins; the timer finishing first means the fallback link.
            for await r in group {
                if let u = r { group.cancelAll(); return u }
                group.cancelAll()
                return nil
            }
            return nil
        }
        return answered ?? fallback
    }
}
