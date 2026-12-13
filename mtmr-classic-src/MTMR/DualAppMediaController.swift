import ApplicationServices
import Carbon
import Cocoa
import CoreAudio
import ScriptingBridge

enum AdaptedMediaApp: String, Equatable, CaseIterable {
    case appleMusic = "com.apple.Music"
    case ximalaya = "com.gemd.iting"

    var displayName: String {
        switch self {
        case .appleMusic: return "Apple Music"
        case .ximalaya: return "喜马拉雅"
        }
    }
}

struct RunningMediaPlayerInfo: Equatable {
    let bundleIdentifier: String
    let displayName: String
    let isPlaying: Bool
    let title: String?
}

/// Real playback snapshot from an adapted media player.
/// `artwork` is strictly the playing content's own poster/cover — NEVER the software logo.
struct DualAppMediaSnapshot: Equatable {
    let app: AdaptedMediaApp?
    let bundleIdentifier: String?
    let displayName: String?
    let isRunning: Bool
    let isPlaying: Bool
    let isRetainedAfterPause: Bool
    let retentionRemaining: TimeInterval
    let title: String?
    let subtitle: String?
    let artworkKey: String?
    let artwork: NSImage?
    let elapsed: TimeInterval
    let duration: TimeInterval
    let runningPlayers: [RunningMediaPlayerInfo]

    /// True while playing OR during the 10-second post-pause / track-end grace window.
    var shouldDisplayInCapsule: Bool {
        isRunning && (isPlaying || isRetainedAfterPause)
    }

    init(
        app: AdaptedMediaApp?,
        bundleIdentifier: String? = nil,
        displayName: String? = nil,
        isRunning: Bool,
        isPlaying: Bool,
        isRetainedAfterPause: Bool = false,
        retentionRemaining: TimeInterval = 0,
        title: String?,
        subtitle: String?,
        artworkKey: String?,
        artwork: NSImage?,
        elapsed: TimeInterval = 0,
        duration: TimeInterval = 0,
        runningPlayers: [RunningMediaPlayerInfo] = []
    ) {
        self.app = app
        self.bundleIdentifier = bundleIdentifier ?? app?.rawValue
        self.displayName = displayName ?? app?.displayName
        self.isRunning = isRunning
        self.isPlaying = isPlaying
        self.isRetainedAfterPause = isRetainedAfterPause
        self.retentionRemaining = max(0, retentionRemaining)
        self.title = title
        self.subtitle = subtitle
        self.artworkKey = artworkKey
        self.artwork = artwork
        self.elapsed = max(0, elapsed)
        self.duration = max(0, duration)
        self.runningPlayers = runningPlayers
    }

    func withRetention(
        isRetained: Bool,
        remaining: TimeInterval,
        runningPlayers: [RunningMediaPlayerInfo]
    ) -> DualAppMediaSnapshot {
        DualAppMediaSnapshot(
            app: app,
            bundleIdentifier: bundleIdentifier,
            displayName: displayName,
            isRunning: isRunning,
            isPlaying: isPlaying,
            isRetainedAfterPause: isRetained,
            retentionRemaining: remaining,
            title: title,
            subtitle: subtitle,
            artworkKey: artworkKey,
            artwork: artwork,
            elapsed: elapsed,
            duration: duration,
            runningPlayers: runningPlayers
        )
    }

    func withUpdatedElapsed(_ newElapsed: TimeInterval) -> DualAppMediaSnapshot {
        let clamped = duration > 0 ? min(max(0, newElapsed), duration) : max(0, newElapsed)
        return DualAppMediaSnapshot(
            app: app,
            bundleIdentifier: bundleIdentifier,
            displayName: displayName,
            isRunning: isRunning,
            isPlaying: isPlaying,
            isRetainedAfterPause: isRetainedAfterPause,
            retentionRemaining: retentionRemaining,
            title: title,
            subtitle: subtitle,
            artworkKey: artworkKey,
            artwork: artwork,
            elapsed: clamped,
            duration: duration,
            runningPlayers: runningPlayers
        )
    }

    static let empty = DualAppMediaSnapshot(
        app: nil,
        bundleIdentifier: nil,
        displayName: nil,
        isRunning: false,
        isPlaying: false,
        isRetainedAfterPause: false,
        retentionRemaining: 0,
        title: nil,
        subtitle: nil,
        artworkKey: nil,
        artwork: nil,
        elapsed: 0,
        duration: 0,
        runningPlayers: []
    )

    static func == (lhs: DualAppMediaSnapshot, rhs: DualAppMediaSnapshot) -> Bool {
        lhs.app == rhs.app
            && lhs.bundleIdentifier == rhs.bundleIdentifier
            && lhs.isRunning == rhs.isRunning
            && lhs.isPlaying == rhs.isPlaying
            && lhs.isRetainedAfterPause == rhs.isRetainedAfterPause
            && lhs.title == rhs.title
            && lhs.subtitle == rhs.subtitle
            && lhs.artworkKey == rhs.artworkKey
            && abs(lhs.elapsed - rhs.elapsed) < 0.4
            && abs(lhs.duration - rhs.duration) < 0.4
            && lhs.runningPlayers == rhs.runningPlayers
            && ((lhs.artwork == nil) == (rhs.artwork == nil))
    }
}

/// Pluggable player adapter interface so future players (e.g. 汽水音乐, Spotify, NetEase)
/// can be added without modifying Touch Bar UI or merge logic.
protocol MediaPlayerAdapter: AnyObject {
    var adaptedApp: AdaptedMediaApp? { get }
    var bundleIdentifier: String { get }
    var displayName: String { get }
    func sample(activeAudio: CoreAudioOutputSnapshot, onArtworkReady: @escaping () -> Void) -> DualAppMediaSnapshot?
    func togglePlayPause(currentlyPlaying: Bool)
    func play()
    func pause()
    func nextTrack()
    func previousTrack()
    func seek(to seconds: TimeInterval)
}

extension MediaPlayerAdapter {
    func play() { togglePlayPause(currentlyPlaying: false) }
    func pause() { togglePlayPause(currentlyPlaying: true) }
    func nextTrack() {
        if MRMediaRemoteSendCommand(4, nil) { return }
        HIDPostAuxKey(17)
    }
    func previousTrack() {
        if MRMediaRemoteSendCommand(5, nil) { return }
        HIDPostAuxKey(18)
    }
    func seek(to seconds: TimeInterval) {
        let clamped = max(0, seconds)
        let opts = ["kMRMediaRemoteOptionPlaybackPosition": clamped] as CFDictionary
        _ = MRMediaRemoteSendCommand(24, opts)
        MRMediaRemoteSetElapsedTime(clamped)
    }
}

