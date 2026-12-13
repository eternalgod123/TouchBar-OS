//
//  BasicView.swift
//  MTMR
//
//  Created by Fedor Zaitsev on 3/29/20.
//  Copyright © 2020 Anton Palgunov. All rights reserved.
//

import Foundation


class BasicView: NSCustomTouchBarItem, NSGestureRecognizerDelegate {
    var twofingers: NSPanGestureRecognizer!
    var threefingers: NSPanGestureRecognizer!
    var fourfingers: NSPanGestureRecognizer!
    var swipeItems: [SwipeItem] = []
    var prevPositions: [Int: CGFloat] = [2:0, 3:0, 4:0]

    // legacy gesture positions
    // by legacy I mean gestures to increse/decrease volume/brigtness which can be checked from app menu
    var legacyPrevPositions: [Int: CGFloat] = [2:0, 3:0, 4:0]
    var legacyGesturesEnabled = false {
        didSet { updateMultiFingerGestureState() }
    }
    private weak var centerClusterStack: NSStackView?
    private var appearanceToken: UUID?

    deinit {
        if let appearanceToken {
            TouchBarAppearanceManager.shared.removeObserver(appearanceToken)
        }
    }

    init(identifier: NSTouchBarItem.Identifier, items: [NSTouchBarItem], swipeItems: [SwipeItem]) {
        super.init(identifier: identifier)
        self.swipeItems = swipeItems
        let container = NSView(frame: NSRect(x: 0, y: 0, width: TouchBarGeometry.physicalEscapePanel, height: TouchBarMetrics.height))
        let wallpaperView = TouchBarWallpaperView(frame: container.bounds)
        wallpaperView.translatesAutoresizingMaskIntoConstraints = false
        let brightnessOverlay = TouchBarBrightnessOverlayView(frame: container.bounds)
        brightnessOverlay.translatesAutoresizingMaskIntoConstraints = false

        let views = items.compactMap { $0.view }
        let stackView = NSStackView(views: views)
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.spacing = TouchBarMetrics.itemSpacing
        stackView.orientation = .horizontal

        container.addSubview(wallpaperView)
        container.addSubview(stackView)
        container.addSubview(brightnessOverlay)
        NSLayoutConstraint.activate([
            wallpaperView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            wallpaperView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            wallpaperView.topAnchor.constraint(equalTo: container.topAnchor),
            wallpaperView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            stackView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            stackView.topAnchor.constraint(equalTo: container.topAnchor),
            stackView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            brightnessOverlay.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            brightnessOverlay.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            brightnessOverlay.topAnchor.constraint(equalTo: container.topAnchor),
            brightnessOverlay.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        view = container

        installGestures()
    }

    static var dockFlankSpacing: CGFloat {
        CGFloat(TouchBarAppearanceManager.shared.settings.dockCapsuleSpacing)
    }

    /// Places the center item (optionally flanked tightly by Dynamic Island capsules)
    /// in the space between the left and right utility groups.
    /// Existing callers omitting centerLeadingItems/centerTrailingItems remain fully compatible.
    init(
        identifier: NSTouchBarItem.Identifier,
        leftItems: [NSTouchBarItem],
        centerLeadingItems: [NSTouchBarItem] = [],
        centerItem: NSTouchBarItem,
        centerTrailingItems: [NSTouchBarItem] = [],
        rightItems: [NSTouchBarItem],
        swipeItems: [SwipeItem]
    ) {
        super.init(identifier: identifier)
        self.swipeItems = swipeItems

        let container = NSView(frame: NSRect(x: 0, y: 0, width: TouchBarGeometry.physicalEscapePanel, height: TouchBarMetrics.height))
        let leftStack = NSStackView(views: leftItems.compactMap { $0.view })
        let rightStack = NSStackView(views: rightItems.compactMap { $0.view })
        guard let centerView = centerItem.view else {
            view = container
            installGestures()
            return
        }
        var centerSize = centerView.frame.size
        // Dock 居中：frame 此时还未布局，宽度为 0，改取内容实际尺寸
        if let dock = centerItem as? AppScrubberTouchBarItem {
            centerSize = dock.contentFittingSize
        }

        leftStack.translatesAutoresizingMaskIntoConstraints = false
        leftStack.orientation = .horizontal
        leftStack.spacing = TouchBarMetrics.stackSpacing
        leftStack.detachesHiddenViews = true
        leftStack.setContentCompressionResistancePriority(.required, for: .horizontal)
        rightStack.translatesAutoresizingMaskIntoConstraints = false
        rightStack.orientation = .horizontal
        rightStack.spacing = TouchBarMetrics.stackSpacing
        rightStack.detachesHiddenViews = true
        rightStack.setContentCompressionResistancePriority(.required, for: .horizontal)
        centerView.translatesAutoresizingMaskIntoConstraints = false

        let leadingFlankViews = centerLeadingItems.compactMap { $0.view }
        let trailingFlankViews = centerTrailingItems.compactMap { $0.view }
        let hasFlankingCapsules = !leadingFlankViews.isEmpty || !trailingFlankViews.isEmpty

        let centerHostView: NSView
        if hasFlankingCapsules {
            let cluster = NSStackView(views: leadingFlankViews + [centerView] + trailingFlankViews)
            cluster.translatesAutoresizingMaskIntoConstraints = false
            cluster.orientation = .horizontal
            cluster.alignment = .centerY
            cluster.spacing = Self.dockFlankSpacing
            cluster.detachesHiddenViews = true
            cluster.setContentHuggingPriority(.defaultHigh, for: .horizontal)
            cluster.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            centerClusterStack = cluster
            appearanceToken = TouchBarAppearanceManager.shared.observe { [weak self] next in
                self?.centerClusterStack?.spacing = CGFloat(next.dockCapsuleSpacing)
                self?.view.needsLayout = true
            }
            centerHostView = cluster
        } else {
            centerHostView = centerView
        }

        let wallpaperView = TouchBarWallpaperView(frame: container.bounds)
        wallpaperView.translatesAutoresizingMaskIntoConstraints = false
        let brightnessOverlay = TouchBarBrightnessOverlayView(frame: container.bounds)
        brightnessOverlay.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(wallpaperView)
        container.addSubview(leftStack)
        container.addSubview(centerHostView)
        container.addSubview(rightStack)
        container.addSubview(brightnessOverlay)

        let middleGap = NSLayoutGuide()
        container.addLayoutGuide(middleGap)
        let centerX = centerHostView.centerXAnchor.constraint(equalTo: middleGap.centerXAnchor)
        centerX.priority = .defaultHigh
        var constraints = [
            container.widthAnchor.constraint(equalToConstant: TouchBarGeometry.physicalEscapePanel),
            container.heightAnchor.constraint(equalToConstant: TouchBarMetrics.height),
            wallpaperView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            wallpaperView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            wallpaperView.topAnchor.constraint(equalTo: container.topAnchor),
            wallpaperView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            brightnessOverlay.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            brightnessOverlay.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            brightnessOverlay.topAnchor.constraint(equalTo: container.topAnchor),
            brightnessOverlay.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            leftStack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            leftStack.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            rightStack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            rightStack.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            middleGap.leadingAnchor.constraint(equalTo: leftStack.trailingAnchor, constant: 8),
            middleGap.trailingAnchor.constraint(equalTo: rightStack.leadingAnchor, constant: -8),
            centerView.heightAnchor.constraint(equalToConstant: max(30, centerSize.height)),
            centerX,
            centerHostView.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            centerHostView.leadingAnchor.constraint(greaterThanOrEqualTo: middleGap.leadingAnchor),
            centerHostView.trailingAnchor.constraint(lessThanOrEqualTo: middleGap.trailingAnchor),
            centerHostView.widthAnchor.constraint(lessThanOrEqualTo: middleGap.widthAnchor),
        ]
        if hasFlankingCapsules {
            constraints.append(centerHostView.heightAnchor.constraint(equalToConstant: TouchBarMetrics.height))
        }
        // Dock 的宽度由其 autoResize 自管理（应用启动/退出时动态变化），不钉死
        if !(centerItem is AppScrubberTouchBarItem) {
            constraints.append(centerView.widthAnchor.constraint(equalToConstant: centerSize.width))
        }
        NSLayoutConstraint.activate(constraints)

        view = container
        installGestures()
    }

    private func installGestures() {
        twofingers = NSPanGestureRecognizer(target: self, action: #selector(twofingersHandler(_:)))
        twofingers.numberOfTouchesRequired = 2
        twofingers.allowedTouchTypes = .direct
        twofingers.delegate = self
        view.addGestureRecognizer(twofingers)

        threefingers = NSPanGestureRecognizer(target: self, action: #selector(threefingersHandler(_:)))
        threefingers.numberOfTouchesRequired = 3
        threefingers.allowedTouchTypes = .direct
        threefingers.delegate = self
        view.addGestureRecognizer(threefingers)

        fourfingers = NSPanGestureRecognizer(target: self, action: #selector(fourfingersHandler(_:)))
        fourfingers.numberOfTouchesRequired = 4
        fourfingers.allowedTouchTypes = .direct
        fourfingers.delegate = self
        view.addGestureRecognizer(fourfingers)

        updateMultiFingerGestureState()
    }

    private func updateMultiFingerGestureState() {
        let hasTwo = legacyGesturesEnabled || swipeItems.contains(where: { $0.fingers == 2 })
        let hasThree = legacyGesturesEnabled || swipeItems.contains(where: { $0.fingers == 3 })
        let hasFour = swipeItems.contains(where: { $0.fingers == 4 })
        twofingers?.isEnabled = hasTwo
        threefingers?.isEnabled = hasThree
        fourfingers?.isEnabled = hasFour
    }

    func gestureRecognizer(_ gestureRecognizer: NSGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: NSGestureRecognizer) -> Bool {
        return true
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func gestureHandler(position: CGFloat, fingers: Int, state: NSGestureRecognizer.State) {
        switch state {
        case .began:
            prevPositions[fingers] = position
            legacyPrevPositions[fingers] = position
        case .changed:
            if self.legacyGesturesEnabled {
                if fingers == 2 {
                    let prevPos = legacyPrevPositions[fingers]!
                    if ((position - prevPos) > 10) || ((prevPos - position) > 10) {
                        if position > prevPos {
                            HIDPostAuxKey(NX_KEYTYPE_SOUND_UP)
                        } else if position < prevPos {
                            HIDPostAuxKey(NX_KEYTYPE_SOUND_DOWN)
                        }
                        legacyPrevPositions[fingers] = position
                    }
                }
                if fingers == 3 {
                    let prevPos = legacyPrevPositions[fingers]!
                    if ((position - prevPos) > 15) || ((prevPos - position) > 15) {
                        if position > prevPos {
                            HIDPostAuxKey(NX_KEYTYPE_BRIGHTNESS_UP)
                        } else if position < prevPos {
                            HIDPostAuxKey(NX_KEYTYPE_BRIGHTNESS_DOWN)
                        }
                        legacyPrevPositions[fingers] = position
                    }
                }
            }
        case .ended:
            print("gesture ended \(position - prevPositions[fingers]!) \(fingers)")
            for item in swipeItems {
                item.processEvent(offset: position - prevPositions[fingers]!, fingers: fingers)
            }
        default:
            break
        }
    }

    @objc func twofingersHandler(_ sender: NSGestureRecognizer?) {
        let position = (sender?.location(in: sender?.view).x)!
        self.gestureHandler(position: position, fingers: 2, state: sender!.state)
    }

    @objc func threefingersHandler(_ sender: NSGestureRecognizer?) {
        let position = (sender?.location(in: sender?.view).x)!
        self.gestureHandler(position: position, fingers: 3, state: sender!.state)
    }

    @objc func fourfingersHandler(_ sender: NSGestureRecognizer?) {
        let position = (sender?.location(in: sender?.view).x)!
        self.gestureHandler(position: position, fingers: 4, state: sender!.state)
    }
}
