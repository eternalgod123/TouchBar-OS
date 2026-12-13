import Cocoa
import SwiftUI

enum IslandRunMode: String {
    case preview
    case realtime
    /// Uses the Studio plugin's shared state and returns every interaction through its command bridge.
    case touchBar
}

final class IslandViewModel: ObservableObject {
    @Published private(set) var state = IslandState()
    @Published var scale: Double = 2.0
    @Published private(set) var notice = ""

    let mode: IslandRunMode
    /// The Touch Bar projection borrows the original views, but the Studio plugin owns their state.
    var commandHandler: ((IslandBridgeCommand) -> Void)?
    var isPreview: Bool { mode == .preview }
    var isRealtimeSourceRunning: Bool { realtimeSource?.isRunning == true }

    var headerSubtitle: String {
        isPreview ? "独立实时活动与系统访问状态预览" : "菜单栏实时状态 · 独立镜像"
    }

    var modeLabel: String {
        isPreview ? "设计预览 · 静态样本" : "菜单栏镜像 · 实时运行"
    }

    var modeIcon: String {
        isPreview ? "rectangle.and.pencil.and.ellipsis" : "dot.radiowaves.left.and.right"
    }

    private let store = IslandStore()
    private var realtimeSource: RealtimeIslandSource?
    private var microphoneModeController: MicrophoneModeController?

    init(
        mode: IslandRunMode = .preview,
        expanded: IslandKind? = nil,
        commandHandler: ((IslandBridgeCommand) -> Void)? = nil
    ) {
        self.mode = mode
        self.commandHandler = commandHandler
        store.onChange = { [weak self] frame in
            self?.state = frame.state
        }

        switch mode {
        case .preview:
            notice = "设计预览：两个胶囊按优先级自由分配，点击可展开或收起。"
            loadPreview()
        case .realtime:
            notice = "正在启动真实数据通道。"
            startRealtime()
        case .touchBar:
            notice = "Touch Bar 投影已连接；由 Studio 插件统一管理真实状态。"
        }

        if let expanded {
            if mode == .touchBar {
                commandHandler?(.tap(expanded))
            } else {
                store.perform(.tap(expanded))
            }
        }
    }

