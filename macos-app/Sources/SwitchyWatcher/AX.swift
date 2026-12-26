import ApplicationServices
import AppKit
import Foundation
import SwitchyWatcherCore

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
        AXUIElementPerformAction(element, kAXPressAction as CFString) == .success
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

    static func findButton(
        in root: AXUIElement,
        matching needles: [String],
        skippingInitiation: Bool = true
    ) -> AXUIElement? {
        var found: AXUIElement?
        walk(root) { element in
            let role = role(element)
            guard role == (kAXButtonRole as String) || role == "AXButton" else { return false }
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
