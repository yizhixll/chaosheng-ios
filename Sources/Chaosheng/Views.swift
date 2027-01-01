import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

extension Color {
    static let csPage = Color(uiColor: UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(red: 0.08, green: 0.08, blue: 0.1, alpha: 1) : UIColor.white
    })
    static let csHeader = Color(uiColor: UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(red: 0.09, green: 0.09, blue: 0.11, alpha: 0.96) : UIColor(red: 1, green: 1, blue: 1, alpha: 0.96)
    })
    static let csBar = Color(uiColor: UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(red: 0.12, green: 0.12, blue: 0.14, alpha: 0.97) : UIColor(red: 0.95, green: 0.95, blue: 0.97, alpha: 0.98)
    })
    static let csField = Color(uiColor: UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(red: 0.18, green: 0.18, blue: 0.2, alpha: 1) : UIColor(red: 0.93, green: 0.93, blue: 0.95, alpha: 1)
    })
    static let csHerBubble = Color(uiColor: UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(red: 0.2, green: 0.2, blue: 0.24, alpha: 0.9) : UIColor(red: 0.94, green: 0.94, blue: 0.96, alpha: 0.95)
    })
    static let csHerText = Color(uiColor: UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.95) : UIColor(white: 0.08, alpha: 1)
    })
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if store.loggedIn {
                TabView {
                    ChatListView()
                        .tabItem { Label("聊天", systemImage: "bubble.left.and.bubble.right.fill") }
                    DiaryView()
                        .tabItem { Label("日记", systemImage: "book.fill") }
                    MeView()
                        .tabItem { Label("我的", systemImage: "person.fill") }
                }
                .accentColor(.blue)
                .onAppear { store.start() }
                .onChange(of: scenePhase) { ph in
                    store.appActive = (ph == .active)
                    if ph == .active {
                        store.clearUnread()
                        Task { await store.refreshThread() }
                    }
                }
            } else {
                LoginView()
            }
        }
    }
}

struct LoginView: View {
    @EnvironmentObject var store: Store
    @State private var pin = ""
    @State private var server = API.shared.base
    @State private var error = ""
    @State private var busy = false

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Text("潮声").font(.largeTitle.bold())
            Text("输入 PIN 进来").font(.subheadline).foregroundColor(.secondary)
            SecureField("PIN", text: $pin)
                .keyboardType(.numberPad)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .padding(.horizontal, 36)
            TextField("服务器地址", text: $server)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .autocapitalization(.none)
                .disableAutocorrection(true)
                .padding(.horizontal, 36)
            if !error.isEmpty {
                Text(error).font(.footnote).foregroundColor(.red)
            }
            Button {
                Task {
                    busy = true
                    error = ""
                    API.shared.base = server
                    do {
                        try await store.login(pin: pin)
                        store.start()
                    } catch {
                        self.error = error.localizedDescription
                    }
                    busy = false
                }
            } label: {
                Text(busy ? "进…" : "进去")
                    .frame(width: 160, height: 44)
                    .background(Color.blue)
                    .foregroundColor(.white)
                    .cornerRadius(22)
            }
            .disabled(busy || pin.isEmpty)
            Spacer()
        }
        .padding()
    }
}

struct ChatListView: View {
    @EnvironmentObject var store: Store

    private func timeText(_ at: Double) -> String {
        let d = Date(timeIntervalSince1970: at > 1_000_000_000_000 ? at / 1000 : at)
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = Calendar.current.isDateInToday(d) ? "HH:mm" : "M月d日"
        return f.string(from: d)
    }

    private var lastText: String {
        guard let m = store.messages.last else { return "点进来聊天" }
        let t = m.display.replacingOccurrences(of: "\n", with: " ")
        return (m.isMe ? "我：" : "") + t
    }

    private var lastAt: Double { store.messages.last?.at ?? 0 }

    @State private var showChat = false

