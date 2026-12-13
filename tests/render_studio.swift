import Cocoa
import WebKit

final class StudioRenderDelegate: NSObject, WKNavigationDelegate {
    var webView: WKWebView!
    let output: String

    init(output: String) {
        self.output = output
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            let inspection = """
            JSON.stringify({
              viewport: innerWidth,
              height: innerHeight,
              title: document.title,
              layoutItems: typeof layout === 'undefined' ? -1 : layout.length,
              touchBar: document.querySelector('#touchBarState')?.textContent,
              horizontalOverflow: document.documentElement.scrollWidth > innerWidth,
              errors: window.__renderErrors || []
            })
            """
            self.webView.evaluateJavaScript(inspection) { result, error in
                if let error {
                    FileHandle.standardError.write(Data("Inspection failed: \(error)\n".utf8))
                    exit(1)
                }
                print(result ?? "null")
                let configuration = WKSnapshotConfiguration()
                configuration.rect = self.webView.bounds
                self.webView.takeSnapshot(with: configuration) { image, error in
                    guard let image, let tiff = image.tiffRepresentation,
                          let bitmap = NSBitmapImageRep(data: tiff),
                          let png = bitmap.representation(using: .png, properties: [:]) else {
                        FileHandle.standardError.write(Data("Snapshot failed: \(String(describing: error))\n".utf8))
                        exit(1)
                    }
                    do {
                        try png.write(to: URL(fileURLWithPath: self.output))
                        print("Screenshot: \(self.output) (\(png.count) bytes)")
                        exit(0)
                    } catch {
                        FileHandle.standardError.write(Data("Write failed: \(error)\n".utf8))
                        exit(1)
                    }
                }
            }
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        FileHandle.standardError.write(Data("Navigation failed: \(error)\n".utf8))
        exit(1)
    }
}

let arguments = CommandLine.arguments
guard arguments.count == 3 else {
    FileHandle.standardError.write(Data("Usage: render_studio URL OUTPUT.png\n".utf8))
    exit(2)
}
let application = NSApplication.shared
application.setActivationPolicy(.accessory)
let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 1440, height: 1100),
    styleMask: [.titled], backing: .buffered, defer: false
)
let configuration = WKWebViewConfiguration()
let errorCollector = WKUserScript(
    source: "window.__renderErrors=[];addEventListener('error',e=>__renderErrors.push(String(e.message||e.error)));addEventListener('unhandledrejection',e=>__renderErrors.push(String(e.reason)));",
    injectionTime: .atDocumentStart,
    forMainFrameOnly: false
)
configuration.userContentController.addUserScript(errorCollector)
let webView = WKWebView(frame: window.contentView!.bounds, configuration: configuration)
webView.autoresizingMask = [.width, .height]
window.contentView!.addSubview(webView)
window.setFrameOrigin(NSPoint(x: -12000, y: -12000))
window.orderBack(nil)
let delegate = StudioRenderDelegate(output: arguments[2])
delegate.webView = webView
webView.navigationDelegate = delegate
webView.load(URLRequest(url: URL(string: arguments[1])!))
application.run()