    /// Replaces only the externally owned projection state. No local source is started in this mode.
    func update(state newState: IslandState) {
        guard mode == .touchBar, state != newState else { return }
        let presentationChanged = state.presentations != newState.presentations
        if presentationChanged {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                state = newState
            }
        } else {
            state = newState
        }
    }

    func tap(_ kind: IslandKind) {
        if mode == .touchBar {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                commandHandler?(.tap(kind))
            }
            return
        }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
            store.perform(.tap(kind))
        }
        if !isPreview, state.presentations[kind] == .expanded {
            notice = "仅改变本机胶囊的展开状态；不会修改活动来源。"
        }
    }

    func expand(_ kind: IslandKind) {
        if state.presentations[kind] != .expanded {
            tap(kind)
        }
    }

    func collapse() {
        if mode == .touchBar {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.9)) {
                commandHandler?(.collapse)
            }
            return
        }
        withAnimation(.spring(response: 0.25, dampingFraction: 0.9)) {
            store.perform(.collapse)
        }
        notice = isPreview
            ? "已收起；内容仍保留，未改变任何手机状态。"
            : "已在本机收起；真实数据源继续运行。"
    }

    func previewAction(_ message: String) {
        notice = message
    }

    func activityDisplayName(_ activity: LiveActivitySnapshot? = nil) -> String {
        guard let activity = activity ?? state.activity else { return "实时活动" }
        if isPreview { return "红果漫剧" }
        if activity.isMediaActivity { return "媒体播放" }
        if activity.sourceBundleIdentifier == "com.kylin.readnew" {
            return "红果"
        }
        if let url = NSWorkspace.shared.urlForApplication(
            withBundleIdentifier: activity.sourceBundleIdentifier
        ) {
            return url.deletingPathExtension().lastPathComponent
        }
        return activity.sourceBundleIdentifier
    }

    func activityTitle(_ activity: LiveActivitySnapshot? = nil) -> String {
        guard let activity = activity ?? state.activity else { return "" }
        if let title = activity.title, !title.isEmpty {
            return title
        }
        return activity.isMediaActivity ? "媒体播放状态已连接" : "实时活动已连接"
    }

    func activitySubtitle(_ activity: LiveActivitySnapshot? = nil) -> String {
        guard let activity = activity ?? state.activity else { return "" }
        if let subtitle = activity.subtitle, !subtitle.isEmpty {
            return subtitle
        }
        if activity.lifecycle == .stale {
            return "数据可能已过期 · 等待来源更新"
        }
        if activity.isMediaActivity {
            return activity.origin == .remote ? "远程媒体状态 · 优先显示" : "本机媒体状态 · 优先显示"
        }
        switch activity.origin {
        case .remote:
            return "来自手机 · 已同步活动元数据"
        case .local:
            return "来自本机 · 已同步活动元数据"
        case .unknown:
            return "已同步活动元数据"
        }
    }

    func canShowPlayAction(for activity: LiveActivitySnapshot?) -> Bool {
        isPreview && activity != nil
    }

    func slotTitle(_ kind: IslandKind) -> String {
        switch state.content(for: kind) {
        case .activity(let activity):
            return activity.isMediaActivity ? "媒体播放" : "实时活动"
        case .hardware:
            return "重要硬件"
        case .secondaryHardware:
            return "次级状态"
        case nil:
            return "空胶囊"
        }
    }

    var hasCriticalHardware: Bool {
        state.access?.criticalHardware != nil
    }

    var hasSecondaryHardware: Bool {
        state.access?.secondaryHardware != nil
    }

    var hasActiveMicrophone: Bool {
        state.access?.attributions.contains {
            $0.isActive && $0.service == "mic"
        } == true
    }

    var microphoneModeName: String {
        switch state.microphone?.activeMode {
        case .standard: return "标准"
        case .wideSpectrum: return "宽谱"
        case .voiceIsolation: return "语音突显"
        case .unknown, nil: return "麦克风模式"
        }
    }

    func openMicrophoneModeSelector() {
        if mode == .touchBar {
            commandHandler?(.performActivityAction("microphoneModes"))
            return
        }
        guard !isPreview, let microphoneModeController else { return }
        microphoneModeController.showSystemModeSelector()
        notice = "已打开 macOS 原生麦克风模式选择器；当前生效模式为“\(microphoneModeName)”。"
    }

    func accessDescription(for service: String) -> String {
        switch service {
        case "keyboard": return "正在访问键盘和鼠标"
        case "mic": return "正在使用麦克风"
        case "aud": return "正在使用音频"
        case "loc": return "正在使用位置"
        case "cam", "camera": return "正在使用相机"
        case "screen": return "正在访问屏幕"
        default: return "正在使用设备服务（\(service)）"
        }
    }

    func openAttribution(_ attribution: AccessAttribution) {
        if isPreview {
            notice = "预览按钮仅验证界面；真实模式会打开已安装的来源应用。"
            return
        }
        guard let bundleIdentifier = attribution.bundleIdentifier else {
            notice = "未找到本机来源应用；不会尝试打开不相关的程序。"
            return
        }
        if mode == .touchBar {
            commandHandler?(.performActivityAction("openBundle:\(bundleIdentifier)"))
            return
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            notice = "未找到本机来源应用；不会尝试打开不相关的程序。"
            return
        }
        NSWorkspace.shared.openApplication(
            at: url,
            configuration: NSWorkspace.OpenConfiguration()
        ) { [weak self] _, error in
            DispatchQueue.main.async {
                self?.notice = error == nil
                    ? "已请求打开 \(attribution.displayName)。"
                    : "无法打开来源应用：\(error!.localizedDescription)"
            }
        }
    }

    func stop() {
        realtimeSource?.stop()
        realtimeSource = nil
        microphoneModeController?.stop()
        microphoneModeController = nil
    }

    private func loadPreview() {
        store.apply(.activity(LiveActivitySnapshot(
            identifier: "preview.activity",
            sourceBundleIdentifier: "com.kylin.readnew",
            sourceDeviceIdentifier: "preview.remote",
            attributesType: "SSBookLiveActivityAttributes",
            lifecycle: .active,
            title: "师承家学，困厄自消",
            subtitle: "第 1 季 · 观看至 16 集",
            artworkURL: nil,
            origin: .remote
        )))
        store.apply(.access(AccessSnapshot(attributions: [
            AccessAttribution(
                identifier: "preview.doubao",
                bundleIdentifier: nil,
                displayName: "豆包输入法",
                service: "keyboard",
                isActive: true
            ),
            AccessAttribution(
                identifier: "preview.kimi",
                bundleIdentifier: "com.moonshot.kimichat",
                displayName: "Kimi",
                service: "keyboard",
                isActive: true
            )
        ])))
    }

    private func startRealtime() {
        let source = RealtimeIslandSource()
        source.onEvent = { [weak self] event in
            guard let self else { return }
            self.store.apply(event)
            self.updateNotice(for: event)
        }
        source.onStatus = { [weak self] message in
            self?.notice = message
        }
        realtimeSource = source
        source.start()

        let microphoneController = MicrophoneModeController()
        microphoneController.onChange = { [weak self] snapshot in
            guard let self else { return }
            let event = IslandSourceEvent.microphone(snapshot)
            self.store.apply(event)
            self.updateNotice(for: event)
        }
        microphoneModeController = microphoneController
        microphoneController.start()
    }

    private func updateNotice(for event: IslandSourceEvent) {
        switch event {
        case .activity(let snapshot):
            let time = snapshot.updatedAt?.formatted(date: .omitted, time: .standard) ?? "刚刚"
            if state.presentsActivity(snapshot) {
                notice = "\(activityDisplayName(snapshot)) · \(time) · 已按优先级显示。"
            } else {
                notice = "\(activityDisplayName(snapshot)) 已保留；当前两个胶囊由更高权重状态占用。"
            }
        case .activityRemoved:
            notice = "一个活动已结束；两个胶囊已按当前优先级重新分配。"
        case .access(let snapshot):
            if snapshot.criticalHardware != nil {
                notice = "麦克风或相机优先显示；媒体与其他状态分配剩余胶囊。"
            } else if snapshot.secondaryHardware != nil {
                notice = "屏幕、音频输出等普通硬件使用次级权重，不抢占媒体。"
            } else {
                notice = "硬件已空闲；两个胶囊已按当前优先级重新分配。"
            }
        case .microphone:
            if hasActiveMicrophone {
                notice = "正在使用麦克风；当前模式为“\(microphoneModeName)”。"
            }
        case .sourceUnavailable(let kind):
            notice = kind == .access
                ? "访问状态通道当前不可用；实时活动通道保持独立。"
                : "实时活动通道当前不可用；访问状态通道保持独立。"
        }
    }

    deinit {
        realtimeSource?.stop()
        microphoneModeController?.stop()
    }
}
