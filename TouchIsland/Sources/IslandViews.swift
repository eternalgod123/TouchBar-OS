import Cocoa
import SwiftUI

enum IslandViewRegistry {
    static var frames: [IslandKind: CGRect] = [:]
}

private struct IslandViewProbe: View {
    let kind: IslandKind

    var body: some View {
        GeometryReader { geometry in
            Color.clear
                .onAppear {
                    IslandViewRegistry.frames[kind] = geometry.frame(in: .named("TouchIslandWindow"))
                }
                .onChange(of: geometry.frame(in: .named("TouchIslandWindow"))) { frame in
                    IslandViewRegistry.frames[kind] = frame
                }
        }
    }
}

private let panelColor = Color(red: 0.14, green: 0.15, blue: 0.18, opacity: 0.96)
private let capsuleColor = Color(red: 0.10, green: 0.11, blue: 0.14, opacity: 0.88)
private let accessBlue = Color(red: 0.22, green: 0.56, blue: 1.0)
private let activityGreen = Color(red: 0.25, green: 0.84, blue: 0.52)

private func previewImage(_ name: String) -> Image {
    if let image = NSImage(named: name) {
        return Image(nsImage: image)
    }
    return Image(systemName: "photo")
}

private func resolvedImage(
    bundleIdentifier: String?,
    previewName: String? = nil,
    isPreview: Bool,
    systemName: String
) -> Image {
    if isPreview, let previewName {
        return previewImage(previewName)
    }
    if let bundleIdentifier,
       let applicationURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) {
        return Image(nsImage: NSWorkspace.shared.icon(forFile: applicationURL.path))
    }
    return Image(systemName: systemName)
}

private func activityImage(model: IslandViewModel, activity: LiveActivitySnapshot? = nil) -> Image {
    if model.isPreview {
        return previewImage("PreviewArtwork")
    }
    let resolvedActivity = activity ?? model.state.activity
    if let artworkURL = resolvedActivity?.artworkURL,
       let artwork = NSImage(contentsOf: artworkURL) {
        return Image(nsImage: artwork)
    }
    return resolvedImage(
        bundleIdentifier: resolvedActivity?.sourceBundleIdentifier,
        isPreview: false,
        systemName: "play.rectangle.fill"
    )
}

struct TouchIslandRootView: View {
    @StateObject private var model: IslandViewModel

    init(model: IslandViewModel = IslandViewModel()) {
        _model = StateObject(wrappedValue: model)
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.055, green: 0.065, blue: 0.075), Color(red: 0.09, green: 0.10, blue: 0.115)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 22) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("TouchIsland")
                            .font(.system(size: 28, weight: .semibold, design: .rounded))
                        Text(model.headerSubtitle)
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Label(model.modeLabel, systemImage: model.modeIcon)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.white.opacity(0.07), in: Capsule())
                }

                VStack(spacing: 18) {
                    HStack {
                        Label(model.isPreview ? "系统顶部区域复刻" : "菜单栏 · 实时状态镜像", systemImage: "menubar.rectangle")
                            .font(.system(size: 13, weight: .medium))
                        Spacer()
                        ScalePicker(model: model)
                    }

                    ZStack {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(.white.opacity(0.035))
                        VStack(spacing: 16) {
                            IslandPreviewStage(model: model)
                                .scaleEffect(model.scale)
                                .frame(width: 340 * model.scale, height: 158 * model.scale)
                                .padding(.top, 24)

                            HStack(spacing: 10) {
                                Button("双胶囊紧凑") { model.collapse() }
                                    .disabled(model.state.visibleKinds.isEmpty)
                                ForEach(IslandKind.allCases, id: \.self) { kind in
                                    Button("展开\(model.slotTitle(kind))") { model.expand(kind) }
                                        .disabled(model.state.presentations[kind] == .hidden)
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .padding(.bottom, 18)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 390)
                }

                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 18) {
                        Label("独立进程", systemImage: "checkmark.shield")
                        Label("双数据源隔离", systemImage: "arrow.triangle.branch")
                        Label("本机展开状态", systemImage: "hand.tap")
                        Spacer()
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)

                    Text(model.notice)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
            .padding(28)
        }
        .frame(minWidth: 940, minHeight: 700)
        .coordinateSpace(name: "TouchIslandWindow")
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }
}