struct CoreAudioOutputSnapshot {
    let activeBundleIDs: Set<String>
    let activeExecutablePaths: [String]

    func isPlaying(bundleIdentifier: String, appBundleName: String? = nil) -> Bool {
        if activeBundleIDs.contains(bundleIdentifier) {
            return true
        }
        let prefix = bundleIdentifier + "."
        if activeBundleIDs.contains(where: { $0.hasPrefix(prefix) }) {
            return true
        }
        if let appBundleName, !appBundleName.isEmpty {
            return activeExecutablePaths.contains(where: { $0.contains(appBundleName) })
        }
        return false
    }
}

@objc private protocol AdaptedMusicArtwork {
    @objc optional var data: Any { get }
}
extension SBObject: AdaptedMusicArtwork {}

@objc private protocol AdaptedMusicTrack {
    @objc optional var name: String { get }
    @objc optional var artist: String { get }
    @objc optional var album: String { get }
    @objc optional var duration: Double { get }
    @objc optional func artworks() -> SBElementArray
}
extension SBObject: AdaptedMusicTrack {}

@objc private protocol AdaptedMusicApp {
    @objc optional var playerState: Int { get }
    @objc optional var playerPosition: Double { get }
    @objc optional var currentTrack: SBObject { get }
    @objc optional func playpause()
    @objc optional func playOnce(_ once: Bool)
    @objc optional func pause()
    @objc optional func nextTrack()
    @objc optional func previousTrack()
    @objc optional func backTrack()
}
extension SBApplication: AdaptedMusicApp {}

final class AppleMusicMediaAdapter: NSObject, MediaPlayerAdapter {
    let adaptedApp: AdaptedMediaApp? = .appleMusic
    let bundleIdentifier = AdaptedMediaApp.appleMusic.rawValue
    let displayName = AdaptedMediaApp.appleMusic.displayName

    private let stateLock = NSLock()
    private var artworkCache: [String: NSImage] = [:]
    private var pendingArtworkKeys: Set<String> = []
    private var notifiedIsPlaying: Bool?
    private var notifiedTitle: String?
    private var notifiedSubtitle: String?
    private var notifiedAlbum: String?
    private var notifiedArtist: String?
    private var notifiedArtworkKey: String?
    private var notifiedDuration: TimeInterval = 0
    private var estimatedElapsed: TimeInterval = 0
    private var elapsedAnchorDate: Date?
    private var didPromptAutomation = false
    private var onStateChangeCallback: (() -> Void)?

