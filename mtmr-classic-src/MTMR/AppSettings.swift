import Foundation

struct AppSettings {
    @UserDefault(key: "com.toxblh.mtmr.settings.showControlStrip", defaultValue: false)
    static var showControlStripState: Bool
    
    @UserDefault(key: "com.toxblh.mtmr.settings.hapticFeedback", defaultValue: true)
    static var hapticFeedbackState: Bool

    /// 1 = light, 2 = medium, 3 = strong. Read on every tap so Studio can apply changes live.
    @UserDefault(key: "com.toxblh.mtmr.settings.hapticStrength", defaultValue: 2)
    static var hapticStrength: Int

    /// Optional mechanical key-up release feedback (off by default for crisp single-tap feel).
    @UserDefault(key: "com.toxblh.mtmr.settings.hapticRelease", defaultValue: false)
    static var hapticReleaseState: Bool

    /// Scheme B: Haptic Waveform Preset ("standard", "mechanical", "overclocked", "dial", "custom").
    @UserDefault(key: "com.toxblh.mtmr.settings.hapticWaveform", defaultValue: "standard")
    static var hapticWaveform: String

    /// Custom waveform primary Force Touch actuation ID (1...6).
    @UserDefault(key: "com.toxblh.mtmr.settings.hapticCustomPrimaryID", defaultValue: 6)
    static var hapticCustomPrimaryID: Int

    /// Custom waveform secondary rebound actuation ID (0 = off, 1...6).
    @UserDefault(key: "com.toxblh.mtmr.settings.hapticCustomSecondaryID", defaultValue: 3)
    static var hapticCustomSecondaryID: Int

    /// Custom waveform inter-pulse delay in milliseconds (6...35 ms).
    @UserDefault(key: "com.toxblh.mtmr.settings.hapticCustomDelayMs", defaultValue: 14)
    static var hapticCustomDelayMs: Int

    @UserDefault(key: "com.toxblh.mtmr.settings.clickSound", defaultValue: false)
    static var clickSoundState: Bool

    @UserDefault(key: "com.toxblh.mtmr.settings.clickSoundName", defaultValue: "Tink")
    static var clickSoundName: String

    @UserDefault(key: "com.toxblh.mtmr.settings.clickSoundVolume", defaultValue: 0.35)
    static var clickSoundVolume: Double
    
    @UserDefault(key: "com.toxblh.mtmr.settings.multitouchGestures", defaultValue: true)
    static var multitouchGestures: Bool
    
    @UserDefault(key: "com.toxblh.mtmr.blackListedApps", defaultValue: [])
    static var blacklistedAppIds: [String]
    
    @UserDefault(key: "com.toxblh.mtmr.dock.persistent", defaultValue: [])
    static var dockPersistentAppIds: [String]

    /// App language: follow the system (default), English or Simplified Chinese. Stored under
    /// `L10n.languageDefaultsKey`; setting it also syncs `AppleLanguages` and refreshes the UI
    /// immediately (see Localization.swift).
    static var language: AppLanguage {
        get { L10n.language }
        set { L10n.setLanguage(newValue) }
    }
}

@propertyWrapper
struct UserDefault<T> {
    let key: String
    let defaultValue: T
    var wrappedValue: T {
        get {
            return UserDefaults.standard.object(forKey: key) as? T ?? defaultValue
        }
        set {
            UserDefaults.standard.set(newValue, forKey: key)
            UserDefaults.standard.synchronize()
        }
    }
}
