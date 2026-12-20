import Foundation
#if canImport(QuearnAdsCore)
@testable import QuearnAdsCore
#endif

final class FakeTransport: QuearnTransport {
    var answers: [QuearnHTTPAnswer] = []
    var calls = 0
    var lastAgent = ""
    var lastBody = Data()
    func post(_ url: URL, body: Data, userAgent: String) async -> QuearnHTTPAnswer {
        calls += 1; lastAgent = userAgent; lastBody = body
        return answers.isEmpty ? QuearnHTTPAnswer(status: 200, data: Data()) : answers.removeFirst()
    }
}

enum CoreChecks {
    static var failures: [String] = []
    static func check(_ ok: Bool, _ what: String) { if !ok { failures.append(what) } }

    static var adJSON = """
    {"ad":{"id":"a1b2c3","token":"tok","format":"native","size":null,"headline":"Hi","body":"","cta":"Learn more",
    "advertiser":{"name":"Acme","logo":null,"domain":"acme.example"},
    "media":{"url":"https://quearn.com/m.jpg","mime":"image/jpeg","w":600,"h":400,"durationMs":null},
    "poster":null,"click":"https://quearn.com/api/net/v1/click/?t=tok","events":"https://quearn.com/api/net/v1/event/",
    "expiresIn":1800,"viewable":{"area":0.5,"ms":1000},"reward":null,"minGapSec":null,
    "about":"https://quearn.com/advertise/","test":true}}
    """

    static func testDecodesNetworkAd() throws {
        let r = try JSONDecoder().decode(ServeResponse.self, from: Data(adJSON.utf8))
        check(r.ad?.headline == "Hi", "r.ad?.headline == \"Hi\"")
        check(r.ad?.viewable.ms == 1000, "r.ad?.viewable.ms == 1000")
        check(r.ad?.imageURL?.absoluteString == "https://quearn.com/m.jpg", "r.ad?.imageURL?.absoluteString == \"https://quearn.com/m.jpg\"")
        check(r.ad?.reward == nil, "r.ad?.reward == nil")
    }

    static func testUserAgent() {
        let ua = QuearnUserAgent.make(osVersion: OperatingSystemVersion(majorVersion: 17, minorVersion: 5, patchVersion: 0))
        check(ua.contains("QuearnSDK/1.0.0"), "ua.contains(\"QuearnSDK/1.0.0\")")
        check(ua.count > 20, "ua.count > 20")
        check(ua.contains("iPhone OS 17_5"), "ua.contains(\"iPhone OS 17_5\")")
        check(QuearnConfig().userAgent.count > 20, "QuearnConfig().userAgent.count > 20")
    }

    static func testNoFillBacksOffThirtySeconds() async {
        let t = FakeTransport()
        let noFill = QuearnHTTPAnswer(status: 200, data: Data(#"{"ad":null,"reason":"no_fill"}"#.utf8))
        t.answers = [noFill]
        var clock: TimeInterval = 1000
        let cfg = QuearnConfig(); cfg.publisherId = "qpub-1"; cfg.bundle = "com.example.app"
        let l = QuearnLoader(config: cfg, transport: t, defaults: UserDefaults(suiteName: "quearn.test")!, now: { clock })
        let unit = "qpub-1234/5678"
        do { _ = try await l.load(unit: unit, kind: .interstitial); check(false, "expected a throw") } catch { check(error as? QuearnAdError == .noFill, "no_fill thrown") }
        check(t.calls == 1, "t.calls == 1")
        clock += 10
        do { _ = try await l.load(unit: unit, kind: .interstitial); check(false, "expected a throw") } catch { check(error as? QuearnAdError == .noFill, "no_fill thrown") }
        check(t.calls == 1, "t.calls == 1")
        clock += 25
        t.answers = [noFill]
        _ = try? await l.load(unit: unit, kind: .interstitial)
        check(t.calls == 2, "t.calls == 2")
        check(String(data: t.lastBody, encoding: .utf8)!.contains("\"platform\":\"ios\""), "String(data: t.lastBody, encoding: .utf8)!.contains(\"\\\"platform\\\":\\\"ios\\\"\")")
    }

    static func testSlowDownPauses() async {
        let t = FakeTransport()
        t.answers = [QuearnHTTPAnswer(status: 429, data: Data(#"{"ad":null,"reason":"slow_down","retryAfter":20}"#.utf8))]
        var clock: TimeInterval = 0
        let cfg = QuearnConfig()
        let l = QuearnLoader(config: cfg, transport: t, defaults: UserDefaults(suiteName: "quearn.test")!, now: { clock })
        _ = try? await l.load(unit: "qpub-1/2", kind: .banner)
        clock += 5
        do { _ = try await l.load(unit: "qpub-1/2", kind: .banner); check(false, "expected a throw") } catch { check(error as? QuearnAdError == .slowDown, "slow_down thrown") }
        check(t.calls == 1, "t.calls == 1")
    }

    static func testViewabilityAndGap() {
        var v = QuearnViewability(area: 0.5, needMs: 1000)
        check(v.update(fraction: 0.6, at: 0) == .impression, "impression")
        check(v.update(fraction: 0.2, at: 0.6) == QuearnViewability.Fire.none, "break")   // break restarts the clock
        check(v.update(fraction: 0.6, at: 1.0) == QuearnViewability.Fire.none, "restart")
        check(v.update(fraction: 0.6, at: 2.1) == .viewable(ms: 1100), "viewable")
        var clock: TimeInterval = 0
        let g = QuearnFullScreenGap(now: { clock })
        check(g.secondsLeft(minGapSec: nil) == 0, "g.secondsLeft(minGapSec: nil) == 0")
        g.ended(); clock = 30
        check(g.secondsLeft(minGapSec: 90) == 60, "g.secondsLeft(minGapSec: 90) == 60")
        check(g.secondsLeft(minGapSec: 10) == 30, "g.secondsLeft(minGapSec: 10) == 30")
    }

    static func all() async throws {
        failures = []
        try testDecodesNetworkAd(); testUserAgent(); await testNoFillBacksOffThirtySeconds(); await testSlowDownPauses(); testViewabilityAndGap()
    }
}