    override init() {
        super.init()
        // Subscribe directly to Apple Music's DistributedNotification (`com.apple.Music.playerInfo`)
        // with `.deliverImmediately` so background LSUIElement daemon receives every event instantly.
        // Works with ZERO Automation TCC permission and is 100% immune to audio mixers like Tapline.
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handlePlayerInfoNotification(_:)),
            name: Notification.Name("com.apple.Music.playerInfo"),
            object: nil,
            suspensionBehavior: .deliverImmediately
        )
    }

    deinit {
        DistributedNotificationCenter.default().removeObserver(self)
    }

    @objc private func handlePlayerInfoNotification(_ notification: Notification) {
        guard let info = notification.userInfo else { return }
        let rawState = (info["Player State"] as? String)?.lowercased() ?? ""
        let name = (info["Name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = (info["Artist"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let album = (info["Album"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let totalTimeMs = (info["Total Time"] as? NSNumber)?.doubleValue ?? 0

        let subtitle = [artist, album].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        let key = (name?.isEmpty == false)
            ? "music|\(name!)|\(artist ?? "")|\(album ?? "")"
            : nil

        let now = Date()
        let callback: (() -> Void)? = stateLock.withLock {
            let trackChanged = (key != nil && key != notifiedArtworkKey)
            if totalTimeMs > 0 {
                notifiedDuration = totalTimeMs / 1000.0
            }
            if trackChanged {
                estimatedElapsed = 0
                elapsedAnchorDate = (rawState == "playing") ? now : nil
            } else if let anchor = elapsedAnchorDate, notifiedIsPlaying == true {
                estimatedElapsed = min(max(0, estimatedElapsed + now.timeIntervalSince(anchor)), notifiedDuration > 0 ? notifiedDuration : .greatestFiniteMagnitude)
            }
            switch rawState {
            case "playing":
                notifiedIsPlaying = true
                elapsedAnchorDate = now
            case "paused", "stopped":
                notifiedIsPlaying = false
                elapsedAnchorDate = nil
            default:
                break
            }
            if let name, !name.isEmpty {
                notifiedTitle = name
                notifiedArtist = artist
                notifiedAlbum = album
                notifiedSubtitle = subtitle.isEmpty ? nil : subtitle
                notifiedArtworkKey = key
            } else if rawState == "stopped" {
                notifiedTitle = nil
                notifiedArtist = nil
                notifiedAlbum = nil
                notifiedSubtitle = nil
                notifiedArtworkKey = nil
                notifiedDuration = 0
                estimatedElapsed = 0
            }
            return onStateChangeCallback
        }
        callback?()
    }

    /// Zero-TCC artwork resolver:
    /// 1) Reads Apple Music's own local `~/Library/Caches/com.apple.Music/fsCachedData` catalog JSON
    ///    to obtain the exact official `mzstatic.com` artwork URL (works across CN/CA/US/JP storefronts!).
    /// 2) Falls back to iTunes Search API across common storefronts if not in local cache.
    private func fetchZeroTCCArtworkIfNeeded(
        trackName: String,
        artist: String?,
        album: String?,
        cacheKey: String,
        onArtworkReady: @escaping () -> Void
    ) {
        let shouldFetch: Bool = stateLock.withLock {
            guard artworkCache[cacheKey] == nil, !pendingArtworkKeys.contains(cacheKey) else { return false }
            pendingArtworkKeys.insert(cacheKey)
            return true
        }
        guard shouldFetch else { return }

        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }
            defer {
                self.stateLock.withLock { _ = self.pendingArtworkKeys.remove(cacheKey) }
            }

            if let url = self.findArtworkURLInMusicCache(trackName: trackName, album: album, artist: artist),
               let image = self.downloadImage(from: url) {
                self.stateLock.withLock { self.artworkCache[cacheKey] = image }
                onArtworkReady()
                return
            }

            if let url = self.findArtworkURLViaITunesSearch(trackName: trackName, artist: artist),
               let image = self.downloadImage(from: url) {
                self.stateLock.withLock { self.artworkCache[cacheKey] = image }
                onArtworkReady()
            }
        }
    }

    private func findArtworkURLInMusicCache(trackName: String, album: String?, artist: String?) -> URL? {
        let cacheDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Caches/com.apple.Music/fsCachedData")
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: cacheDir,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }

        let recent = urls.compactMap { url -> (URL, Date, Int)? in
            guard let vals = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
                  let date = vals.contentModificationDate,
                  let size = vals.fileSize,
                  size > 128 && size < 2_500_000 else { return nil }
            return (url, date, size)
        }
        .sorted { $0.1 > $1.1 }
        .prefix(35)

        let needles = [trackName, album, artist].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { $0.count >= 2 }
        guard !needles.isEmpty else { return nil }

        let pattern = #"https://is\d+-ssl\.mzstatic\.com/image/thumb/[^"\\]+"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }

        for (fileURL, _, _) in recent {
            guard let data = try? Data(contentsOf: fileURL, options: .mappedIfSafe),
                  let text = String(data: data, encoding: .utf8) else { continue }
            guard let anchor = needles.compactMap({ text.range(of: $0) }).first else { continue }

            // Search a tight window around the matched track/album entry so we pick THIS track's artwork.
            let lower = text.index(anchor.lowerBound, offsetBy: -600, limitedBy: text.startIndex) ?? text.startIndex
            let upper = text.index(anchor.upperBound, offsetBy: 1200, limitedBy: text.endIndex) ?? text.endIndex
            let window = String(text[lower..<upper])
            let range = NSRange(window.startIndex..<window.endIndex, in: window)
            if let match = regex.firstMatch(in: window, range: range),
               let matchRange = Range(match.range, in: window) {
                var urlString = String(window[matchRange])
                    .replacingOccurrences(of: #"\/"#, with: "/")
                    .replacingOccurrences(of: "{w}x{h}{c}.{f}", with: "240x240bb.jpg")
                    .replacingOccurrences(of: "{w}x{h}bb.{f}", with: "240x240bb.jpg")
                    .replacingOccurrences(of: "{w}x{h}.{f}", with: "240x240bb.jpg")
                if urlString.hasSuffix("/") {
                    urlString += "240x240bb.jpg"
                }
                if let resolved = URL(string: urlString) {
                    return resolved
                }
            }
        }
        return nil
    }

    private func findArtworkURLViaITunesSearch(trackName: String, artist: String?) -> URL? {
        let query = [trackName, artist].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
        for country in ["us", "ca", "cn", "jp"] {
            var comps = URLComponents(string: "https://itunes.apple.com/search")
            comps?.queryItems = [
                URLQueryItem(name: "term", value: query),
                URLQueryItem(name: "entity", value: "song"),
                URLQueryItem(name: "country", value: country),
                URLQueryItem(name: "limit", value: "3"),
            ]
            guard let url = comps?.url,
                  let data = try? Data(contentsOf: url),
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let results = root["results"] as? [[String: Any]],
                  let art100 = results.first?["artworkUrl100"] as? String else { continue }
            let upgraded = art100.replacingOccurrences(of: "100x100bb", with: "240x240bb")
            if let resolved = URL(string: upgraded) {
                return resolved
            }
        }
        return nil
    }

    private func downloadImage(from url: URL) -> NSImage? {
        let semaphore = DispatchSemaphore(value: 0)
        var fetched: NSImage?
        var request = URLRequest(url: url, timeoutInterval: 5.0)
        request.cachePolicy = .returnCacheDataElseLoad
        URLSession.shared.dataTask(with: request) { data, _, _ in
            if let data { fetched = NSImage(data: data) }
            semaphore.signal()
        }.resume()
        _ = semaphore.wait(timeout: .now() + 5.5)
        return fetched
    }

    private func automationPermissionStatus(askUserIfNeeded: Bool) -> OSStatus {
        guard let data = bundleIdentifier.data(using: .utf8) else { return OSStatus(paramErr) }
        var targetDesc = AEDesc()
        let createStatus = data.withUnsafeBytes { rawBuffer -> OSStatus in
            guard let baseAddress = rawBuffer.baseAddress else { return OSStatus(paramErr) }
            return OSStatus(AECreateDesc(
                DescType(typeApplicationBundleID),
                baseAddress,
                data.count,
                &targetDesc
            ))
        }
        guard createStatus == noErr else { return createStatus }
        defer { AEDisposeDesc(&targetDesc) }
        return AEDeterminePermissionToAutomateTarget(
            &targetDesc,
            AEEventClass(typeWildCard),
            AEEventID(typeWildCard),
            askUserIfNeeded
        )
    }

    private func requestAutomationConsentOnceIfNeeded(onGranted: @escaping () -> Void) {
        let shouldPrompt: Bool = stateLock.withLock {
            guard !didPromptAutomation else { return false }
            didPromptAutomation = true
            return true
        }
        guard shouldPrompt else { return }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let status = self.automationPermissionStatus(askUserIfNeeded: true)
            if status == noErr {
                onGranted()
            }
        }
    }

    func sample(activeAudio: CoreAudioOutputSnapshot, onArtworkReady: @escaping () -> Void) -> DualAppMediaSnapshot? {
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).isEmpty else {
            stateLock.withLock {
                notifiedIsPlaying = nil
                notifiedTitle = nil
                notifiedSubtitle = nil
                notifiedArtworkKey = nil
            }
            return nil
        }

        let (cachedPlaying, cachedTitle, cachedArtist, cachedAlbum, cachedSubtitle, cachedKey, cachedDuration, cachedElapsed, cachedAnchor): (Bool?, String?, String?, String?, String?, String?, TimeInterval, TimeInterval, Date?) = stateLock.withLock {
            onStateChangeCallback = onArtworkReady
            return (notifiedIsPlaying, notifiedTitle, notifiedArtist, notifiedAlbum, notifiedSubtitle, notifiedArtworkKey, notifiedDuration, estimatedElapsed, elapsedAnchorDate)
        }

        let coreAudioPlaying = activeAudio.isPlaying(bundleIdentifier: bundleIdentifier, appBundleName: "Music.app")
        var isPlaying = cachedPlaying ?? coreAudioPlaying
        var title = cachedTitle
        var artistName = cachedArtist
        var albumName = cachedAlbum
        var subtitle = cachedSubtitle
        var artworkKey = cachedKey
        var artwork: NSImage? = artworkKey.flatMap { key in stateLock.withLock { artworkCache[key] } }
        var duration: TimeInterval = cachedDuration
        var elapsed: TimeInterval = cachedElapsed
        if isPlaying, let anchor = cachedAnchor {
            elapsed += max(0, Date().timeIntervalSince(anchor))
            if duration > 0 { elapsed = min(elapsed, duration) }
        }

        let permStatus = automationPermissionStatus(askUserIfNeeded: false)
        if permStatus == noErr {
            if let sb = SBApplication(bundleIdentifier: bundleIdentifier), sb.isRunning {
                let mp = sb as AdaptedMusicApp
                // Only trust recognized Apple Music FourCC states; never let TCC error 0 overwrite real Playing state.
                if let rawState = (sb.value(forKey: "playerState") as? NSNumber)?.intValue {
                    if rawState == 0x6b505350 { // 'kPSP' playing
                        isPlaying = true
                    } else if rawState == 0x6b505370 || rawState == 0x6b505353 { // 'kPSp' paused / 'kPSS' stopped
                        isPlaying = false
                    }
                }
                if let pos = (sb.value(forKey: "playerPosition") as? NSNumber)?.doubleValue, pos.isFinite, pos >= 0 {
                    elapsed = pos
                    stateLock.withLock {
                        estimatedElapsed = pos
                        elapsedAnchorDate = isPlaying ? Date() : nil
                    }
                }
                if let trackObj = mp.currentTrack {
                    let track = trackObj as AdaptedMusicTrack
                    if let d = (trackObj.value(forKey: "duration") as? NSNumber)?.doubleValue, d.isFinite, d > 0 {
                        duration = d
                        stateLock.withLock { notifiedDuration = d }
                    }
                    let trackName = track.name?.trimmingCharacters(in: .whitespacesAndNewlines)
                    let artist = track.artist?.trimmingCharacters(in: .whitespacesAndNewlines)
                    let album = track.album?.trimmingCharacters(in: .whitespacesAndNewlines)
                    if let trackName, !trackName.isEmpty {
                        title = trackName
                        artistName = artist
                        albumName = album
                        subtitle = [artist, album].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                        let key = "music|\(trackName)|\(artist ?? "")|\(album ?? "")"
                        artworkKey = key
                        if let cached = stateLock.withLock({ artworkCache[key] }) {
                            artwork = cached
                        } else if let arts = track.artworks?(), arts.count > 0,
                                  let art0 = arts.object(at: 0) as? SBObject {
                            let rawVal = art0.value(forKey: "data")
                            if let desc = rawVal as? NSAppleEventDescriptor,
                               let image = NSImage(data: desc.data) {
                                artwork = image
                                stateLock.withLock { artworkCache[key] = image }
                            } else if let img = rawVal as? NSImage {
                                artwork = img
                                stateLock.withLock { artworkCache[key] = img }
                            }
                        }
                    }
                }
            }
        } else if permStatus == OSStatus(errAEEventWouldRequireUserConsent) {
            requestAutomationConsentOnceIfNeeded(onGranted: onArtworkReady)
        }

        // Zero-TCC fallback: resolve official mzstatic artwork URL from Music's local cache or iTunes Search!
        if artwork == nil, let title, !title.isEmpty, let key = artworkKey {
            fetchZeroTCCArtworkIfNeeded(
                trackName: title,
                artist: artistName,
                album: albumName,
                cacheKey: key,
                onArtworkReady: onArtworkReady
            )
        }

        return DualAppMediaSnapshot(
            app: .appleMusic,
            isRunning: true,
            isPlaying: isPlaying,
            title: title,
            subtitle: subtitle,
            artworkKey: artworkKey,
            artwork: artwork,
            elapsed: elapsed,
            duration: duration
        )
    }

    func togglePlayPause(currentlyPlaying: Bool) {
        if automationPermissionStatus(askUserIfNeeded: false) == noErr,
           let music = SBApplication(bundleIdentifier: bundleIdentifier),
           music.isRunning {
            (music as AdaptedMusicApp).playpause?()
            return
        }
        // Fallback that works immediately with zero Automation TCC permission.
        let command: UInt32 = currentlyPlaying ? 1 : 0
        if MRMediaRemoteSendCommand(command, nil) { return }
        if MRMediaRemoteSendCommand(2, nil) { return }
        HIDPostAuxKey(16)
    }

    func play() {
        if automationPermissionStatus(askUserIfNeeded: false) == noErr,
           let music = SBApplication(bundleIdentifier: bundleIdentifier),
           music.isRunning {
            let rawState = (music.value(forKey: "playerState") as? NSNumber)?.intValue ?? 0
            if rawState != 0x6b505350 {
                (music as AdaptedMusicApp).playpause?()
            }
            return
        }
        if MRMediaRemoteSendCommand(0, nil) { return }
        if MRMediaRemoteSendCommand(2, nil) { return }
        HIDPostAuxKey(16)
    }

    func pause() {
        if automationPermissionStatus(askUserIfNeeded: false) == noErr,
           let music = SBApplication(bundleIdentifier: bundleIdentifier),
           music.isRunning {
            (music as AdaptedMusicApp).pause?()
            return
        }
        if MRMediaRemoteSendCommand(1, nil) { return }
        HIDPostAuxKey(16)
    }

    func nextTrack() {
        if automationPermissionStatus(askUserIfNeeded: false) == noErr,
           let music = SBApplication(bundleIdentifier: bundleIdentifier),
           music.isRunning {
            (music as AdaptedMusicApp).nextTrack?()
            return
        }
        if MRMediaRemoteSendCommand(4, nil) { return }
        HIDPostAuxKey(17)
    }

    func previousTrack() {
        if automationPermissionStatus(askUserIfNeeded: false) == noErr,
           let music = SBApplication(bundleIdentifier: bundleIdentifier),
           music.isRunning {
            let mp = music as AdaptedMusicApp
            mp.previousTrack?()
            return
        }
        if MRMediaRemoteSendCommand(5, nil) { return }
        HIDPostAuxKey(18)
    }

    func seek(to seconds: TimeInterval) {
        let clamped = max(0, seconds)
        stateLock.withLock {
            estimatedElapsed = clamped
            if notifiedIsPlaying == true { elapsedAnchorDate = Date() }
        }
        if automationPermissionStatus(askUserIfNeeded: false) == noErr,
           let music = SBApplication(bundleIdentifier: bundleIdentifier),
           music.isRunning {
            music.setValue(clamped, forKey: "playerPosition")
            return
        }
        let opts = ["kMRMediaRemoteOptionPlaybackPosition": clamped] as CFDictionary
        _ = MRMediaRemoteSendCommand(24, opts)
        MRMediaRemoteSetElapsedTime(clamped)
    }
}

