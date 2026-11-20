import AudioToolbox
import Foundation

enum TapSound {
    private static var soundID: SystemSoundID = 0

    static func prepare() {
        guard soundID == 0,
              let url = Bundle.main.url(forResource: "tap", withExtension: "wav") else { return }
        AudioServicesCreateSystemSoundID(url as CFURL, &soundID)
    }

    static func play() {
        prepare()
        guard soundID != 0 else { return }
        AudioServicesPlaySystemSound(soundID)
    }
}