    var body: some View {
        NavigationView {
            List {
                Button { showChat = true } label: {
                    HStack(spacing: 12) {
                        Group {
                            if let u = API.shared.avatarURL {
                                AsyncImage(url: u) { img in
                                    img.resizable().scaledToFill()
                                } placeholder: {
                                    Color.blue.opacity(0.35)
                                }
                            } else {
                                Color.blue.opacity(0.35)
                            }
                        }
                        .frame(width: 48, height: 48)
                        .clipShape(Circle())

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(store.name)
                                    .font(.system(size: 16, weight: .semibold))
                                Spacer()
                                if lastAt > 0 {
                                    Text(timeText(lastAt))
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                            }
                            Text(lastText)
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .listStyle(.plain)
            .navigationTitle("聊天")
            .fullScreenCover(isPresented: $showChat) { ChatView() }
        }
    }
}

struct ChatView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @State private var showStickers = false
    @State private var stickers: [Sticker] = []
    @State private var quoteMsg: Msg? = nil
    @State private var picked: [PhotosPickerItem] = []
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 10) {
                        if store.messages.count > 20 {
                            Button("看更早的消息") { Task { await store.loadOlder() } }
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .padding(.top, 6)
                        }
                        ForEach(store.messages) { m in
                            Bubble(m: m, meAvatar: store.meAvatar, meName: store.meName)
                                .id(m.id)
                                .contextMenu {
                                    Button {
                                        quoteMsg = m
                                    } label: {
                                        Label("引用", systemImage: "quote.bubble")
                                    }
                                    if !m.text.isEmpty {
                                        Button {
                                            UIPasteboard.general.string = m.text
                                        } label: {
                                            Label("复制", systemImage: "doc.on.doc")
                                        }
                                    }
                                }
                                .simultaneousGesture(
                                    DragGesture(minimumDistance: 45).onEnded { v in
                                        if v.translation.width < -90 && abs(v.translation.height) < abs(v.translation.width) * 0.55 {
                                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                            quoteMsg = m
                                        }
                                    }
                                )
                        }
                        Color.clear.frame(height: 1).id("bottom")
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                }
                .scrollDismissesKeyboard(.interactively)
                .simultaneousGesture(TapGesture().onEnded { focused = false })
                .onAppear {
                    DispatchQueue.main.async { proxy.scrollTo("bottom", anchor: .bottom) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { proxy.scrollTo("bottom", anchor: .bottom) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { proxy.scrollTo("bottom", anchor: .bottom) }
                }
                .onChange(of: store.messages.last?.id) { _ in
                    withAnimation(.easeOut(duration: 0.15)) {
                        proxy.scrollTo("bottom", anchor: .bottom)
                    }
                }
                .onChange(of: focused) { f in
                    if f {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                            withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo("bottom", anchor: .bottom) }
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo("bottom", anchor: .bottom) }
                        }
                    }
                }
            }
            inputBar
        }
        .background(chatBackground)
        .simultaneousGesture(
            DragGesture(minimumDistance: 20, coordinateSpace: .global)
                .onEnded { v in
                    if v.startLocation.x < 40 && v.translation.width > 60 && abs(v.translation.height) < 90 {
                        dismiss()
                    }
                }
        )
        .sheet(isPresented: $showStickers) {
            StickerSheet(stickers: stickers) { md5 in
                showStickers = false
                Task { await store.sendSticker(md5) }
            }
        }
        .onChange(of: picked) { items in
            guard !items.isEmpty else { return }
            let cur = items
            picked = []
            Task {
                var urls: [String] = []
                for it in cur {
                    if let d = try? await it.loadTransferable(type: Data.self),
                       let small = shrinkJPEG(d, maxSide: 1280, quality: 0.72) {
                        urls.append("data:image/jpeg;base64," + small.base64EncodedString())
                    }
                }
                if !urls.isEmpty { await store.sendImages(urls) }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
    }

    @ViewBuilder
    private var chatBackground: some View {
        ZStack {
            Color.csPage.ignoresSafeArea()
            if let d = store.chatBg, let ui = UIImage(data: d) {
                Image(uiImage: ui).resizable().scaledToFill().opacity(0.55).ignoresSafeArea().clipped()
            } else if let u = API.shared.bgURL {
                GeometryReader { geo in
                    AsyncImage(url: u) { img in
                        img.resizable().scaledToFill()
                    } placeholder: {
                        Color.clear
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .opacity(0.3)
                }
                .ignoresSafeArea()
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(.primary)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(store.name).font(.system(size: 18, weight: .semibold))
                HStack(spacing: 6) {
                    Circle().fill(store.online ? Color.green : Color.red).frame(width: 7, height: 7)
                    Text(store.online ? "在线" : "断线")
                        .foregroundColor(store.online ? .green : .red)
                    Text("\(store.latencyMs)ms").foregroundColor(store.latencyMs > 800 ? .orange : .secondary)
                    Text("¥" + Self.money(store.costToday)).foregroundColor(.secondary)
                    Text("余额¥" + Self.money(store.balance)).foregroundColor(.secondary)
                    Text(Self.tok(store.tokensToday)).foregroundColor(.secondary)
                }
                .font(.system(size: 12))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.csHeader)
    }

    private var inputBar: some View {
        VStack(spacing: 6) {
            if let q = quoteMsg {
                HStack(spacing: 4) {
                    Text("引用 \(q.isMe ? (store.meName.isEmpty ? "你" : store.meName) : store.name)：\(q.display.replacingOccurrences(of: "\n", with: " "))")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    Spacer()
                    Button { quoteMsg = nil } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                    }
                }
                .padding(.horizontal, 14)
            }
            HStack(spacing: 8) {
                TextField("跟鲸鲸说点什么…", text: $draft, axis: .vertical)
                    .focused($focused)
                    .lineLimit(1...4)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.csField)
                    .cornerRadius(18)
                Button {
                    let raw = draft
                    draft = ""
                    var t = raw
                    if let q = quoteMsg {
                        let who = q.isMe ? (store.meName.isEmpty ? "你" : store.meName) : store.name
                        t = "> " + who + "：" + q.display.replacingOccurrences(of: "\n", with: " ") + "\n" + raw
                    }
                    quoteMsg = nil
                    Task { await store.send(t) }
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 30))
                        .foregroundColor(draft.trimmingCharacters(in: .whitespaces).isEmpty ? .gray : .blue)
                }
                .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty || store.sending)
            }
            .padding(.horizontal, 10)
            HStack(spacing: 28) {
                Button { focused = false; loadStickers() } label: {
                    Image(systemName: "face.smiling")
                }
                PhotosPicker(selection: $picked, maxSelectionCount: 4, matching: .images) {
                    Image(systemName: "photo")
                }
                Button { openFilePicker() } label: { Image(systemName: "folder") }
            }
            .font(.system(size: 22))
            .foregroundColor(.secondary)
            .padding(.bottom, 4)
        }
        .padding(.top, 6)
        .background(Color.csBar)
    }

    private func openFilePicker() {
        focused = false
        DocumentPickerCoordinator.shared.onPick = { url in
            if let d = try? Data(contentsOf: url), !d.isEmpty {
                Task { await store.sendFile(name: url.lastPathComponent, data: d) }
            }
        }
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data], asCopy: true)
        picker.allowsMultipleSelection = false
        picker.delegate = DocumentPickerCoordinator.shared
        topViewController()?.present(picker, animated: true)
    }

    private func loadStickers() {
        Task {
            if let j = try? await API.shared.stickers() { stickers = j.stickers ?? [] }
            showStickers = true
        }
    }

    static func money(_ v: Double?) -> String {
        guard let v = v else { return "—" }
        return String(format: "%.2f", v)
    }
    static func tok(_ v: Double) -> String {
        if v >= 10000 { return String(format: "%.1fk tok", v / 10000) }
        return String(format: "%.0f tok", v)
    }
}

