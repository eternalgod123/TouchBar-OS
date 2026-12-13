//
//  TouchBarItems.swift
//  MTMR
//
//  Created by Anton Palgunov on 18/03/2018.
//  Copyright © 2018 Anton Palgunov. All rights reserved.
//

import Cocoa

struct ItemAction {
    typealias TriggerClosure = (() -> Void)?
    
    let trigger: Action.Trigger
    let closure: TriggerClosure
    
    init(trigger: Action.Trigger, _ closure: TriggerClosure) {
        self.trigger = trigger
        self.closure = closure
    }
}

class CustomButtonTouchBarItem: NSCustomTouchBarItem, NSGestureRecognizerDelegate, TouchBarPreviewSource {
    let previewChanges = PreviewChanges()
    private lazy var emptyOutputWidth = view.widthAnchor.constraint(equalToConstant: 0)
    var hidesEmptyOutput = false {
        didSet {
            guard oldValue != hidesEmptyOutput else { return }
            emptyOutputWidth.isActive = hidesEmptyOutput
            previewChanges.send()
        }
    }
    
    var actions: [ItemAction] = [] {
        didSet {
            multiClick.isDoubleClickEnabled = actions.filter({ $0.trigger == .doubleTap }).count > 0
            multiClick.isTripleClickEnabled = actions.filter({ $0.trigger == .tripleTap }).count > 0
            longClick.isEnabled = actions.filter({ $0.trigger == .longTap }).count > 0
        }
    }
    var finishViewConfiguration: ()->() = {}
    
    private var button: NSButton!
    private var longClick: LongPressGestureRecognizer!
    private var multiClick: MultiClickGestureRecognizer!