private struct ScalePicker: View {
    @ObservedObject var model: IslandViewModel
    private let scales: [Double] = [1.0, 1.5, 2.0]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(scales, id: \.self) { scale in
                Button {
                    model.scale = scale
                } label: {
                    Text(scale == 1.0 ? "1×" : scale == 1.5 ? "1.5×" : "2×")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(model.scale == scale ? .white : .white.opacity(0.62))
                        .frame(width: 58, height: 24)
                        .background(
                            model.scale == scale ? .white.opacity(0.18) : .clear,
                            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityLabel("预览缩放")
    }
}

private struct IslandPreviewStage: View {
    @ObservedObject var model: IslandViewModel

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 5) {
                ForEach(IslandKind.allCases, id: \.self) { kind in
                    if let content = model.state.content(for: kind),
                       let presentation = model.state.presentations[kind],
                       presentation != .hidden {
                        Button { model.tap(kind) } label: {
                            if presentation == .expanded {
                                CollapseHandle(width: content.isActivity ? 54 : 46)
                            } else {
                                IslandCompact(model: model, content: content)
                            }
                        }
                        .buttonStyle(.plain)
                        .background(IslandViewProbe(kind: kind))
                    }
                }
            }
            .frame(height: 30)

            if !model.isPreview, model.state.visibleKinds.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text("等待菜单栏实时活动或状态变化")
                        .font(.system(size: 11, weight: .medium))
                    Text("最多两个胶囊，按优先级自由分配")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                }
                .frame(height: 100)
            }

            ForEach(IslandKind.allCases, id: \.self) { kind in
                if model.state.presentations[kind] == .expanded,
                   let content = model.state.content(for: kind) {
                    IslandExpanded(model: model, content: content)
                        .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .top)))
                }
            }
        }
        .frame(width: 340, height: 158, alignment: .top)
    }
}

private struct AccessGlyph: View {
    var body: some View {
        Canvas { context, size in
            let transform = CGAffineTransform(scaleX: size.width / 22, y: size.height / 22)
            var cap = Path()
            cap.move(to: CGPoint(x: 5, y: 3))
            cap.addLine(to: CGPoint(x: 14, y: 3))
            cap.addLine(to: CGPoint(x: 19, y: 0))
            cap.addLine(to: CGPoint(x: 20, y: 3))
            cap.addLine(to: CGPoint(x: 16, y: 7))
            cap.addLine(to: CGPoint(x: 5, y: 7))
            cap.closeSubpath()
            context.fill(cap.applying(transform), with: .color(accessBlue))

            for index in 0..<3 {
                let rect = CGRect(x: 2, y: 8 + CGFloat(index) * 5, width: 18, height: 3.2)
                let path = Path(roundedRect: rect, cornerRadius: 1.6).applying(transform)
                context.fill(path, with: .color(accessBlue))
            }
        }
    }
}

struct CollapseHandle: View {
    let width: CGFloat

    var body: some View {
        Image(systemName: "chevron.up")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white.opacity(0.92))
            .frame(width: width, height: 26)
            .background(
                Capsule()
                    .fill(Color.white.opacity(0.18))
                    .overlay(Capsule().stroke(Color.white.opacity(0.32), lineWidth: 0.6))
            )
            .accessibilityLabel("收起")
    }
}

struct IslandCompact: View {
    @ObservedObject var model: IslandViewModel
    let content: IslandSlotContent

    private var count: Int {
        content.access?.attributions.filter { $0.isActive }.count ?? 0
    }

    private var hasMicrophone: Bool {
        content.access?.attributions.contains {
            $0.isActive && ($0.service == "mic" || $0.service == "microphone")
        } == true
    }

    var body: some View {
        HStack(spacing: 5) {
            if let activity = content.activity {
                ActivitySymbol(image: activityImage(model: model, activity: activity))
            } else {
                if hasMicrophone {
                    Image(systemName: "mic.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.orange)
                        .frame(width: 16, height: 16)
                } else {
                    AccessGlyph()
                        .frame(width: 16, height: 16)
                }
                if !hasMicrophone || count > 1 {
                    Text("\(count)")
                        .font(.system(size: 11, weight: .semibold))
                        .monospacedDigit()
                }
            }
        }
        .frame(width: content.isActivity ? 54 : 46, height: 26)
        .background(
            Capsule()
                .fill(capsuleColor)
                .overlay(Capsule().stroke(Color.white.opacity(0.24), lineWidth: 0.6))
        )
        .accessibilityLabel(
            content.activity.map {
                "\($0.isMediaActivity ? "媒体播放" : "实时活动")，\(model.activityDisplayName($0))"
            } ?? (hasMicrophone
                ? "麦克风正在使用，\(model.microphoneModeName)"
                : "硬件访问状态，\(count) 个应用")
        )
    }
}

private struct ActivitySymbol: View {
    let image: Image

    var body: some View {
        HStack(spacing: 5) {
            image
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 16, height: 16)
                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
            ZStack {
                Circle()
                    .stroke(.white.opacity(0.18), lineWidth: 1.4)
                Circle()
                    .trim(from: 0, to: 0.67)
                    .stroke(.white.opacity(0.34), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 14, height: 14)
        }
    }
}

struct IslandExpanded: View {
    @ObservedObject var model: IslandViewModel
    let content: IslandSlotContent

    @ViewBuilder
    var body: some View {
        switch content {
        case .activity(let activity):
            ActivityExpanded(model: model, activity: activity)
        case .hardware(let snapshot), .secondaryHardware(let snapshot):
            AccessExpanded(model: model, snapshot: snapshot)
        }
    }
}

struct AccessExpanded: View {
    @ObservedObject var model: IslandViewModel
    let snapshot: AccessSnapshot