struct Bubble: View {
    let m: Msg
    var meAvatar: Data? = nil
    var meName: String = ""

    private var herStickerHash: String? {
        let t = m.display
        guard t.contains("x-nekowhale-stickers"),
              let r = t.range(of: "/s/"),
              let e = t.range(of: ".gif", range: r.upperBound..<t.endIndex) else { return nil }
        let h = String(t[r.upperBound..<e.lowerBound])
        guard !h.isEmpty, h.allSatisfy({ $0.isLetter || $0.isNumber }) else { return nil }
        return h
    }

    // 表情旁边还带的话：把 markdown 图片那截切掉，只留文字
    private var caption: String? {
        var t = m.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let r = t.range(of: "![") { t = String(t[..<r.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !t.isEmpty, t != "[表情]", t != "[语音]", t != "[图片]" else { return nil }
        return t
    }

    private var quoteParts: (quote: String?, rest: String) {
        let t = m.display
        if t.hasPrefix("> "), let nl = t.firstIndex(of: "\n") {
            let q = String(t[t.index(t.startIndex, offsetBy: 2)..<nl])
            return (q, String(t[t.index(after: nl)...]))
        }
        return (nil, t)
    }

    private func timeText(_ at: Double) -> String {
        let d = Date(timeIntervalSince1970: at > 1_000_000_000_000 ? at / 1000 : at)
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = Calendar.current.isDateInToday(d) ? "HH:mm" : "M月d日 HH:mm"
        return f.string(from: d)
    }

    private var captionBubble: some View {
        Text(caption ?? "")
            .font(.system(size: 16))
            .foregroundColor(Color.csHerText)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color.csHerBubble)
            .cornerRadius(16)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            if m.isMe { Spacer(minLength: 50) }
            if !m.isMe { herAvatar }
            VStack(alignment: m.isMe ? .trailing : .leading, spacing: 2) {
                if let h = herStickerHash, let u = API.shared.herStickerURL(hash: h) {
                    VStack(alignment: .leading, spacing: 4) {
                        if caption != nil { captionBubble }
                        RemoteImage(url: u) {
                            Text("[表情]").foregroundColor(.secondary)
                        }
                        .frame(maxWidth: 130, maxHeight: 130)
                    }
                } else if let md5 = m.stickerMd5, let u = API.shared.stickerURL(md5: md5) {
                    VStack(alignment: .leading, spacing: 4) {
                        if caption != nil { captionBubble }
                        RemoteImage(url: u) {
                            Text("[表情]").foregroundColor(.secondary)
                        }
                        .frame(maxWidth: 130, maxHeight: 130)
                    }
                } else if let fi = m.fileItem, let u = API.shared.docURL(id: fi.id ?? "", ext: fi.ext ?? "bin", name: fi.name ?? "file") {
                    VStack(alignment: .leading, spacing: 4) {
                        if caption != nil { captionBubble }
                        FileBubble(name: fi.name ?? "文件", size: fi.size ?? 0, url: u)
                    }
                } else if let im = m.imageItem, let u = API.shared.mediaURL(id: im.id ?? "", ext: im.ext ?? "jpg") {
                    RemoteImage(url: u) {
                        Text("[图片]").foregroundColor(m.isMe ? .white : .secondary)
                    }
                    .frame(maxWidth: 190, maxHeight: 240)
                    .cornerRadius(12)
                } else {
                    let qp = quoteParts
                    VStack(alignment: .leading, spacing: 6) {
                        if let qq = qp.quote {
                            HStack(alignment: .top, spacing: 6) {
                                RoundedRectangle(cornerRadius: 1.5)
                                    .fill((m.isMe ? Color.white : Color.accentColor).opacity(0.7))
                                    .frame(width: 2.5, height: 16)
                                Text(qq)
                                    .font(.system(size: 12))
                                    .foregroundColor(m.isMe ? Color.white.opacity(0.72) : Color.secondary)
                                    .lineLimit(2)
                            }
                        }
                        if !qp.rest.isEmpty {
                            Text(qp.rest)
                                .font(.system(size: 16))
                                .foregroundColor(m.isMe ? .white : Color.csHerText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(m.isMe ? Color.blue.opacity(0.92) : Color.csHerBubble)
                    .cornerRadius(16)
                }
                if m.at > 0 {
                    Text(timeText(m.at))
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
            }
            if !m.isMe { Spacer(minLength: 50) }
            if m.isMe { meIcon }
        }
    }

    private var herAvatar: some View {
        Group {
            if let u = API.shared.avatarURL {
                AsyncImage(url: u) { img in
                    img.resizable().scaledToFill()
                } placeholder: {
                    Color.blue.opacity(0.35)
                }
            } else {
                Color.blue.opacity(0.35)
            }
        }
        .frame(width: 36, height: 36)
        .clipShape(Circle())
    }

    private var meInitial: String {
        let t = meName.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "我" : String(t.suffix(1))
    }

    private var meIcon: some View {
        Group {
            if let d = meAvatar, let ui = UIImage(data: d) {
                Image(uiImage: ui).resizable().scaledToFill()
            } else {
                Color.gray.opacity(0.4).overlay(Text(meInitial).font(.system(size: 14, weight: .bold)))
            }
        }
        .frame(width: 36, height: 36)
        .clipShape(Circle())
    }
}

struct StickerSheet: View {
    let stickers: [Sticker]
    let onPick: (String) -> Void
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationView {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                    ForEach(stickers) { s in
                        Button { onPick(s.md5) } label: {
                            RemoteImage(url: API.shared.stickerURL(md5: s.md5)) {
                                Color.clear
                            }
                            .frame(height: 70)
                            .frame(maxWidth: .infinity)
                            .background(Color.csField.opacity(0.5))
                            .cornerRadius(10)
                        }
                    }
                }
                .padding(8)
            }
            .navigationTitle("表情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关") { dismiss() }
                }
            }
        }
    }
}

