import Foundation
import AVFoundation

final class KeepAlive {
    static let shared = KeepAlive()
    private var player: AVAudioPlayer?
    private var started = false

    func start() {
        if started { return }
        do {
            let s = AVAudioSession.sharedInstance()
            try s.setCategory(.playback, options: [.mixWithOthers])
            try s.setActive(true)
            let url = try makeSilentWav()
            let p = try AVAudioPlayer(contentsOf: url)
            p.numberOfLoops = -1
            p.volume = 0
            p.prepareToPlay()
            p.play()
            player = p
            started = true
        } catch {
        }
    }

    private func makeSilentWav() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("cs-silence.wav")
        if FileManager.default.fileExists(atPath: url.path) { return url }
        let sampleRate = 22050
        let numSamples = sampleRate
        let dataSize = numSamples * 2
        var data = Data()
        func le32(_ v: UInt32) { var x = v.littleEndian; withUnsafeBytes(of: &x) { data.append(contentsOf: $0) } }
        func le16(_ v: UInt16) { var x = v.littleEndian; withUnsafeBytes(of: &x) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); le32(UInt32(36 + dataSize)); data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8)); le32(16); le16(1); le16(1)
        le32(UInt32(sampleRate)); le32(UInt32(sampleRate * 2)); le16(2); le16(16)
        data.append(contentsOf: Array("data".utf8)); le32(UInt32(dataSize))
        data.append(Data(count: dataSize))
        try data.write(to: url)
        return url
    }
}