    init(identifier: NSTouchBarItem.Identifier, title: String) {
        attributedTitle = title.defaultTouchbarAttributedString

        super.init(identifier: identifier)
        button = CustomHeightButton(title: title, target: nil, action: nil)

        longClick = LongPressGestureRecognizer(target: self, action: #selector(handleGestureLong))
        longClick.isEnabled = false
        longClick.allowedTouchTypes = .direct
        longClick.delegate = self
        longClick.onRecognized = { [weak self] in
            self?.multiClick.suppressNextEnd()
        }
        
        multiClick = MultiClickGestureRecognizer(
            target: self,
            action: #selector(handleGestureSingleTap),
            doubleAction: #selector(handleGestureDoubleTap),
            tripleAction: #selector(handleGestureTripleTap)
        )
        multiClick.allowedTouchTypes = .direct
        multiClick.delegate = self
        multiClick.isDoubleClickEnabled = false
        multiClick.isTripleClickEnabled = false

        reinstallButton()
        button.attributedTitle = attributedTitle
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var isBordered: Bool = true {
        didSet {
            reinstallButton()
            if oldValue != isBordered { previewChanges.send() }
        }
    }

    var backgroundColor: NSColor? {
        didSet {
            reinstallButton()
            if oldValue != backgroundColor { previewChanges.send() }
        }
    }

    var title: String {
        get {
            return attributedTitle.string
        }
        set {
            attributedTitle = newValue.defaultTouchbarAttributedString
        }
    }

    /// The hourglass set by `showLoadingPlaceholder()`; removed again by the first non-empty title.
    private var loadingImage: NSImage?

    var attributedTitle: NSAttributedString {
        didSet {
            // Only drop the image if it is still the placeholder: widgets such as CPU replace it with their
            // own icon before their first value arrives.
            if let placeholder = loadingImage, attributedTitle.length > 0 {
                loadingImage = nil
                if image === placeholder { image = nil }
            }
            button?.imagePosition = attributedTitle.length > 0 ? .imageLeading : .imageOnly
            button?.attributedTitle = attributedTitle.touchBarTruncatingTitle
            if previewChanges.observer != nil, !oldValue.isEqual(to: attributedTitle) { previewChanges.send() }
        }
    }

    var image: NSImage? {
        didSet {
            // Borderless (.inline) buttons draw template images grey and bordered ones white, and
            // contentTintColor does not change that on the Touch Bar (checked on an M1). Pre-tinting keeps
            // the outline icons white everywhere, e.g. on the borderless DnD / Dark Mode / Night Shift items.
            button.image = image.map { $0.isTemplate ? IconLibrary.tinted($0, color: .white) : $0 }
            previewChanges.send()
        }
    }

    private func reinstallButton() {
        let title = button.attributedTitle
        let image = button.image
        installCell(on: button)
        button.attributedTitle = title
        button.imagePosition = title.length > 0 ? .imageLeading : .imageOnly
        button.image = image
        view = button
        if !view.gestureRecognizers.contains(where: { $0 === longClick }) {
            view.addGestureRecognizer(longClick)
        }
        if !view.gestureRecognizers.contains(where: { $0 === multiClick }) {
            view.addGestureRecognizer(multiClick)
        }
        finishViewConfiguration()
    }

    func applyAppearance(to mirror: NSButton) {
        mirror.appearance = button.window == nil ? TouchBarMetrics.appearance : button.effectiveAppearance
        if !(mirror.cell is CustomButtonCell) || mirror.bezelColor != backgroundColor ||
            mirror.isBordered != (backgroundColor != nil || isBordered) {
            installCell(on: mirror)
        }
        if mirror.controlSize != button.controlSize { mirror.controlSize = button.controlSize }
        if mirror.font != button.font { mirror.font = button.font }
        mirror.attributedTitle = button.attributedTitle
        mirror.imagePosition = button.imagePosition
        mirror.image = button.image
    }

    private func installCell(on button: NSButton) {
        let cell = CustomButtonCell(parentItem: self)
        button.cell = cell
        cell.lineBreakMode = .byTruncatingTail
        if let color = backgroundColor {
            cell.isBordered = true
            button.bezelColor = color
            button.bezelStyle = .rounded
            cell.backgroundColor = color
        } else {
            button.bezelColor = nil
            cell.backgroundColor = nil
            button.isBordered = isBordered
            button.bezelStyle = isBordered ? .rounded : .inline
        }
        button.imageScaling = .scaleNone
        button.imageHugsTitle = true
        button.contentTintColor = .white
    }

    func gestureRecognizer(_ gestureRecognizer: NSGestureRecognizer, shouldRequireFailureOf otherGestureRecognizer: NSGestureRecognizer) -> Bool {
        // Never block button taps on parent pan/scroll/multi-finger recognizers (prevents dead touches & lag).
        return false
    }

    func gestureRecognizer(_ gestureRecognizer: NSGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: NSGestureRecognizer) -> Bool {
        return true
    }
    
    func callActions(for trigger: Action.Trigger) {
        let itemActions = self.actions.filter { $0.trigger == trigger }
        for itemAction in itemActions {
            itemAction.closure?()
        }
    }
    
    @objc func handleGestureSingleTap() {
        callActions(for: .singleTap)
    }
    
    @objc func handleGestureDoubleTap() {
        callActions(for: .doubleTap)
    }
    
    @objc func handleGestureTripleTap() {
        callActions(for: .tripleTap)
    }

    @objc func handleGestureLong(gr: NSPressGestureRecognizer) {
        switch gr.state {
        case .possible: // tiny hack because we're calling action manually
            callActions(for: .longTap)
            break
        default:
            break
        }
    }
}

class CustomHeightButton: NSButton {
    override var intrinsicContentSize: NSSize {
        var size = super.intrinsicContentSize
        size.height = TouchBarMetrics.height
        return size
    }
}

class CustomButtonCell: NSButtonCell {
    weak var parentItem: CustomButtonTouchBarItem?

    init(parentItem: CustomButtonTouchBarItem) {
        super.init(textCell: "")
        self.parentItem = parentItem
    }

    override func highlight(_ flag: Bool, withFrame cellFrame: NSRect, in controlView: NSView) {
        super.highlight(flag, withFrame: cellFrame, in: controlView)
        if !isBordered {
            if flag {
                setAttributedTitle(attributedTitle, withColor: .lightGray)
            } else if let parentItem = self.parentItem {
                attributedTitle = parentItem.attributedTitle.touchBarTruncatingTitle
            }
        }
    }
    
    required init(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setAttributedTitle(_ title: NSAttributedString, withColor color: NSColor) {
        let attrTitle = NSMutableAttributedString(attributedString: title)
        attrTitle.addAttributes([.foregroundColor: color], range: NSRange(location: 0, length: attrTitle.length))
        attributedTitle = attrTitle
    }
}

// Thanks to https://stackoverflow.com/a/49843893
final class MultiClickGestureRecognizer: NSClickGestureRecognizer {

    private let _action: Selector
    private let _doubleAction: Selector
    private let _tripleAction: Selector
    private var _clickCount: Int = 0
    
    public var isDoubleClickEnabled = true
    public var isTripleClickEnabled = true

    override var action: Selector? {
        get {
            return nil /// prevent base class from performing any actions
        } set {
            if newValue != nil { // if they are trying to assign an actual action
                fatalError("Only use init(target:action:doubleAction) for assigning actions")
            }
        }
    }

    required init(target: AnyObject, action: Selector, doubleAction: Selector, tripleAction: Selector) {
        _action = action
        _doubleAction = doubleAction
        _tripleAction = tripleAction
        super.init(target: target, action: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(target:action:doubleAction:tripleAction) is only support atm")
    }
    
    private var _hasActiveSingleTouch = false
    private var _suppressedByLongPress = false
    private var _touchStartPoint: NSPoint = .zero
    private var _lastTriggerTime: CFAbsoluteTime = 0

    func suppressNextEnd() {
        _suppressedByLongPress = true
        _hasActiveSingleTouch = false
    }

    override func reset() {
        super.reset()
        _hasActiveSingleTouch = false
        _suppressedByLongPress = false
    }

    private func activeDirectTouches(in event: NSEvent, view: NSView) -> [NSTouch] {
        event.touches(matching: .any, in: view).filter {
            $0.phase == .began || $0.phase == .moved || $0.phase == .stationary
        }
    }

    override func touchesBegan(with event: NSEvent) {
        _suppressedByLongPress = false
        if let view {
            let touches = activeDirectTouches(in: event, view: view)
            if touches.count == 1, let first = touches.first {
                _hasActiveSingleTouch = true
                _touchStartPoint = first.location(in: view)
            } else {
                _hasActiveSingleTouch = false
            }
        } else {
            _hasActiveSingleTouch = false
        }
        super.touchesBegan(with: event)
    }

    override func touchesMoved(with event: NSEvent) {
        if _hasActiveSingleTouch, let view {
            let touching = activeDirectTouches(in: event, view: view)
            if touching.count != 1 {
                _hasActiveSingleTouch = false
            } else if let touch = touching.first {
                let p = touch.location(in: view)
                // Only cancel on horizontal X travel (> 16 pt, e.g. scrolling Dock).
                // Never cancel on vertical Y fingertip roll on a 30 pt Touch Bar!
                if abs(p.x - _touchStartPoint.x) > 16.0 {
                    _hasActiveSingleTouch = false
                }
            }
        }
        super.touchesMoved(with: event)
    }

    override func touchesCancelled(with event: NSEvent) {
        _hasActiveSingleTouch = false
        _suppressedByLongPress = false
        super.touchesCancelled(with: event)
    }

    override func touchesEnded(with event: NSEvent) {
        let wasSingleTouch = _hasActiveSingleTouch && !_suppressedByLongPress
        _hasActiveSingleTouch = false
        _suppressedByLongPress = false
        super.touchesEnded(with: event)

        guard wasSingleTouch, let view else { return }
        // Generous Touch Bar lift tolerance: prevent slide-off false triggers without rejecting natural taps.
        if let endTouch = event.touches(matching: .ended, in: view).first {
            let endPoint = endTouch.location(in: view)
            let hitBounds = view.bounds.insetBy(dx: -12.0, dy: -24.0)
            guard hitBounds.contains(endPoint),
                  abs(endPoint.x - _touchStartPoint.x) <= 18.0 else {
                return
            }
        }

        // Coalesce accidental bounce within 55ms on single-tap-only buttons
        let now = CFAbsoluteTimeGetCurrent()
        if !(isDoubleClickEnabled || isTripleClickEnabled) && (now - _lastTriggerTime) < 0.055 {
            return
        }
        _lastTriggerTime = now

        HapticFeedback.instance.tap(type: .click)
        if AppSettings.hapticReleaseState {
            HapticFeedback.instance.tap(type: .back)
        }
        _clickCount += 1
        
        var delayThreshold: TimeInterval // fine tune this as needed
        
        guard isDoubleClickEnabled || isTripleClickEnabled else {
            _clickCount = 0
            // Dispatch asynchronously so AppKit finishes touchesEnded BEFORE a group/overlay swaps the Touch Bar!
            let targetObj = target
            let actionSel = _action
            DispatchQueue.main.async {
                _ = targetObj?.perform(actionSel)
            }
            return
        }
        
        if (isTripleClickEnabled) {
            delayThreshold = 0.4
            perform(#selector(_resetAndPerformActionIfNecessary), with: nil, afterDelay: delayThreshold)
            if _clickCount == 3 {
                _ = target?.perform(_tripleAction)
            }
        } else {
            delayThreshold = 0.3
            perform(#selector(_resetAndPerformActionIfNecessary), with: nil, afterDelay: delayThreshold)
            if _clickCount == 2 {
                _ = target?.perform(_doubleAction)
            }
        }
    }

    @objc private func _resetAndPerformActionIfNecessary() {
        if _clickCount == 1 {
            _ = target?.perform(_action)
        }
        if isTripleClickEnabled && _clickCount == 2 {
            _ = target?.perform(_doubleAction)
        }
        _clickCount = 0
    }
}

class LongPressGestureRecognizer: NSPressGestureRecognizer {
    var recognizeTimeout = 0.45
    var onRecognized: (() -> Void)?
    private var timer: Timer?
    private var startPoint: NSPoint = .zero
    
    override func touchesBegan(with event: NSEvent) {
        timerInvalidate()
        guard let view else { super.touchesBegan(with: event); return }
        let touches = event.touches(matching: .touching, in: view)
        if touches.count == 1, let first = touches.first { // to prevent it for built-in two/three-finger gestures
            startPoint = first.location(in: view)
            timer = Timer.scheduledTimer(timeInterval: recognizeTimeout, target: self, selector: #selector(self.onTimer), userInfo: nil, repeats: false)
        }
        
        super.touchesBegan(with: event)
    }
    
    override func touchesMoved(with event: NSEvent) {
        if let view, let first = event.touches(matching: .touching, in: view).first {
            let p = first.location(in: view)
            if hypot(p.x - startPoint.x, p.y - startPoint.y) > 7.0 {
                timerInvalidate()
            }
        } else {
            timerInvalidate()
        }
        super.touchesMoved(with: event)
    }
    
    override func touchesCancelled(with event: NSEvent) {
        timerInvalidate()
        super.touchesCancelled(with: event)
    }
    
    override func touchesEnded(with event: NSEvent) {
        timerInvalidate()
        super.touchesEnded(with: event)
    }
    
    private func timerInvalidate() {
        if let timer = timer {
            timer.invalidate()
            self.timer = nil
        }
    }
    
    @objc private func onTimer() {
        onRecognized?()
        if let target = self.target, let action = self.action {
            target.performSelector(onMainThread: action, with: self, waitUntilDone: false)
            HapticFeedback.instance.tap(type: .strong)
        }
    }
    
    deinit {
        timerInvalidate()
    }
}

extension IconLibrary {
    // Lives here, not in IconLibrary.swift, because it needs `defaultTouchbarAttributedString` and the
    // unit-test target compiles IconLibrary.swift without this file.
    /// Icon followed by `text` in the standard Touch Bar text style; `fallbackText` stands in for the icon
    /// while its asset is missing (the previous emoji).
    static func title(icon name: String, fallbackText: String, text: String = "") -> NSAttributedString {
        let styled = (fallbackText + text).defaultTouchbarAttributedString
        let attributes = styled.attributes(at: 0, effectiveRange: nil)
        guard let font = attributes[.font] as? NSFont,
            let inline = inlineIcon(name, color: .white, font: font) else { return styled }
        let result = NSMutableAttributedString(attributedString: inline)
        result.addAttributes(attributes, range: NSRange(location: 0, length: result.length))
        result.append(NSAttributedString(string: text, attributes: attributes))
        result.setAlignment(.center, range: NSRange(location: 0, length: result.length))
        return result
    }
}

extension CustomButtonTouchBarItem {
    /// The "loading" hourglass shown until an item has its first value: the hourglass icon, or the
    /// "⏳" emoji passed to `init` while that icon asset is missing.
    func showLoadingPlaceholder() {
        // As the button image rather than an inline attachment: alone in a title the attachment sat low and
        // small (it is aligned to the text baseline), while button images are centred like every other icon.
        // Items that already show their own icon (CPU) get the hourglass inline next to it instead.
        guard image == nil, let hourglass = IconLibrary.image(named: "hourglass") else {
            attributedTitle = IconLibrary.title(icon: "hourglass", fallbackText: "⏳")
            return
        }
        attributedTitle = NSAttributedString(string: "")
        image = hourglass
        loadingImage = hourglass
    }
}

extension String {
    var defaultTouchbarAttributedString: NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byTruncatingTail
        return NSAttributedString(string: self, attributes: [.foregroundColor: NSColor.white,
            .font: NSFont.systemFont(ofSize: 15), .baselineOffset: 1, .paragraphStyle: paragraph])
    }
}

private extension NSAttributedString {
    /// Script output can supply its own paragraph styles, fonts, colors and explicit newlines.
    var touchBarTruncatingTitle: NSAttributedString {
        var result: NSMutableAttributedString?
        enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: length)) { value, range, _ in
            let style = value as? NSParagraphStyle ?? .default
            guard style.lineBreakMode != .byTruncatingTail else { return }
            let paragraph = style.mutableCopy() as! NSMutableParagraphStyle
            if value == nil { paragraph.alignment = .center }
            paragraph.lineBreakMode = .byTruncatingTail
            if result == nil { result = NSMutableAttributedString(attributedString: self) }
            result?.addAttribute(.paragraphStyle, value: paragraph, range: range)
        }
        return result ?? self
    }
}
