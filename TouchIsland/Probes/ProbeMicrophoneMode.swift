import Foundation
import AVFoundation

func modeName(_ mode: AVCaptureDevice.MicrophoneMode) -> String {
    switch mode {
    case .standard: return "standard"
    case .wideSpectrum: return "wideSpectrum"
    case .voiceIsolation: return "voiceIsolation"
    @unknown default: return "unknown(\(mode.rawValue))"
    }
}

let preferred = AVCaptureDevice.preferredMicrophoneMode
let active = AVCaptureDevice.activeMicrophoneMode
print("MIC_MODE preferred=\(modeName(preferred)) active=\(modeName(active))")

if CommandLine.arguments.contains("--show-selector") {
    AVCaptureDevice.showSystemUserInterface(.microphoneModes)
    print("MIC_MODE_SELECTOR requested")
}
