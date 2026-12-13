import Cocoa

/// Short, preloaded macOS system sounds for Touch Bar taps.
/// Kept separate from haptics so either feedback channel can be used on its own.
final class ClickSound {
    static let shared = ClickSound()
    static let availableNames = ["Tink", "Pop", "Purr", "Glass", "Ping", "Submarine"]

    private var cache: [String: NSSound] = [:]

    private init() {
        for name in ClickSound.availableNames {
            cache[name] = sound(named: name)
        }
    }

    private func sound(named name: String) -> NSSound? {
        guard ClickSound.availableNames.contains(name) else { return nil }
        return NSSound(contentsOfFile: "/System/Library/Sounds/\(name).aiff", byReference: true)
    }

    func play() {
        guard AppSettings.clickSoundState else { return }
        let name = AppSettings.clickSoundName
        guard let sound = cache[name] ?? sound(named: name) else { return }
        cache[name] = sound
        sound.volume = Float(min(1, max(0, AppSettings.clickSoundVolume)))
        if sound.isPlaying { sound.stop() }
        sound.play()
    }
}
