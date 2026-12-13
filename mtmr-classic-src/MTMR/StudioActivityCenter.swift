import Foundation

/// A local, native activity used to validate Touch Bar interactions.
/// This is intentionally separate from ActivityKit and makes no claim to be a system Live Activity.
enum StudioActivityPhase: String {
    case idle
    case running
    case paused
    case finished
}

struct StudioActivitySnapshot: Equatable {
    let phase: StudioActivityPhase
    let duration: TimeInterval
    let remaining: TimeInterval

    var progress: Double {
        guard duration > 0 else { return 0 }
        return min(max((duration - remaining) / duration, 0), 1)
    }
}

extension Notification.Name {
    static let studioActivityDidChange = Notification.Name("com.toxblh.mtmr.studioActivityDidChange")
}

final class StudioActivityCenter {
    static let shared = StudioActivityCenter()

    private(set) var snapshot: StudioActivitySnapshot
    private let duration: TimeInterval
    private var deadline: Date?
    private var refreshTimer: Timer?

    init(duration: TimeInterval = 60) {
        self.duration = max(1, duration)
        snapshot = StudioActivitySnapshot(phase: .idle, duration: max(1, duration), remaining: max(1, duration))
    }

    func toggle() {
        snapshot.phase == .running ? pause() : play()
    }

    func play() {
        if snapshot.phase == .idle || snapshot.phase == .finished {
            snapshot = StudioActivitySnapshot(phase: .idle, duration: duration, remaining: duration)
        }
        deadline = Date().addingTimeInterval(snapshot.remaining)
        snapshot = StudioActivitySnapshot(phase: .running, duration: duration, remaining: snapshot.remaining)
        startTimer()
        publish()
    }

    func pause() {
        guard snapshot.phase == .running else { return }
        let remaining = max(0, deadline?.timeIntervalSinceNow ?? snapshot.remaining)
        stopTimer()
        if remaining <= 0 {
            snapshot = StudioActivitySnapshot(phase: .finished, duration: duration, remaining: 0)
        } else {
            snapshot = StudioActivitySnapshot(phase: .paused, duration: duration, remaining: remaining)
        }
        publish()
    }

    func restart() {
        stopTimer()
        snapshot = StudioActivitySnapshot(phase: .idle, duration: duration, remaining: duration)
        play()
    }

    func stop() {
        stopTimer()
        snapshot = StudioActivitySnapshot(phase: .idle, duration: duration, remaining: duration)
        publish()
    }

    /// Called by the display timer. Kept internal so the state machine can also be tested without UI.
    func tick() {
        guard snapshot.phase == .running, let deadline else { return }
        let remaining = max(0, deadline.timeIntervalSinceNow)
        if remaining <= 0 {
            stopTimer()
            snapshot = StudioActivitySnapshot(phase: .finished, duration: duration, remaining: 0)
        } else {
            snapshot = StudioActivitySnapshot(phase: .running, duration: duration, remaining: remaining)
        }
        publish()
    }

    private func startTimer() {
        stopTimer()
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            self?.tick()
        }
        refreshTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func stopTimer() {
        refreshTimer?.invalidate()
        refreshTimer = nil
    }

    private func publish() {
        NotificationCenter.default.post(name: .studioActivityDidChange, object: snapshot)
    }
}