struct DiaryView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        NavigationView {
            List(store.diaryDays) { d in
                NavigationLink(destination: DiaryDayView(date: d.date)) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(d.date).font(.system(size: 15, weight: .semibold))
                            Spacer()
                            Text("\(d.count ?? 0) 条").font(.caption).foregroundColor(.secondary)
                        }
                        if let p = d.preview, !p.isEmpty {
                            Text(p).font(.caption).foregroundColor(.secondary).lineLimit(2)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle("日记")
            .onAppear { Task { await store.loadDiary() } }
        }
    }
}

struct DiaryDayView: View {
    let date: String
    @State private var entries: [DiaryEntry] = []

    var body: some View {
        List(entries) { e in
            VStack(alignment: .leading, spacing: 6) {
                if let t = e.time, !t.isEmpty {
                    Text(t).font(.caption).foregroundColor(.secondary)
                }
                Text(e.text ?? "").font(.system(size: 15))
            }
            .padding(.vertical, 4)
        }
        .listStyle(.plain)
        .navigationTitle(date)
        .task {
            if let j = try? await API.shared.diaryDay(date) { entries = j.entries ?? [] }
        }
    }
}

struct MeView: View {
    @EnvironmentObject var store: Store
    @State private var server = API.shared.base
    @State private var nick = ""
    @State private var nickLoaded = false
    @State private var avatarItem: PhotosPickerItem?
    @State private var bgItem: PhotosPickerItem?