    private var visibleAttributions: [AccessAttribution] {
        Array(snapshot.attributions.prefix(2))
    }

    private var additionalCount: Int {
        max(0, snapshot.attributions.count - visibleAttributions.count)
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(visibleAttributions.enumerated()), id: \.element.identifier) { index, attribution in
                HStack(spacing: 12) {
                    resolvedImage(
                        bundleIdentifier: attribution.bundleIdentifier,
                        previewName: attribution.displayName == "Kimi" ? "PreviewKimi" : "PreviewDoubao",
                        isPreview: model.isPreview,
                        systemName: "app.fill"
                    )
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 36, height: 36)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(attribution.displayName)
                            .font(.system(size: 13, weight: .medium))
                            .lineLimit(1)
                        Label(model.accessDescription(for: attribution.service), systemImage: "chevron.right")
                            .labelStyle(.titleAndIcon)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    if attribution.service == "mic" && !model.isPreview {
                        Button {
                            model.openMicrophoneModeSelector()
                        } label: {
                            HStack(spacing: 4) {
                                Text(model.microphoneModeName)
                                    .lineLimit(1)
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 8, weight: .semibold))
                            }
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .frame(width: 84, height: 28)
                            .background(.black.opacity(0.16), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("更改麦克风模式，当前为 \(model.microphoneModeName)")
                    } else {
                        Button {
                            model.openAttribution(attribution)
                        } label: {
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 14))
                                .foregroundStyle(.secondary)
                                .frame(width: 28, height: 28)
                                .background(.black.opacity(0.12), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("打开 \(attribution.displayName)")
                    }
                }
                .padding(.horizontal, 14)
                .frame(height: 60)
                if index < visibleAttributions.count - 1 {
                    Divider()
                        .opacity(0.25)
                        .padding(.leading, 62)
                        .padding(.trailing, 20)
                }
            }
            if additionalCount > 0 {
                Text("另有 \(additionalCount) 个活动来源")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(height: 24)
            }
        }
        .frame(
            width: 340,
            height: CGFloat(max(1, visibleAttributions.count) * 60 + (additionalCount > 0 ? 24 : 0))
        )
        .background(panelColor, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

struct ActivityExpanded: View {
    @ObservedObject var model: IslandViewModel
    var activity: LiveActivitySnapshot? = nil

    private var displayedActivity: LiveActivitySnapshot? {
        activity ?? model.state.activity
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(activityGreen)
                    .frame(width: 14, height: 14)
                    .overlay {
                        Image(systemName: "play.fill")
                            .font(.system(size: 7, weight: .bold))
                            .foregroundStyle(.white)
                    }
                Text(model.activityDisplayName(displayedActivity))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            HStack(spacing: 11) {
                activityImage(model: model, activity: displayedActivity)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 36, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                VStack(alignment: .leading, spacing: 5) {
                    Text(model.activityTitle(displayedActivity))
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                    Text(model.activitySubtitle(displayedActivity))
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(width: 125, alignment: .leading)
                Spacer(minLength: 0)
                if model.canShowPlayAction(for: displayedActivity) {
                    Button("继续播放") {
                        model.previewAction("继续播放仅属于设计预览；真实模式没有伪造这个远程操作。")
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.black)
                    .frame(width: 60, height: 24)
                    .background(activityGreen, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                } else {
                    Image(systemName: displayedActivity?.origin == .remote ? "iphone" : "macbook")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 24)
                        .accessibilityLabel(displayedActivity?.origin == .remote ? "远程来源" : "本机来源")
                }
            }
        }
        .padding(13)
        .frame(width: 300, height: 100)
        .background(panelColor, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}


/// The original demo's compact view, projected without a second SwiftUI button.
/// AppKit owns direct Touch Bar gestures so one physical tap emits one command.
struct IslandTouchBarCompactView: View {
    @ObservedObject var model: IslandViewModel
    let kind: IslandKind

    var body: some View {
        Group {
            if let content = model.state.content(for: kind) {
                if model.state.presentations[kind] == .expanded {
                    CollapseHandle(width: content.isActivity ? 54 : 46)
                } else {
                    IslandCompact(model: model, content: content)
                }
            } else {
                ZStack {
                    Capsule()
                        .fill(Color.white.opacity(0.06))
                        .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 0.5))
                    Circle()
                        .fill(Color.white.opacity(0.26))
                        .frame(width: 3.5, height: 3.5)
                }
                .frame(width: 46, height: 26)
                .accessibilityLabel("空闲胶囊槽位 \(kind.rawValue)")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
    }
}

/// Same original expanded view used by the standalone preview and real-time demo.
struct IslandTouchBarExpandedView: View {
    @ObservedObject var model: IslandViewModel
    let content: IslandSlotContent

    var body: some View {
        IslandExpanded(model: model, content: content)
            .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .top)))
            .environment(\.colorScheme, .dark)
    }
}
