import Foundation
import SwiftUI
import UserNotifications

@MainActor
final class Store: ObservableObject {
    let api = API.shared

    @Published var loggedIn: Bool = !API.shared.token.isEmpty
    @Published var name: String = "鲸鲸"
    @Published var messages: [Msg] = []
    @Published var online: Bool = false
    @Published var latencyMs: Int = 0
    @Published var tokensToday: Double = 0
    @Published var costToday: Double? = nil
    @Published var balance: Double? = nil

    @Published var diaryDays: [DiaryDay] = []
    @Published var moments: [Moment] = []
    @Published var meName: String = UserDefaults.standard.string(forKey: "cs_me_name") ?? ""
    @Published var herRemark: String = ""
    @Published var meAvatar: Data? = UserDefaults.standard.data(forKey: "cs_me_avatar")
    @Published var chatBg: Data? = nil

    @Published var sending: Bool = false

    private var streamTask: Task<Void, Never>?
    private var statTimer: Timer?
    private var lastId: String = ""
    private var seen = Set<String>()
    var unread: Int = 0
    var appActive: Bool = true
    private var notified = false

    func logout() {
        streamTask?.cancel()
        statTimer?.invalidate()
        api.token = ""
        loggedIn = false
        messages = []
        seen = []
        lastId = ""
    }

    func login(pin: String) async throws {
        let r = try await api.login(pin: pin)
        guard r.ok == true, let t = r.token else {
            throw NSError(domain: "cs", code: 401, userInfo: [NSLocalizedDescriptionKey: r.error ?? "PIN 不对"])
        }
        api.token = t
        if let n = r.name, !n.isEmpty { name = n }
        loggedIn = true
    }

    func setupNotifications() {
        guard !notified else { return }
        notified = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { _, _ in }
    }

    func clearUnread() {
        unread = 0
        UNUserNotificationCenter.current().setBadgeCount(0) { _ in }
    }