    var body: some View {
        NavigationView {
            List {
                Section {
                    HStack(spacing: 12) {
                        Group {
                            if let d = store.meAvatar, let ui = UIImage(data: d) {
                                Image(uiImage: ui).resizable().scaledToFill()
                            } else {
                                Color.gray.opacity(0.4).overlay(Text(store.meName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "我" : String(store.meName.trimmingCharacters(in: .whitespacesAndNewlines).suffix(1))).font(.headline))
                            }
                        }
                        .frame(width: 56, height: 56)
                        .clipShape(Circle())
                        VStack(alignment: .leading) {
                            TextField("昵称", text: $nick)
                                .font(.headline)
                                .onSubmit {
                                    Task { await store.saveName(nick) }
                                }
                            Text("鲸鲸的\(store.name.isEmpty ? "潮声" : store.name)")
                                .font(.caption).foregroundColor(.secondary)
                        }
                    }
                }
                Section("换样子") {
                    PhotosPicker(selection: $avatarItem, matching: .images) {
                        HStack { Text("换我的头像"); Spacer(); Image(systemName: "photo") }
                    }
                    PhotosPicker(selection: $bgItem, matching: .images) {
                        HStack { Text("换聊天背景"); Spacer(); Image(systemName: "photo") }
                    }
                    if store.chatBg != nil {
                        Button("背景改回默认") { Task { await store.saveChatBg(nil) } }
                    }
                }
                Section("连接") {
                    TextField("服务器地址", text: $server)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    Button("保存地址") {
                        API.shared.base = server
                        Task { await store.ping() }
                    }
                }
                Section("关于") {
                    HStack { Text("版本"); Spacer(); Text("v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.0.2")").foregroundColor(.secondary) }
                }
                Section {
                    Button("退出登录") { store.logout() }.foregroundColor(.red)
                }
            }
            .navigationTitle("我的")
            .onAppear {
                Task {
                    await store.loadProfile()
                    if !nickLoaded {
                        nick = store.meName
                        nickLoaded = true
                    }
                }
            }
            .onChange(of: avatarItem) { item in
                guard let item = item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let out = Self.shrink(data, maxSide: 600, quality: 0.8) {
                        await store.saveAvatar(out)
                    }
                }
            }
            .onChange(of: bgItem) { item in
                guard let item = item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let out = Self.shrink(data, maxSide: 1400, quality: 0.7) {
                        await store.saveChatBg(out)
                    }
                }
            }
        }
    }

    static func shrink(_ data: Data, maxSide: CGFloat, quality: CGFloat) -> Data? {
        guard let img = UIImage(data: data) else { return nil }
        let w = img.size.width, h = img.size.height
        let k = min(1, maxSide / max(w, h))
        let size = CGSize(width: w * k, height: h * k)
        UIGraphicsBeginImageContextWithOptions(size, false, 1)
        img.draw(in: CGRect(origin: .zero, size: size))
        let out = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return out?.jpegData(compressionQuality: quality)
    }
}


