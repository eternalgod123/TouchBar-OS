import AVFoundation
import Foundation

/// Reads the same microphone modes exposed by Control Center.
/// No microphone samples are captured and no recording permission is requested.
final class MicrophoneModeController {
    var onChange: (MicrophoneSnapshot) -> Void = { _ in }

    private var timer: Timer?
    private var lastModes: (active: MicrophoneMode, preferred: MicrophoneMode)?

    func start() {
        stop()
        refresh()
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func showSystemModeSelector() {
        AVCaptureDevice.showSystemUserInterface(.microphoneModes)
        refresh()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.refresh()
        }
    }

    private func refresh() {
        let snapshot = MicrophoneSnapshot(
            activeMode: mode(AVCaptureDevice.activeMicrophoneMode),
            preferredMode: mode(AVCaptureDevice.preferredMicrophoneMode),
            updatedAt: Date()
        )
        if lastModes?.active == snapshot.activeMode,
           lastModes?.preferred == snapshot.preferredMode {
            return
        }
        lastModes = (snapshot.activeMode, snapshot.preferredMode)
        onChange(snapshot)
    }

    private func mode(_ value: AVCaptureDevice.MicrophoneMode) -> MicrophoneMode {
        switch value {
        case .standard: return .standard
        case .wideSpectrum: return .wideSpectrum
        case .voiceIsolation: return .voiceIsolation
        @unknown default: return .unknown
        }
    }

    deinit {
        stop()
    }
}
