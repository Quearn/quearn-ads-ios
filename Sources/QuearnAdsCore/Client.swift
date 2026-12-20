import Foundation

public struct QuearnHTTPAnswer {
    public let status: Int
    public let data: Data
    public let retryAfter: Int
    public let failure: String?
    public init(status: Int, data: Data, retryAfter: Int = 0, failure: String? = nil) {
        self.status = status; self.data = data; self.retryAfter = retryAfter; self.failure = failure
    }
    public func json() -> [String: Any]? { (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] }
}

/// Where requests go. Tests replace it; the real one is URLSession.
public protocol QuearnTransport {
    func post(_ url: URL, body: Data, userAgent: String) async -> QuearnHTTPAnswer
}

public struct QuearnURLSessionTransport: QuearnTransport {
    private let session: URLSession
    public init(session: URLSession? = nil) {
        if let s = session { self.session = s; return }
        let c = URLSessionConfiguration.ephemeral   // no cookies, no shared cache
        c.httpCookieStorage = nil
        c.httpShouldSetCookies = false
        c.timeoutIntervalForRequest = 12
        c.urlCache = nil
        self.session = URLSession(configuration: c)
    }

    public func post(_ url: URL, body: Data, userAgent: String) async -> QuearnHTTPAnswer {
        var r = URLRequest(url: url)
        r.httpMethod = "POST"
        r.httpBody = body
        r.setValue("text/plain;charset=UTF-8", forHTTPHeaderField: "Content-Type")
        r.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        r.setValue(Locale.preferredLanguages.first ?? "en", forHTTPHeaderField: "Accept-Language")
        return await withCheckedContinuation { (k: CheckedContinuation<QuearnHTTPAnswer, Never>) in
            session.dataTask(with: r) { data, resp, err in
                if err != nil || !(resp is HTTPURLResponse) {
                    k.resume(returning: QuearnHTTPAnswer(status: 0, data: Data(), failure: QuearnAdError.network.code))
                    return
                }
                let h = resp as! HTTPURLResponse
                let ra = Int(h.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 0
                k.resume(returning: QuearnHTTPAnswer(status: h.statusCode, data: data ?? Data(), retryAfter: ra))
            }.resume()
        }
    }
}