final class XimalayaMediaAdapter: MediaPlayerAdapter {
    let adaptedApp: AdaptedMediaApp? = .ximalaya
    let bundleIdentifier = AdaptedMediaApp.ximalaya.rawValue
    let displayName = AdaptedMediaApp.ximalaya.displayName

    private let cacheQueue = DispatchQueue(label: "app.mtmr.studio.ximalaya.cache")
    private var artworkCache: [String: NSImage] = [:]
    private var pendingURLs: Set<String> = []
    private var lastJSONModified: Date?
    private var cachedTrack: (title: String?, subtitle: String?, coverURL: String?, duration: TimeInterval, elapsed: TimeInterval, anchorDate: Date) = (nil, nil, nil, 0, 0, Date())
    private var wasPlaying = false

    func sample(activeAudio: CoreAudioOutputSnapshot, onArtworkReady: @escaping () -> Void) -> DualAppMediaSnapshot? {
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).isEmpty else {
            wasPlaying = false
            return nil
        }

        let isPlaying = activeAudio.isPlaying(bundleIdentifier: bundleIdentifier, appBundleName: "喜马拉雅.app")
        var track = readPlayerJSON()
        if isPlaying {
            let dt = max(0, Date().timeIntervalSince(track.anchorDate))
            let interpolated = track.elapsed + (wasPlaying ? dt : 0)
            track.elapsed = track.duration > 0 ? min(interpolated, track.duration) : interpolated
        }
        if isPlaying != wasPlaying {
            wasPlaying = isPlaying
            cachedTrack.elapsed = track.elapsed
            cachedTrack.anchorDate = Date()
        }

