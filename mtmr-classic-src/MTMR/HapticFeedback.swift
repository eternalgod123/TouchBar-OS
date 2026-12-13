//
//  HapticFeedback.swift
//  MTMR
//
//  Created by Anton Palgunov on 09/04/2018.
//  Copyright © 2018 Anton Palgunov. All rights reserved.
//

import Cocoa
import IOKit

/// Low-latency, non-blocking Force Touch haptic feedback engine for Touch Bar controls.
/// Improvements over upstream MTMR:
/// 1) Dedicated `.userInteractive` serial queue — never blocks the main UI thread on IOKit IPC.
/// 2) Keeps the Force Touch actuator persistently open (warm) with automatic wake/error recovery
///    instead of calling `MTActuatorOpen` + `MTActuatorClose` on every single tap.
/// 3) Semantic-aware intensity matrix combining touch intent (`.click`, `.weak`, `.back`, `.strong`)
///    with user strength preference (`1` light / `2` medium / `3` strong).
/// 4) 18 ms coalescing debounce preventing muddy double-thumps from overlapping gesture recognizers.
/// 5) Graceful `NSHapticFeedbackManager` fallback if the private actuator is unavailable.
class HapticFeedback {

    private let fallbackDeviceIDs: [UInt64] = [
        0x200_0000_0100_0000,   // MacBook Pro 2016/2017
        0x300_0000_8050_0000,   // MacBook Pro 2019/2018
        0x200_0000_0000_0024,   // MacBook Pro (13-inch, M1, 2020)
        0x200_0000_0000_0023    // MacBook Pro M1 13-Inch 2020 with 1tb
    ]

    enum HapticType: Int32, CaseIterable {
        case back = 1
        case click = 2
        case weak = 3
        case medium = 4
        case weakMedium = 5
        case strong = 6
        case reserved1 = 15
        case reserved2 = 16
    }

    struct HapticPulseStep: Equatable {
        let actuationID: Int32
        let delayMs: Int
    }

    static var instance = HapticFeedback()

    private let queue = DispatchQueue(label: "com.mtmr.haptic.actuator", qos: .userInteractive)
    private var actuatorRef: CFTypeRef?
    private var isOpen = false
    private var lastFireTimestamp: CFAbsoluteTime = 0
    private var lastFireType: HapticType?
    private var wakeObserver: NSObjectProtocol?

