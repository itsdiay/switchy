import ApplicationServices
import AppKit
import CoreGraphics
import Foundation
import SwitchyWatcherCore

struct AXActivation {
    var success: Bool
    var method: String
    var detail: String
    var label: String
}

enum AX {
    static func trusted(prompt: Bool) -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    static func copyAttribute(_ element: AXUIElement, _ attribute: String) -> AnyObject? {
        var value: AnyObject?
        let result = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        return result == .success ? value : nil
    }

    static func string(_ element: AXUIElement, _ attribute: String) -> String {
        (copyAttribute(element, attribute) as? String) ?? ""
    }

    static func children(_ element: AXUIElement) -> [AXUIElement] {
        (copyAttribute(element, kAXChildrenAttribute as String) as? [AXUIElement]) ?? []
    }

    static func role(_ element: AXUIElement) -> String {
        string(element, kAXRoleAttribute as String)
    }

    static func labels(_ element: AXUIElement) -> [String] {
        [
            string(element, kAXTitleAttribute as String),
            string(element, kAXDescriptionAttribute as String),
            string(element, kAXHelpAttribute as String),
            string(element, kAXValueAttribute as String),
        ].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    static func combinedLabel(_ element: AXUIElement) -> String {
        labels(element).joined(separator: " ").lowercased()
    }

    static func press(_ element: AXUIElement) -> Bool {
        activate(element).success
    }

    static func actionNames(_ element: AXUIElement) -> [String] {
        var names: CFArray?
        let result = AXUIElementCopyActionNames(element, &names)
        guard result == .success else { return [] }
        return (names as? [String]) ?? []
    }

    static func describe(_ error: AXError) -> String {
        switch error {
        case .success: return "success"
        case .failure: return "failure"
        case .illegalArgument: return "illegalArgument"
        case .invalidUIElement: return "invalidUIElement"
        case .invalidUIElementObserver: return "invalidUIElementObserver"
        case .cannotComplete: return "cannotComplete"
        case .attributeUnsupported: return "attributeUnsupported"
        case .actionUnsupported: return "actionUnsupported"
        case .notificationUnsupported: return "notificationUnsupported"
        case .notImplemented: return "notImplemented"
        case .notificationAlreadyRegistered: return "notificationAlreadyRegistered"
        case .notificationNotRegistered: return "notificationNotRegistered"
        case .apiDisabled: return "apiDisabled"
        case .noValue: return "noValue"
        case .parameterizedAttributeUnsupported: return "parameterizedAttributeUnsupported"
        case .notEnoughPrecision: return "notEnoughPrecision"
        @unknown default: return "axError(\(error.rawValue))"
        }
    }

    static func pid(of element: AXUIElement) -> pid_t? {
        var pid: pid_t = 0
        return AXUIElementGetPid(element, &pid) == .success ? pid : nil
    }

    static func uiElement(_ value: AnyObject?) -> AXUIElement? {
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return unsafeBitCast(value, to: AXUIElement.self)
    }

    static func axValue(_ value: AnyObject?) -> AXValue? {
        guard let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        return unsafeBitCast(value, to: AXValue.self)
    }

    static func parent(_ element: AXUIElement) -> AXUIElement? {
        uiElement(copyAttribute(element, kAXParentAttribute as String))
    }

    static func windows(of app: AXUIElement) -> [AXUIElement] {
        (copyAttribute(app, kAXWindowsAttribute as String) as? [AXUIElement]) ?? []
    }

    static func window(of element: AXUIElement) -> AXUIElement? {
        if let window = uiElement(copyAttribute(element, kAXWindowAttribute as String)) {
            return window
        }
        var current: AXUIElement? = element
        var hops = 0
        while let node = current, hops < 40 {
            if role(node) == (kAXWindowRole as String) || role(node) == "AXWindow" { return node }
            current = parent(node)
            hops += 1
        }
        return nil
    }

    static func point(of element: AXUIElement) -> CGPoint? {
        guard let raw = axValue(copyAttribute(element, kAXPositionAttribute as String)) else { return nil }
        var point = CGPoint.zero
        guard AXValueGetValue(raw, .cgPoint, &point) else { return nil }
        return point
    }

    static func size(of element: AXUIElement) -> CGSize? {
        guard let raw = axValue(copyAttribute(element, kAXSizeAttribute as String)) else { return nil }
        var size = CGSize.zero
        guard AXValueGetValue(raw, .cgSize, &size) else { return nil }
        return size
    }

    static func frame(of element: AXUIElement) -> CGRect? {
        guard let origin = point(of: element), let size = size(of: element) else { return nil }
        guard size.width > 0, size.height > 0 else { return nil }
        return CGRect(origin: origin, size: size)
    }

    static func enableElectronAccessibility(_ app: AXUIElement) {
        AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
    }

    static func runningApplication(for element: AXUIElement) -> NSRunningApplication? {
        guard let pid = pid(of: element) else { return nil }
        return NSRunningApplication(processIdentifier: pid)
    }

    static func bringForward(_ element: AXUIElement) {
        if let pid = pid(of: element) {
            let appElement = AXUIElementCreateApplication(pid)
            AXUIElementSetAttributeValue(appElement, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        }
        if let app = runningApplication(for: element) {
            app.activate()
        }
        if let window = window(of: element) {
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
            AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementSetAttributeValue(window, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        }
    }

    static func clickCenter(_ element: AXUIElement) -> Bool {
        guard let rect = frame(of: element) else { return false }
        let point = CGPoint(x: rect.midX, y: rect.midY)
        bringForward(element)
        usleep(50_000)

        let saved = CGEvent(source: nil)?.location
        let source = CGEventSource(stateID: .hidSystemState)
        let moved = CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)
        let down = CGEvent(mouseEventSource: source, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left)
        let up = CGEvent(mouseEventSource: source, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left)
        guard let moved, let down, let up else { return false }

        moved.post(tap: .cghidEventTap)
        down.post(tap: .cghidEventTap)
        usleep(20_000)
        up.post(tap: .cghidEventTap)

        if let saved {
            CGWarpMouseCursorPosition(saved)
            if let restore = CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: saved, mouseButton: .left) {
                restore.post(tap: .cghidEventTap)
            }
        }
        return true
    }

    /// Press a control with AXPress when it works. Slack and other Electron
    /// apps often expose only AXShowMenu / AXScrollToVisible, so fall back to
    /// a center click. Never invoke AXShowMenu.
    static func activate(_ element: AXUIElement) -> AXActivation {
        let label = combinedLabel(element)
        let names = actionNames(element)
        let pressName = kAXPressAction as String
        if names.isEmpty || names.contains(pressName) {
            let error = AXUIElementPerformAction(element, kAXPressAction as CFString)
            if error == .success {
                return AXActivation(success: true, method: "AXPress", detail: "ok", label: label)
            }
            if clickCenter(element) {
                return AXActivation(
                    success: true,
                    method: "CGEvent",
                    detail: "AXPress \(describe(error)); clicked",
                    label: label
                )
            }
            return AXActivation(
                success: false,
                method: "CGEvent",
                detail: "AXPress \(describe(error)); click failed",
                label: label
            )
        }

        if clickCenter(element) {
            return AXActivation(
                success: true,
                method: "CGEvent",
                detail: "AXPress unsupported; clicked",
                label: label
            )
        }
        return AXActivation(
            success: false,
            method: "CGEvent",
            detail: "AXPress unsupported; click failed",
            label: label
        )
    }

    static func walk(_ element: AXUIElement, limit: Int = 800, visit: (AXUIElement) -> Bool) {
        var queue = [element]
        var seen = 0
        while !queue.isEmpty && seen < limit {
            let current = queue.removeFirst()
            seen += 1
            if visit(current) { return }
            queue.append(contentsOf: children(current))
        }
    }

    static func appElement(bundleId: String) -> AXUIElement? {
        guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == bundleId }) else {
            return nil
        }
        return AXUIElementCreateApplication(app.processIdentifier)
    }

    static func buttonLabels(in root: AXUIElement) -> [String] {
        var found: [String] = []
        walk(root) { element in
            let role = role(element)
            guard role == (kAXButtonRole as String) || role == "AXButton" else { return false }
            let label = combinedLabel(element)
            if !label.isEmpty { found.append(label) }
            return false
        }
        return found
    }

    static func treeLabels(in root: AXUIElement) -> [String] {
        var found: [String] = []
        walk(root) { element in
            let label = combinedLabel(element)
            if !label.isEmpty { found.append(label) }
            return false
        }
        return found
    }

    static func isButton(_ element: AXUIElement) -> Bool {
        let role = role(element)
        return role == (kAXButtonRole as String) || role == "AXButton"
    }

    static func findButton(
        in root: AXUIElement,
        matching needles: [String],
        skippingInitiation: Bool = true,
        limit: Int = 800
    ) -> AXUIElement? {
        var found: AXUIElement?
        walk(root, limit: limit) { element in
            guard isButton(element) else { return false }
            let label = combinedLabel(element)
            if skippingInitiation && CallMatching.isCallStartingLabel(label) { return false }
            if needles.contains(where: { CallMatching.label(label, matches: $0) }) {
                found = element
                return true
            }
            return false
        }
        return found
    }

    static func buttonControlNames(_ element: AXUIElement) -> [String] {
        var names = labels(element).map(CallMatching.controlName)
        let combined = CallMatching.controlName(combinedLabel(element))
        if !combined.isEmpty { names.append(combined) }
        return names
    }

    static func findButton(
        in root: AXUIElement,
        exactNames names: Set<String>,
        limit: Int = 2500
    ) -> AXUIElement? {
        var found: AXUIElement?
        walk(root, limit: limit) { element in
            guard isButton(element) else { return false }
            if buttonControlNames(element).contains(where: { names.contains($0) }) {
                found = element
                return true
            }
            return false
        }
        return found
    }

    static func buttonControlLabels(in root: AXUIElement, limit: Int = 2500) -> [String] {
        var found: [String] = []
        walk(root, limit: limit) { element in
            guard isButton(element) else { return false }
            found.append(contentsOf: labels(element))
            let combined = combinedLabel(element)
            if !combined.isEmpty { found.append(combined) }
            return false
        }
        return found
    }

    static func slackHuddleRoots() -> [AXUIElement] {
        guard let app = appElement(bundleId: "com.tinyspeck.slackmacgap") else { return [] }
        enableElectronAccessibility(app)
        let windows = windows(of: app)
        let surfaces = windows.filter { window in
            CallMatching.isSlackHuddleSurface(buttonLabels: buttonControlLabels(in: window))
        }
        if !surfaces.isEmpty { return surfaces }
        if CallMatching.isSlackHuddleSurface(buttonLabels: buttonControlLabels(in: app)) {
            return [app]
        }
        return []
    }

    static func treeContains(_ root: AXUIElement, needles: [String]) -> Bool {
        var matched = false
        walk(root) { element in
            let label = combinedLabel(element)
            if needles.contains(where: { CallMatching.label(label, matches: $0) }) {
                matched = true
                return true
            }
            return false
        }
        return matched
    }
}