        var artwork: NSImage?
        var artworkKey: String?

        if let coverURL = track.coverURL, !coverURL.isEmpty {
            let key = "xima|\(coverURL)"
            artworkKey = key
            artwork = cacheQueue.sync { artworkCache[key] }
            if artwork == nil {
                fetchCoverIfNeeded(urlString: coverURL, cacheKey: key, onArtworkReady: onArtworkReady)
            }
        }

        return DualAppMediaSnapshot(
            app: .ximalaya,
            isRunning: true,
            isPlaying: isPlaying,
            title: track.title,
            subtitle: track.subtitle,
            artworkKey: artworkKey,
            artwork: artwork,
            elapsed: track.elapsed,
            duration: track.duration
        )
    }

    func togglePlayPause(currentlyPlaying: Bool) {
        if AXIsProcessTrusted(),
           let ximaApp = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).first,
           Self.pressMenuItem(pid: ximaApp.processIdentifier, menuTitle: "播放控制", itemTitle: "播放/暂停") {
            return
        }
        // MediaRemote Play (0) / Pause (1) / TogglePlayPause (2) routed to Chromium MediaSession.
        let command: UInt32 = currentlyPlaying ? 1 : 0
        if MRMediaRemoteSendCommand(command, nil) { return }
        if MRMediaRemoteSendCommand(2, nil) { return }
        HIDPostAuxKey(16)
    }

    func nextTrack() {
        if AXIsProcessTrusted(),
           let ximaApp = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).first,
           (Self.pressMenuItem(pid: ximaApp.processIdentifier, menuTitle: "播放控制", itemTitle: "下一首")
            || Self.pressMenuItem(pid: ximaApp.processIdentifier, menuTitle: "播放控制", itemTitle: "下一条")
            || Self.pressMenuItem(pid: ximaApp.processIdentifier, menuTitle: "播放控制", itemTitle: "下一个")) {
            return
        }
        if MRMediaRemoteSendCommand(4, nil) { return }
        HIDPostAuxKey(17)
    }

    func previousTrack() {
        if AXIsProcessTrusted(),
           let ximaApp = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).first,
           (Self.pressMenuItem(pid: ximaApp.processIdentifier, menuTitle: "播放控制", itemTitle: "上一首")
            || Self.pressMenuItem(pid: ximaApp.processIdentifier, menuTitle: "播放控制", itemTitle: "上一条")
            || Self.pressMenuItem(pid: ximaApp.processIdentifier, menuTitle: "播放控制", itemTitle: "上一个")) {
            return
        }
        if MRMediaRemoteSendCommand(5, nil) { return }
        HIDPostAuxKey(18)
    }

    func seek(to seconds: TimeInterval) {
        let clamped = max(0, seconds)
        cachedTrack.elapsed = clamped
        cachedTrack.anchorDate = Date()
        let opts = ["kMRMediaRemoteOptionPlaybackPosition": clamped] as CFDictionary
        _ = MRMediaRemoteSendCommand(24, opts)
        MRMediaRemoteSetElapsedTime(clamped)
    }

    private func readPlayerJSON() -> (title: String?, subtitle: String?, coverURL: String?, duration: TimeInterval, elapsed: TimeInterval, anchorDate: Date) {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/喜马拉雅/player.json")
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let modified = attrs[.modificationDate] as? Date else {
            return cachedTrack
        }
        if lastJSONModified == modified { return cachedTrack }
        lastJSONModified = modified

        guard let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let track = root["currentTrack"] as? [String: Any] else {
            return cachedTrack
        }

        let title = (track["trackName"] as? String) ?? (track["title"] as? String)
        let album = track["albumName"] as? String
        let author = track["nickname"] as? String
        let subtitle = [author, album].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        let duration = (track["duration"] as? NSNumber)?.doubleValue ?? 0
        var elapsed: TimeInterval = 0
        if let playTime = track["currentPlayTime"] as? [String: Any],
           let sec = (playTime["currentTime"] as? NSNumber)?.doubleValue {
            elapsed = sec
        } else if let sec = (track["currentPlayTime"] as? NSNumber)?.doubleValue {
            elapsed = sec
        }

        let rawCover = (track["coverMiddle"] as? String)
            ?? (track["coverSmall"] as? String)
            ?? (track["coverLarge"] as? String)
        let normalizedCover = rawCover?.replacingOccurrences(of: "http://", with: "https://")
        cachedTrack = (title, subtitle.isEmpty ? nil : subtitle, normalizedCover, max(0, duration), max(0, elapsed), Date())
        return cachedTrack
    }

    private func fetchCoverIfNeeded(urlString: String, cacheKey: String, onArtworkReady: @escaping () -> Void) {
        let shouldStart: Bool = cacheQueue.sync {
            guard !pendingURLs.contains(cacheKey) else { return false }
            pendingURLs.insert(cacheKey)
            return true
        }
        guard shouldStart, let url = URL(string: urlString) else { return }

        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let self else { return }
            let image = data.flatMap { NSImage(data: $0) }
            self.cacheQueue.sync {
                self.pendingURLs.remove(cacheKey)
                if let image {
                    self.artworkCache[cacheKey] = image
                }
            }
            if image != nil {
                onArtworkReady()
            }
        }.resume()
    }

    private static func pressMenuItem(pid: pid_t, menuTitle: String, itemTitle: String) -> Bool {
        let appElement = AXUIElementCreateApplication(pid)
        var menuBarRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXMenuBarAttribute as CFString, &menuBarRef) == .success,
              let menuBar = menuBarRef else { return false }
        var menusRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(menuBar as! AXUIElement, kAXChildrenAttribute as CFString, &menusRef) == .success,
              let menus = menusRef as? [AXUIElement] else { return false }
        for menuBarItem in menus {
            var titleRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(menuBarItem, kAXTitleAttribute as CFString, &titleRef) == .success,
                  (titleRef as? String) == menuTitle else { continue }
            var submenusRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(menuBarItem, kAXChildrenAttribute as CFString, &submenusRef) == .success,
                  let submenus = submenusRef as? [AXUIElement] else { continue }
            for submenu in submenus {
                var itemsRef: CFTypeRef?
                guard AXUIElementCopyAttributeValue(submenu, kAXChildrenAttribute as CFString, &itemsRef) == .success,
                      let items = itemsRef as? [AXUIElement] else { continue }
                for item in items {
                    var itemTitleRef: CFTypeRef?
                    guard AXUIElementCopyAttributeValue(item, kAXTitleAttribute as CFString, &itemTitleRef) == .success,
                          (itemTitleRef as? String) == itemTitle else { continue }
                    return AXUIElementPerformAction(item, kAXPressAction as CFString) == .success
                }
            }
        }
        return false
    }
}

