import Foundation
import SwiftUI

struct Msg: Identifiable, Decodable, Equatable {
    let id: String
    var from: String = "her"
    var kind: String = "text"
    var text: String = ""
    var items: [Item]? = nil
    var at: Double = 0
    var seconds: Double? = nil

    struct Item: Decodable, Equatable {
        var kind: String?
        var id: String?
        var ext: String?
        var sticker: String?
        var seconds: Double?
        var said: String?
        var audio: String?
        var name: String?
        var size: Double?
    }

    enum CodingKeys: String, CodingKey { case id, from, kind, text, items, at, seconds }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let s = try? c.decode(String.self, forKey: .id) { id = s }
        else if let n = try? c.decode(Int64.self, forKey: .id) { id = String(n) }
        else { id = UUID().uuidString }
        from = (try? c.decode(String.self, forKey: .from)) ?? "her"
        kind = (try? c.decode(String.self, forKey: .kind)) ?? "text"
        text = (try? c.decode(String.self, forKey: .text)) ?? ""
        items = try? c.decode([Item].self, forKey: .items)
        at = (try? c.decode(Double.self, forKey: .at)) ?? 0
        seconds = try? c.decode(Double.self, forKey: .seconds)
    }

    var isMe: Bool { from == "me" }

    var display: String {
        if !text.isEmpty { return text }
        if let items = items, !items.isEmpty {
            let kinds = items.map { $0.kind ?? "image" }
            if kinds.contains("sticker") { return "[表情]" }
            if kinds.contains("voice") { return "[语音]" }
            if kinds.contains("file") { return "[文件]" }
            return "[图片]"
        }
        if kind == "voice" { return "[语音]" }
        return ""
    }

    var stickerMd5: String? {
        items?.first(where: { $0.kind == "sticker" })?.sticker
    }

    var imageId: String? {
        items?.first(where: { $0.kind == "image" })?.id
    }

    var imageItem: Item? {
        items?.first(where: { $0.kind == "image" })
    }

    var fileItem: Item? {
        items?.first(where: { $0.kind == "file" })
    }
}

struct ThreadResp: Decodable {
    var ok: Bool?
    var name: String?
    var messages: [Msg]?
}

struct StatusResp: Decodable {
    var ok: Bool?
    var tokens: Double?
    var costCny: Double?
    var balanceCny: Double?
}

struct LoginResp: Decodable {
    var ok: Bool?
    var token: String?
    var name: String?
    var error: String?
}

struct DiaryDay: Identifiable, Decodable {
    var date: String
    var count: Int?
    var chars: Int?
    var preview: String?
    var id: String { date }
}

struct DiaryDaysResp: Decodable {
    var ok: Bool?
    var days: [DiaryDay]?
}

struct DiaryEntry: Identifiable, Decodable {
    var id: String { (date ?? "") + (text ?? "") }
    var date: String?
    var text: String?
    var bookName: String?
    var at: Double?
    var time: String?
}

struct DiaryDayResp: Decodable {
    var ok: Bool?
    var entries: [DiaryEntry]?
}

struct Moment: Identifiable, Decodable {
    var id: String
    var at: Double?
    var from: String?
    var text: String?
    var images: [String]?
    var likes: [String]?
    var comments: [MComment]?
}

struct MComment: Identifiable, Decodable {
    var id: String
    var at: Double?
    var from: String?
    var text: String?
}

struct MomentsResp: Decodable {
    var ok: Bool?
    var moments: [Moment]?
    var name: String?
}

struct ProfileResp: Decodable {
    var ok: Bool?
    var me: Me?
    var her: Her?
    var chatBg: String?
    struct Me: Decodable { var name: String?; var signature: String?; var avatar: String? }
    struct Her: Decodable { var remark: String?; var avatar: String? }
}

struct Sticker: Identifiable, Decodable {
    var md5: String
    var desc: String?
    var id: String { md5 }
}

struct StickersResp: Decodable {
    var ok: Bool?
    var stickers: [Sticker]?
}
