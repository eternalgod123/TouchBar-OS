import Cocoa
import CoreMedia
import CoreVideo
import ScreenCaptureKit

final class MirrorOutput: NSObject, SCStreamOutput {
    private let context = CIContext()

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let source = CIImage(cvPixelBuffer: buffer)
        guard let image = context.createCGImage(source, from: source.extent) else { return }
        let rep = NSBitmapImageRep(cgImage: image)
        let data = rep.representation(using: .png, properties: [:])
        try? data?.write(to: URL(fileURLWithPath: "reference/sck-live-media.png"))
        print("captured=\(image.width)x\(image.height)")
        exit(0)
    }
}

var activeStream: SCStream?
let output = MirrorOutput()
Task {
    do {
        let content = try await SCShareableContent.current
        guard let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() }) else { exit(2) }
        let rect = CGRect(x: 600, y: 4, width: 60, height: 28)
        let filter = SCContentFilter(display: display, excludingWindows: [])
        let configuration = SCStreamConfiguration()
        configuration.sourceRect = rect
        configuration.width = 120
        configuration.height = 56
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 6)
        configuration.showsCursor = false
        configuration.capturesAudio = false
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        configuration.colorSpaceName = CGColorSpace.sRGB
        configuration.scalesToFit = true
        let stream = SCStream(filter: filter, configuration: configuration, delegate: nil)
        try stream.addStreamOutput(output, type: .screen, sampleHandlerQueue: DispatchQueue.global(qos: .userInteractive))
        activeStream = stream
        try await stream.startCapture()
    } catch {
        print("error=\(error.localizedDescription)")
        exit(1)
    }
}
RunLoop.main.run()