/// Extensible media playback coordinator for Apple Music, 喜马拉雅, and future player adapters.
/// Publishes live state to the Touch Bar capsules and writes a lightweight `media-state.json`
/// so MTMR Studio's 1:1 Touch Bar replica reflects the exact playing poster in real time.
final class DualAppMediaController {
    static let shared = DualAppMediaController()
    static let defaultPauseRetentionSeconds: TimeInterval = 10.0

    private let pollQueue = DispatchQueue(label: "app.mtmr.studio.dual-media.poll", qos: .utility)
    private let controlQueue = DispatchQueue(label: "app.mtmr.studio.dual-media.control", qos: .userInitiated)
    private var adapters: [MediaPlayerAdapter]
    private var observers: [UUID: (DualAppMediaSnapshot) -> Void] = [:]
    private var pollTimer: Timer?
    private var workspaceTokens: [NSObjectProtocol] = []
    private var lastPlayingBundleID: String?
    private var preferredBundleID: String?
    private var lastWasPlaying = false
    private var pauseRetentionDeadline: Date?
    private var pauseRetentionBundleID: String?
    private var retentionExpireWorkItem: DispatchWorkItem?
    private var isPolling = false
    private let stateFileURL: URL?

    let pauseRetentionSeconds: TimeInterval
    private(set) var snapshot: DualAppMediaSnapshot = .empty
    private(set) var runningSnapshots: [DualAppMediaSnapshot] = []

    init(
        adapters: [MediaPlayerAdapter] = [AppleMusicMediaAdapter(), XimalayaMediaAdapter()],
        stateFileURL: URL? = URL(fileURLWithPath: appSupportDirectory).appendingPathComponent("media-state.json"),
        pauseRetentionSeconds: TimeInterval = DualAppMediaController.defaultPauseRetentionSeconds
    ) {
        self.adapters = adapters
        self.stateFileURL = stateFileURL
        self.pauseRetentionSeconds = pauseRetentionSeconds
    }

    func registerAdapter(_ adapter: MediaPlayerAdapter) {
        pollQueue.async { [weak self] in
            guard let self else { return }
            if !self.adapters.contains(where: { $0.bundleIdentifier == adapter.bundleIdentifier }) {
                self.adapters.append(adapter)
                self.performPoll()
            }
        }
    }

    @discardableResult
    func observe(_ observer: @escaping (DualAppMediaSnapshot) -> Void) -> UUID {
        let token = UUID()
        observers[token] = observer
        observer(snapshot)
        if observers.count == 1 { start() }
        return token
    }

    func removeObserver(_ token: UUID) {
        observers.removeValue(forKey: token)
        if observers.isEmpty { stop() }
    }

    func refreshNow() {
        pollQueue.async { [weak self] in
            self?.performPoll()
        }
    }

    /// Selects a specific background running music app for Touch Bar playback & progress control.
    func selectPlayer(bundleIdentifier: String) {
        pollQueue.async { [weak self] in
            guard let self else { return }
            self.preferredBundleID = bundleIdentifier
            if self.pauseRetentionDeadline != nil {
                self.pauseRetentionBundleID = bundleIdentifier
                self.schedulePauseRetention(for: bundleIdentifier)
            }
            self.performPoll()
        }
    }

    /// Extends the 10-second post-pause retention window when user interacts with the secondary menu.
    func extendPauseRetention() {
        pollQueue.async { [weak self] in
            guard let self, let bid = self.snapshot.bundleIdentifier, self.snapshot.isRunning, !self.snapshot.isPlaying else { return }
            self.schedulePauseRetention(for: bid)
            self.performPoll()
        }
    }

    func togglePlayPause() {
        let current = snapshot
        guard let targetBundle = current.bundleIdentifier, current.isRunning else { return }
        guard let adapter = adapters.first(where: { $0.bundleIdentifier == targetBundle }) else { return }

        if current.isPlaying {
            // Immediately initiate the 10-second pause grace retention so the capsule never flickers out.
            pollQueue.async { [weak self] in
                self?.schedulePauseRetention(for: targetBundle)
            }
        } else {
            // If another player is currently playing, pause it cleanly before starting the selected player.
            let othersPlaying = runningSnapshots.filter { $0.isPlaying && $0.bundleIdentifier != targetBundle }
            for other in othersPlaying {
                if let obid = other.bundleIdentifier,
                   let otherAdapter = adapters.first(where: { $0.bundleIdentifier == obid }) {
                    controlQueue.async { otherAdapter.pause() }
                }
            }
        }

        controlQueue.async { [weak self] in
            guard let self else { return }
            adapter.togglePlayPause(currentlyPlaying: current.isPlaying)
            self.schedulePostCommandPolls()
        }
    }

    func play() {
        let current = snapshot
        guard let targetBundle = current.bundleIdentifier, current.isRunning else { return }
        guard let adapter = adapters.first(where: { $0.bundleIdentifier == targetBundle }) else { return }
        controlQueue.async { [weak self] in
            guard let self else { return }
            adapter.play()
            self.schedulePostCommandPolls()
        }
    }

    func pause() {
        let current = snapshot
        guard let targetBundle = current.bundleIdentifier, current.isRunning else { return }
        guard let adapter = adapters.first(where: { $0.bundleIdentifier == targetBundle }) else { return }
        pollQueue.async { [weak self] in
            self?.schedulePauseRetention(for: targetBundle)
        }
        controlQueue.async { [weak self] in
            guard let self else { return }
            adapter.pause()
            self.schedulePostCommandPolls()
        }
    }

