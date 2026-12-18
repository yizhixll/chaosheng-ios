import Foundation

final class API {
    static let shared = API()

    var base: String {
        get { UserDefaults.standard.string(forKey: "cs_base") ?? "http://100.78.160.0:3100" }
        set { UserDefaults.standard.set(newValue, forKey: "cs_base") }
    }

    var token: String {
        get { UserDefaults.standard.string(forKey: "cs_token") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "cs_token") }
    }

    var bot: String {
        get { UserDefaults.standard.string(forKey: "cs_bot") ?? "default" }
        set { UserDefaults.standard.set(newValue, forKey: "cs_bot") }
    }

    var baseURL: URL? {
        var b = base.trimmingCharacters(in: .whitespacesAndNewlines)
        while b.hasSuffix("/") { b.removeLast() }
        if !b.hasPrefix("http") { b = "http://" + b }
        return URL(string: b)
    }

    private func get<T: Decodable>(_ path: String, _ type: T.Type) async throws -> T {
        guard let u = URL(string: path, relativeTo: baseURL) else { throw URLError(.badURL) }
        var req = URLRequest(url: u)
        req.timeoutInterval = 15
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let h = resp as? HTTPURLResponse, h.statusCode >= 400 {
            throw NSError(domain: "cs", code: h.statusCode, userInfo: [NSLocalizedDescriptionKey: "服务器 \(h.statusCode)"])
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func post<T: Decodable>(_ path: String, _ body: [String: Any], _ type: T.Type) async throws -> T {
        guard let u = URL(string: path, relativeTo: baseURL) else { throw URLError(.badURL) }
        var req = URLRequest(url: u)
        req.httpMethod = "POST"
        req.timeoutInterval = 20
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let h = resp as? HTTPURLResponse, h.statusCode >= 400 {
            let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            let msg = (j?["error"] as? String) ?? "服务器 \(h.statusCode)"
            throw NSError(domain: "cs", code: h.statusCode, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    func login(pin: String) async throws -> LoginResp {
        try await post("/api/app/login", ["pin": pin], LoginResp.self)
    }

    func thread() async throws -> ThreadResp {
        try await get("/api/app/thread?token=\(token)&bot=\(bot)", ThreadResp.self)
    }

    func history(before: String) async throws -> ThreadResp {
        try await get("/api/app/history?token=\(token)&bot=\(bot)&before=\(before)&limit=40", ThreadResp.self)
    }

    func say(_ text: String) async throws {
        let r: [String: Bool] = try await post("/api/app/say", ["token": token, "bot": bot, "text": text], [String: Bool].self)
        _ = r
    }

    func saySticker(_ md5: String) async throws {
        let _: [String: Bool] = try await post("/api/app/say", ["token": token, "bot": bot, "sticker": md5], [String: Bool].self)
    }

    func sayImages(_ dataURLs: [String]) async throws {
        let _: [String: Bool] = try await post("/api/app/say", ["token": token, "bot": bot, "images": dataURLs], [String: Bool].self)
    }

    func upload(name: String, data: Data) async throws {
        let _: [String: Bool] = try await post("/api/app/upload", ["token": token, "bot": bot, "name": name, "data": data.base64EncodedString()], [String: Bool].self)
    }

    func status() async throws -> StatusResp {
        try await get("/api/app/status?token=\(token)&bot=\(bot)", StatusResp.self)
    }

    func diaryDays() async throws -> DiaryDaysResp {
        try await get("/api/app/diary?token=\(token)", DiaryDaysResp.self)
    }

    func diaryDay(_ date: String) async throws -> DiaryDayResp {
        try await get("/api/app/diary/day?token=\(token)&date=\(date)", DiaryDayResp.self)
    }

    func moments() async throws -> MomentsResp {
        try await get("/api/app/moments?token=\(token)", MomentsResp.self)
    }

    func profile() async throws -> ProfileResp {
        try await get("/api/app/profile?token=\(token)", ProfileResp.self)
    }

    func stickers() async throws -> StickersResp {
        try await get("/api/app/stickers?token=\(token)", StickersResp.self)
    }

    func saveProfile(_ fields: [String: Any]) async throws {
        guard let u = URL(string: "/api/app/profile", relativeTo: baseURL) else { throw URLError(.badURL) }
        var body = fields
        body["token"] = token
        var req = URLRequest(url: u)
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let h = resp as? HTTPURLResponse, h.statusCode >= 400 {
            let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            let msg = (j?["error"] as? String) ?? "服务器 \(h.statusCode)"
            throw NSError(domain: "cs", code: h.statusCode, userInfo: [NSLocalizedDescriptionKey: msg])
        }
    }

    var avatarURL: URL? { URL(string: "/her-avatar.png", relativeTo: baseURL) }
    var bgURL: URL? { URL(string: "/theme-bg.jpg", relativeTo: baseURL) }

    func mediaURL(id: String, ext: String) -> URL? {
        URL(string: "/api/app/media?id=\(id)&ext=\(ext)&token=\(token)", relativeTo: baseURL)
    }

    func stickerURL(md5: String) -> URL? {
        URL(string: "/api/app/sticker?md5=\(md5)&token=\(token)", relativeTo: baseURL)
    }

    func herStickerURL(hash: String) -> URL? {
        URL(string: "/api/app/her-sticker?hash=\(hash)&token=\(token)", relativeTo: baseURL)
    }

    func docURL(id: String, ext: String, name: String) -> URL? {
        let n = name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "file"
        return URL(string: "/api/app/doc?id=\(id)&ext=\(ext)&name=\(n)&token=\(token)", relativeTo: baseURL)
    }

    var streamURL: URL? {
        streamURL(since: "")
    }

    func streamURL(since: String) -> URL? {
        var path = "/api/app/stream?token=\(token)&bot=\(bot)"
        if !since.isEmpty { path += "&since=\(since.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")" }
        return URL(string: path, relativeTo: baseURL)
    }
}