    private func notifyHer(_ m: Msg) {
        let text = m.stickerMd5 != nil ? "[表情]" : m.display
        guard !text.isEmpty else { return }
        unread += 1
        let c = UNMutableNotificationContent()
        c.title = name
        c.body = String(text.prefix(60))
        c.badge = NSNumber(value: unread)
        // 不设 sound，静音
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil)
        UNUserNotificationCenter.current().add(req, withCompletionHandler: nil)
    }

    func start() {
        guard loggedIn else { return }
        setupNotifications()
        Task { await loadAll() }
        startStats()
        startStream()
    }

    func loadAll() async {
        do {
            let j = try await api.thread()
            if let n = j.name, !n.isEmpty { name = n }
            let msgs = j.messages ?? []
            merge(msgs, reset: true)
            if let last = msgs.last { lastId = last.id }
        } catch { online = false }
        await ping()
        await loadProfile()
    }

    private func merge(_ list: [Msg], reset: Bool = false) {
        if reset {
            messages = list
            seen = Set(list.map { $0.id })
            return
        }
        var added = false
        for m in list where !seen.contains(m.id) {
            seen.insert(m.id)
            messages.append(m)
            added = true
            if m.id > lastId { lastId = m.id }
            if !m.isMe && !appActive { notifyHer(m) }
        }
        if added && messages.count > 400 {
            messages = Array(messages.suffix(400))
        }
        if let last = list.last { lastId = last.id }
    }

    func refreshThread() async {
        do {
            let j = try await api.thread()
            if let n = j.name, !n.isEmpty { name = n }
            merge(j.messages ?? [])
        } catch { online = false }
    }

    func send(_ text: String) async {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !sending else { return }
        sending = true
        let tmp = Msg.preview(text: t)
        messages.append(tmp)
        seen.insert(tmp.id)
        do {
            try await api.say(t)
            messages.removeAll { $0.id == tmp.id }
            seen.remove(tmp.id)
            let j = try await api.thread()
            merge(j.messages ?? [])
        } catch {
            messages.removeAll { $0.id == tmp.id }
        }
        sending = false
    }

    func sendSticker(_ md5: String) async {
        let tmp = Msg.stickerPreview(md5)
        messages.append(tmp)
        seen.insert(tmp.id)
        do {
            try await api.saySticker(md5)
            messages.removeAll { $0.id == tmp.id }
            seen.remove(tmp.id)
            let j = try await api.thread()
            merge(j.messages ?? [])
        } catch {
            messages.removeAll { $0.id == tmp.id }
        }
    }

    func sendImages(_ dataURLs: [String]) async {
        guard !dataURLs.isEmpty else { return }
        sending = true
        do {
            try await api.sayImages(dataURLs)
            let j = try await api.thread()
            merge(j.messages ?? [])
        } catch {}
        sending = false
    }

    func sendFile(name: String, data: Data) async {
        let tmp = Msg(text: "[文件] " + name, from: "me")
        messages.append(tmp)
        seen.insert(tmp.id)
        sending = true
        do {
            try await api.upload(name: name, data: data)
            messages.removeAll { $0.id == tmp.id }
            seen.remove(tmp.id)
            let j = try await api.thread()
            merge(j.messages ?? [])
        } catch {
            messages.removeAll { $0.id == tmp.id }
            seen.remove(tmp.id)
        }
        sending = false
    }

    func loadOlder() async {
        guard let first = messages.first else { return }
        do {
            let j = try await api.history(before: first.id)
            let older = (j.messages ?? []).filter { !seen.contains($0.id) }
            if !older.isEmpty {
                messages = older + messages
                older.forEach { seen.insert($0.id) }
            }
        } catch {}
    }

    // MARK: stats

    private func startStats() {
        statTimer?.invalidate()
        let t = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            Task { await self?.ping() }
        }
        statTimer = t
    }

    func ping() async {
        let t0 = Date()
        do {
            let s = try await api.status()
            latencyMs = Int(Date().timeIntervalSince(t0) * 1000)
            if let tk = s.tokens { tokensToday = tk }
            costToday = s.costCny
            balance = s.balanceCny
            online = true
        } catch {
            online = false
        }
    }

    // MARK: SSE

    private func startStream() {
        streamTask?.cancel()
        streamTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.runStream()
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    private func runStream() async {
        guard let u = api.streamURL(since: lastId) else { return }
        var req = URLRequest(url: u)
        req.timeoutInterval = 3600
        req.cachePolicy = .reloadIgnoringLocalCacheData
        do {
            let (bytes, resp) = try await URLSession.shared.bytes(for: req)
            guard let h = resp as? HTTPURLResponse, h.statusCode == 200 else { return }
            online = true
            var eventName = ""
            for try await line in bytes.lines {
                if line.hasPrefix("event:") {
                    eventName = line.replacingOccurrences(of: "event:", with: "").trimmingCharacters(in: .whitespaces)
                } else if line.hasPrefix("data:") {
                    let payload = line.replacingOccurrences(of: "data:", with: "").trimmingCharacters(in: .whitespaces)
                    if eventName == "messages", let data = payload.data(using: .utf8),
                       let j = try? JSONDecoder().decode([String: [Msg]].self, from: data),
                       let list = j["messages"] {
                        merge(list)
                    }
                }
            }
        } catch {
            // 断了等下轮重连
        }
        online = false
        await ping()
    }

    // MARK: diary / moments / profile

    func loadDiary() async {
        if let j = try? await api.diaryDays() { diaryDays = j.days ?? [] }
    }

    func loadMoments() async {
        if let j = try? await api.moments() {
            moments = j.moments ?? []
            if meName.isEmpty, let n = j.name { meName = n }
        }
    }

    func loadProfile() async {
        if let p = try? await api.profile() {
            if let n = p.me?.name {
                meName = n
                UserDefaults.standard.set(n, forKey: "cs_me_name")
            }
            if let r = p.her?.remark, !r.isEmpty { name = r }
            if let av = p.me?.avatar, let d = decodeDataURL(av) {
                meAvatar = d
                UserDefaults.standard.set(d, forKey: "cs_me_avatar")
            }
            if let bg = p.chatBg, let d = decodeDataURL(bg) { chatBg = d }
        }
    }

    func decodeDataURL(_ s: String) -> Data? {
        guard let r = s.range(of: "base64,") else { return nil }
        return Data(base64Encoded: String(s[r.upperBound...]))
    }

    func saveName(_ n: String) async {
        let t = n.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        try? await api.saveProfile(["meName": t])
        meName = t
    }

    func saveAvatar(_ data: Data) async {
        let b64 = "data:image/jpeg;base64," + data.base64EncodedString()
        try? await api.saveProfile(["meAvatar": b64])
        meAvatar = data
        UserDefaults.standard.set(data, forKey: "cs_me_avatar")
    }

    func saveChatBg(_ data: Data?) async {
        if let d = data {
            let b64 = "data:image/jpeg;base64," + d.base64EncodedString()
            try? await api.saveProfile(["chatBg": b64])
            chatBg = d
        } else {
            try? await api.saveProfile(["chatBg": ""])
            chatBg = nil
        }
    }
}

extension Msg {
    static func preview(text: String) -> Msg {
        var m = Msg(text: text, from: "me")
        return m
    }
    static func stickerPreview(_ md5: String) -> Msg {
        var m = Msg(text: "", from: "me")
        m.items = [Msg.Item(kind: "sticker", sticker: md5)]
        return m
    }
    init(text: String, from: String) {
        self.id = "tmp-\(UUID().uuidString)"
        self.from = from
        self.kind = "text"
        self.text = text
        self.at = Date().timeIntervalSince1970 * 1000
    }
}