    func nextTrack() {
        let current = snapshot
        guard let targetBundle = current.bundleIdentifier, current.isRunning else { return }
        guard let adapter = adapters.first(where: { $0.bundleIdentifier == targetBundle }) else { return }
        controlQueue.async { [weak self] in
            guard let self else { return }
            adapter.nextTrack()
            self.schedulePostCommandPolls()
        }
    }

    func previousTrack() {
        let current = snapshot
        guard let targetBundle = current.bundleIdentifier, current.isRunning else { return }
        guard let adapter = adapters.first(where: { $0.bundleIdentifier == targetBundle }) else { return }
        controlQueue.async { [weak self] in
            guard let self else { return }
            adapter.previousTrack()
            self.schedulePostCommandPolls()
        }
    }

    func seek(to seconds: TimeInterval) {
        let current = snapshot
        guard let targetBundle = current.bundleIdentifier, current.isRunning else { return }
        guard let adapter = adapters.first(where: { $0.bundleIdentifier == targetBundle }) else { return }
        let clamped = current.duration > 0 ? min(max(0, seconds), current.duration) : max(0, seconds)

        // Optimistic immediate UI update so Touch Bar scrubber tracks finger smoothly at 60fps.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let updated = self.snapshot.withUpdatedElapsed(clamped)
            self.snapshot = updated
            self.observers.values.forEach { $0(updated) }
        }

