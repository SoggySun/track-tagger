import AVFoundation
import Observation

@MainActor @Observable
final class Player: NSObject, AVAudioPlayerDelegate {
    private(set) var track: Track?
    private(set) var isPlaying = false
    @ObservationIgnored private var audio: AVAudioPlayer?

    var time: Double {
        get { audio?.currentTime ?? 0 }
        set { audio?.currentTime = newValue }
    }

    func toggle(_ wanted: Track) {
        if track === wanted, let audio {
            if isPlaying { audio.pause() } else { audio.play() }
            isPlaying.toggle()
            return
        }
        stop()
        guard let audio = try? AVAudioPlayer(contentsOf: wanted.url), audio.play() else {
            Library.shared.message = "macOS can’t play “\(wanted.url.lastPathComponent)”. You can still edit its details."
            return
        }
        audio.delegate = self
        (self.audio, track, isPlaying) = (audio, wanted, true)
    }

    func stop() {
        audio?.stop()
        (audio, track, isPlaying) = (nil, nil, false)
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully: Bool) {
        Task { @MainActor in self.stop() }
    }
}