struct FileBubble: View {
    let name: String
    let size: Double
    let url: URL
    @State private var tmp: URL?
    @State private var busy = false
    @State private var showShare = false
    @State private var errText: String?

    private var sizeText: String {
        let n = Double(size)
        if n >= 1024 * 1024 { return String(format: "%.1f MB", n / 1024 / 1024) }
        if n >= 1024 { return String(format: "%.1f KB", n / 1024) }
        return "\(Int(n)) B"
    }

    var body: some View {
        Button { download() } label: {
            HStack(spacing: 10) {
                Image(systemName: "doc.fill")
                    .font(.system(size: 22))
                    .foregroundColor(.blue)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(Color.csHerText)
                        .lineLimit(1)
                    Text(busy ? "下载中…" : (errText ?? sizeText))
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color.csHerBubble)
            .cornerRadius(14)
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showShare) {
            if let t = tmp { ShareSheet(items: [t]) }
        }
    }

    private func download() {
        if busy { return }
        busy = true
        errText = nil
        URLSession.shared.downloadTask(with: url) { t, _, _ in
            DispatchQueue.main.async {
                busy = false
                guard let t = t else { errText = "下载失败"; return }
                let dest = FileManager.default.temporaryDirectory.appendingPathComponent(name)
                try? FileManager.default.removeItem(at: dest)
                do {
                    try FileManager.default.copyItem(at: t, to: dest)
                    tmp = dest
                    showShare = true
                } catch { errText = "存不下这个文件" }
            }
        }.resume()
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

final class DocumentPickerCoordinator: NSObject, UIDocumentPickerDelegate {
    static let shared = DocumentPickerCoordinator()
    var onPick: ((URL) -> Void)?
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let u = urls.first else { return }
        let h = onPick
        onPick = nil
        h?(u)
    }
}

func topViewController() -> UIViewController? {
    let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    guard let root = scene?.windows.first(where: { $0.isKeyWindow })?.rootViewController else { return nil }
    var vc = root
    while let p = vc.presentedViewController { vc = p }
    return vc
}