        controlQueue.async { [weak self] in
            guard let self else { return }
            adapter.seek(to: clamped)
            self.schedulePostCommandPolls()
        }
    }

    /// Deterministic state-machine helper (also used by unit tests) to compute 10-second pause retention.
    static func resolvePostPauseRetention(
        wasPlaying: Bool,
        next: DualAppMediaSnapshot,
        existingDeadline: Date?,
        existingBundleID: String?,
        now: Date,
        retentionSeconds: TimeInterval = defaultPauseRetentionSeconds
    ) -> (isRetained: Bool, remaining: TimeInterval, nextDeadline: Date?, nextBundleID: String?) {
        guard next.isRunning, let bid = next.bundleIdentifier else {
            return (false, 0, nil, nil)
        }
        if next.isPlaying {
            return (false, 0, nil, nil)
        }
        if wasPlaying {
            let deadline = now.addingTimeInterval(retentionSeconds)
            return (true, retentionSeconds, deadline, bid)
        }
        if let deadline = existingDeadline, existingBundleID == bid {
            let rem = deadline.timeIntervalSince(now)
            if rem > 0.05 {
                return (true, rem, deadline, bid)
            }
        }
        return (false, 0, nil, nil)
    }

    private func schedulePauseRetention(for bundleID: String) {
        let deadline = Date().addingTimeInterval(pauseRetentionSeconds)
        pauseRetentionDeadline = deadline
        pauseRetentionBundleID = bundleID
        scheduleRetentionExpiryCallback(at: deadline)
    }

    private func scheduleRetentionExpiryCallback(at deadline: Date) {
        retentionExpireWorkItem?.cancel()
        let delay = max(0.05, deadline.timeIntervalSinceNow + 0.06)
        let work = DispatchWorkItem { [weak self] in
            self?.performPoll()
        }
        retentionExpireWorkItem = work
        pollQueue.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func schedulePostCommandPolls() {
        for delay in [0.18, 0.55, 1.1] {
            pollQueue.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.performPoll()
            }
        }
    }

    private func start() {
        refreshNow()
        let timer = Timer(timeInterval: 0.9, repeats: true) { [weak self] _ in
            self?.refreshNow()
        }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer

        let nc = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didActivateApplicationNotification,
        ] {
            let token = nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.refreshNow()
            }
            workspaceTokens.append(token)
        }
    }

    private func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        retentionExpireWorkItem?.cancel()
        retentionExpireWorkItem = nil
        let nc = NSWorkspace.shared.notificationCenter
        workspaceTokens.forEach { nc.removeObserver($0) }
        workspaceTokens.removeAll()
    }

    private func performPoll() {
        guard !isPolling else { return }
        isPolling = true
        defer { isPolling = false }

        let activeAudio = queryActiveAudioOutputs()
        let samples = adapters.compactMap { adapter in
            adapter.sample(activeAudio: activeAudio) { [weak self] in
                self?.refreshNow()
            }
        }.filter(\.isRunning)

        let runningInfos = samples.compactMap { sample -> RunningMediaPlayerInfo? in
            guard let bid = sample.bundleIdentifier, let name = sample.displayName else { return nil }
            return RunningMediaPlayerInfo(
                bundleIdentifier: bid,
                displayName: name,
                isPlaying: sample.isPlaying,
                title: sample.title
            )
        }

        let rawNext = selectActiveSample(from: samples) ?? .empty
        let now = Date()
        let retention = Self.resolvePostPauseRetention(
            wasPlaying: lastWasPlaying,
            next: rawNext,
            existingDeadline: pauseRetentionDeadline,
            existingBundleID: pauseRetentionBundleID,
            now: now,
            retentionSeconds: pauseRetentionSeconds
        )
        if retention.nextDeadline != pauseRetentionDeadline {
            pauseRetentionDeadline = retention.nextDeadline
            pauseRetentionBundleID = retention.nextBundleID
            if let deadline = retention.nextDeadline {
                scheduleRetentionExpiryCallback(at: deadline)
            } else {
                retentionExpireWorkItem?.cancel()
                retentionExpireWorkItem = nil
            }
        }

        lastWasPlaying = rawNext.isPlaying
        if rawNext.isPlaying, let bid = rawNext.bundleIdentifier {
            lastPlayingBundleID = bid
        } else if !rawNext.isRunning {
            lastPlayingBundleID = nil
            preferredBundleID = nil
        }

        let next = rawNext.withRetention(
            isRetained: retention.isRetained,
            remaining: retention.remaining,
            runningPlayers: runningInfos
        )

        let changed = DispatchQueue.main.sync { [weak self] () -> Bool in
            guard let self else { return false }
            self.runningSnapshots = samples
            guard self.snapshot != next else { return false }
            self.snapshot = next
            self.observers.values.forEach { $0(next) }
            return true
        }
        if changed {
            persistMediaState(next)
        }
    }

    private var cachedPosterBase64Key: String?
    private var cachedPosterBase64Value: String?
    private var lastPersistTimestamp: CFAbsoluteTime = 0
    private var lastPersistMajorSignature: String = ""

    private func selectActiveSample(from samples: [DualAppMediaSnapshot]) -> DualAppMediaSnapshot? {
        guard !samples.isEmpty else { return nil }
        // User explicitly picked a background player via the Touch Bar secondary menu.
        if let preferred = preferredBundleID,
           let match = samples.first(where: { $0.bundleIdentifier == preferred }) {
            // If another app starts actively playing later, auto-follow that playing app unless user is paused-scrubbing.
            if !match.isPlaying, let newlyPlaying = samples.first(where: { $0.isPlaying && $0.bundleIdentifier != lastPlayingBundleID }) {
                preferredBundleID = newlyPlaying.bundleIdentifier
                return newlyPlaying
            }
            return match
        }
        let playing = samples.filter(\.isPlaying)
        if playing.count == 1 { return playing[0] }
        if playing.count > 1 {
            if let last = lastPlayingBundleID, let newer = playing.first(where: { $0.bundleIdentifier != last }) {
                return newer
            }
            return playing.first
        }
        if let last = lastPlayingBundleID, let match = samples.first(where: { $0.bundleIdentifier == last }) {
            return match
        }
        if let withTrack = samples.first(where: { !($0.title ?? "").isEmpty }) {
            return withTrack
        }
        return samples.first
    }

    private func persistMediaState(_ state: DualAppMediaSnapshot) {
        guard let url = stateFileURL else { return }
        let majorSig = "\(state.bundleIdentifier ?? "")|\(state.isRunning)|\(state.isPlaying)|\(state.isRetainedAfterPause)|\(state.title ?? "")|\(state.artworkKey ?? "")|\(state.runningPlayers.count)"
        let now = CFAbsoluteTimeGetCurrent()
        // Throttle minor elapsed-only disk writes to 1.0s; state/track changes persist immediately.
        if majorSig == lastPersistMajorSignature && (now - lastPersistTimestamp) < 1.0 {
            return
        }
        lastPersistMajorSignature = majorSig
        lastPersistTimestamp = now

        var object: [String: Any] = [
            "isRunning": state.isRunning,
            "isPlaying": state.isPlaying,
            "isRetainedAfterPause": state.isRetainedAfterPause,
            "retentionRemaining": Int(ceil(state.retentionRemaining)),
            "elapsed": state.elapsed,
            "duration": state.duration,
            "updatedAt": Date().timeIntervalSince1970,
            "runningPlayers": state.runningPlayers.map { p in
                [
                    "bundleId": p.bundleIdentifier,
                    "appName": p.displayName,
                    "isPlaying": p.isPlaying,
                    "title": p.title ?? "",
                ] as [String: Any]
            },
        ]
        if let bid = state.bundleIdentifier { object["bundleId"] = bid }
        if let name = state.displayName { object["appName"] = name }
        if let title = state.title { object["title"] = title }
        if let subtitle = state.subtitle { object["subtitle"] = subtitle }
        if let key = state.artworkKey { object["artworkKey"] = key }
        if state.shouldDisplayInCapsule, let poster = state.artwork {
            let key = state.artworkKey ?? "\(state.bundleIdentifier ?? "")|\(state.title ?? "")"
            if cachedPosterBase64Key != key {
                cachedPosterBase64Key = key
                cachedPosterBase64Value = thumbnailJPEG(poster, maxSide: 96)?.base64EncodedString()
            }
            if let b64 = cachedPosterBase64Value {
                object["posterBase64"] = b64
            }
        }
        if let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func thumbnailJPEG(_ image: NSImage, maxSide: CGFloat) -> Data? {
        let size = NSSize(width: maxSide, height: maxSide)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(maxSide),
            pixelsHigh: Int(maxSide),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .calibratedRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return nil }
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(origin: .zero, size: size), from: .zero, operation: .copy, fraction: 1.0)
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.78])
    }

    private func queryActiveAudioOutputs() -> CoreAudioOutputSnapshot {
        var bundleIDs: Set<String> = []
        var paths: [String] = []
        if #available(macOS 14.2, *) {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyProcessObjectList,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var dataSize: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(
                AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &dataSize
            ) == noErr, dataSize > 0 else {
                return CoreAudioOutputSnapshot(activeBundleIDs: [], activeExecutablePaths: [])
            }

            let count = Int(dataSize) / MemoryLayout<AudioObjectID>.size
            var objects = [AudioObjectID](repeating: 0, count: count)
            guard AudioObjectGetPropertyData(
                AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &dataSize, &objects
            ) == noErr else {
                return CoreAudioOutputSnapshot(activeBundleIDs: [], activeExecutablePaths: [])
            }

            for obj in objects {
                var runningOut: UInt32 = 0
                var runSize = UInt32(MemoryLayout<UInt32>.size)
                var runAddr = AudioObjectPropertyAddress(
                    mSelector: kAudioProcessPropertyIsRunningOutput,
                    mScope: kAudioObjectPropertyScopeGlobal,
                    mElement: kAudioObjectPropertyElementMain
                )
                guard AudioObjectGetPropertyData(obj, &runAddr, 0, nil, &runSize, &runningOut) == noErr,
                      runningOut != 0 else { continue }

                var bundleRef: Unmanaged<CFString>?
                var bundleSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
                var bundleAddr = AudioObjectPropertyAddress(
                    mSelector: kAudioProcessPropertyBundleID,
                    mScope: kAudioObjectPropertyScopeGlobal,
                    mElement: kAudioObjectPropertyElementMain
                )
                if AudioObjectGetPropertyData(obj, &bundleAddr, 0, nil, &bundleSize, &bundleRef) == noErr,
                   let cfStr = bundleRef?.takeRetainedValue() {
                    let bid = cfStr as String
                    if !bid.isEmpty { bundleIDs.insert(bid) }
                }

                var pid: pid_t = 0
                var pidSize = UInt32(MemoryLayout<pid_t>.size)
                var pidAddr = AudioObjectPropertyAddress(
                    mSelector: kAudioProcessPropertyPID,
                    mScope: kAudioObjectPropertyScopeGlobal,
                    mElement: kAudioObjectPropertyElementMain
                )
                if AudioObjectGetPropertyData(obj, &pidAddr, 0, nil, &pidSize, &pid) == noErr,
                   let runningApp = NSRunningApplication(processIdentifier: pid) {
                    if let bid = runningApp.bundleIdentifier, !bid.isEmpty {
                        bundleIDs.insert(bid)
                    }
                    if let path = runningApp.executableURL?.path ?? runningApp.bundleURL?.path {
                        paths.append(path)
                    }
                }
            }
        }
        return CoreAudioOutputSnapshot(activeBundleIDs: bundleIDs, activeExecutablePaths: paths)
    }
}