    private init() {
        queue.async { [weak self] in
            self?.recreateAndOpenLocked()
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.queue.async {
                self?.recreateAndOpenLocked()
            }
        }
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("local.mtmr.studio.preview-haptic"),
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.tap(type: .click, force: true)
        }
    }

    deinit {
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
        queue.sync {
            if let ref = actuatorRef {
                if isOpen { _ = MTActuatorClose(ref) }
                actuatorRef = nil
                isOpen = false
            }
        }
    }

    /// Maps semantic touch intent + user strength (1=light, 2=medium, 3=strong) to Force Touch actuation ID.
    static func resolveActuationID(for type: HapticType, strength: Int) -> Int32 {
        let clampedStrength = max(1, min(3, strength))
        switch type {
        case .back:
            // Feather-light mechanical release / dismiss tick
            return clampedStrength == 3 ? HapticType.weak.rawValue : HapticType.back.rawValue
        case .weak:
            // Subtle scrubber / hover / soft feedback tick
            switch clampedStrength {
            case 1: return HapticType.back.rawValue
            case 3: return HapticType.weakMedium.rawValue
            default: return HapticType.weak.rawValue
            }
        case .strong:
            // Firm confirmation for long-press actions
            return clampedStrength == 1 ? HapticType.medium.rawValue : HapticType.strong.rawValue
        case .click, .medium, .weakMedium, .reserved1, .reserved2:
            // Standard crisp Touch Bar button press
            switch clampedStrength {
            case 1: return HapticType.weak.rawValue
            case 3: return HapticType.strong.rawValue
            default: return HapticType.medium.rawValue
            }
        }
    }

    private func discoverDeviceIDs() -> [UInt64] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleMultitouchDevice"), &iterator) == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(iterator) }

        var ids: [UInt64] = []
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            if let prop = IORegistryEntryCreateCFProperty(service, "Multitouch ID" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue(),
               let number = prop as? NSNumber {
                ids.append(number.uint64Value)
            }
        }
        return ids
    }

    private func recreateAndOpenLocked() {
        if let existing = actuatorRef {
            if isOpen { _ = MTActuatorClose(existing) }
            actuatorRef = nil
            isOpen = false
        }

        var candidates = discoverDeviceIDs()
        for id in fallbackDeviceIDs where !candidates.contains(id) { candidates.append(id) }

        for deviceID in candidates {
            guard let actuator = MTActuatorCreateFromDeviceID(deviceID)?.takeRetainedValue() else { continue }
            if MTActuatorOpen(actuator) == kIOReturnSuccess {
                actuatorRef = actuator
                isOpen = true
                return
            }
        }
    }

    private func actuateLocked(actuationID: Int32) -> Bool {
        if actuatorRef == nil || !isOpen || !MTActuatorIsOpen(actuatorRef!) {
            recreateAndOpenLocked()
        }
        guard let ref = actuatorRef else { return false }
        if MTActuatorActuate(ref, actuationID, 0, 0, 0) == kIOReturnSuccess {
            return true
        }
        // Single automatic recovery pass (e.g. immediately after macOS wake or HID reset)
        recreateAndOpenLocked()
        guard let retryRef = actuatorRef else { return false }
        return MTActuatorActuate(retryRef, actuationID, 0, 0, 0) == kIOReturnSuccess
    }

    /// Scheme B: Resolves multi-pulse Force Touch hardware waveform for realistic mechanical / crisp key feel.
    static func resolveWaveform(
        for type: HapticType,
        strength: Int,
        preset: String,
        customPrimary: Int = 6,
        customSecondary: Int = 3,
        customDelayMs: Int = 14
    ) -> [HapticPulseStep] {
        guard type == .click else {
            return [HapticPulseStep(actuationID: resolveActuationID(for: type, strength: strength), delayMs: 0)]
        }
        let clampedStrength = max(1, min(3, strength))
        switch preset {
        case "mechanical":
            // Crisp dual-stage mechanical switch snap (0ms strike + 14ms tactile rebound)
            let p1 = resolveActuationID(for: .click, strength: clampedStrength)
            let p2: Int32 = clampedStrength >= 2 ? HapticType.weak.rawValue : HapticType.back.rawValue
            return [HapticPulseStep(actuationID: p1, delayMs: 0), HapticPulseStep(actuationID: p2, delayMs: 14)]
        case "overclocked":
            // Dual-peak reinforced crisp strike within Force Touch firmware safety limits
            return [
                HapticPulseStep(actuationID: HapticType.strong.rawValue, delayMs: 0),
                HapticPulseStep(actuationID: HapticType.weakMedium.rawValue, delayMs: 9),
            ]
        case "dial":
            // Silky rotary detent micro-tick
            return [HapticPulseStep(actuationID: HapticType.weak.rawValue, delayMs: 0)]
        case "custom":
            let p1 = Int32(max(1, min(6, customPrimary)))
            var steps = [HapticPulseStep(actuationID: p1, delayMs: 0)]
            if customSecondary > 0 {
                let p2 = Int32(max(1, min(6, customSecondary)))
                let delay = max(6, min(35, customDelayMs))
                steps.append(HapticPulseStep(actuationID: p2, delayMs: delay))
            }
            return steps
        default:
            return [HapticPulseStep(actuationID: resolveActuationID(for: .click, strength: clampedStrength), delayMs: 0)]
        }
    }

    func tap(type: HapticType, force: Bool = false) {
        if type != .back && !force {
            ClickSound.shared.play()
        }
        guard force || AppSettings.hapticFeedbackState else { return }

        let steps = Self.resolveWaveform(
            for: type,
            strength: AppSettings.hapticStrength,
            preset: AppSettings.hapticWaveform,
            customPrimary: AppSettings.hapticCustomPrimaryID,
            customSecondary: AppSettings.hapticCustomSecondaryID,
            customDelayMs: AppSettings.hapticCustomDelayMs
        )

        queue.async { [weak self] in
            guard let self else { return }
            let now = CFAbsoluteTimeGetCurrent()
            if !force {
                let minGap: CFAbsoluteTime = (type == .back && self.lastFireType != .back) ? 0.008 : 0.018
                if now - self.lastFireTimestamp < minGap {
                    return
                }
            }
            self.lastFireTimestamp = now
            self.lastFireType = type

            guard let first = steps.first else { return }
            let firedFirst = self.actuateLocked(actuationID: first.actuationID)
            if !firedFirst {
                DispatchQueue.main.async {
                    let pattern: NSHapticFeedbackManager.FeedbackPattern = (type == .weak || type == .back) ? .alignment : .generic
                    NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
                }
                return
            }
            for step in steps.dropFirst() {
                self.queue.asyncAfter(deadline: .now() + .milliseconds(step.delayMs)) { [weak self] in
                    _ = self?.actuateLocked(actuationID: step.actuationID)
                }
            }
        }
    }
}
