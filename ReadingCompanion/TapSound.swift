import AVFoundation
import Foundation

enum TapSound {
    private static var player: AVAudioPlayer?

    static func prepare() {
        guard player == nil,
              let url = Bundle.main.url(forResource: "tap", withExtension: "wav") else { return }
        player = try? AVAudioPlayer(contentsOf: url)
        player?.volume = 1.0
        player?.prepareToPlay()
    }

    static func play() {
        prepare()
        guard let player else { return }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            player.currentTime = 0
            player.play()
        } catch {
            print("TapSound: failed \(error)")
        }
    }
}
