import SwiftUI
import AVFoundation

@MainActor final class Voice: ObservableObject {
    @Published var recording = false
    private var rec: AVAudioRecorder?
    private var player: AVPlayer?
    private let file = URL.temporaryDirectory.appending(path: "voice.m4a")

    func start() async {
        guard await AVAudioApplication.requestRecordPermission() else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playAndRecord, options: .defaultToSpeaker)
        try? AVAudioSession.sharedInstance().setActive(true)
        rec = try? AVAudioRecorder(url: file, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1])
        recording = rec?.record() ?? false
    }
    func stop() -> (Data, Int)? {
        let seconds = Int(rec?.currentTime ?? 0)
        rec?.stop(); rec = nil; recording = false
        defer { try? FileManager.default.removeItem(at: file) }
        return (try? Data(contentsOf: file)).map { ($0, max(1, seconds)) }
    }
    func play(_ url: URL) {
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        player = AVPlayer(url: url); player?.play()
    }
}
