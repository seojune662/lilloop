import ApplicationServices
import CoreGraphics
import Foundation

/// Finds where each visual line of a piece of writing is by asking the app
/// for the bounds of character ranges. A range is two numbers. The characters
/// themselves are never requested, so nothing here can read what is written.
struct TextProbe {
    let limit: Double
    /// Lines that may still be reported.
    var budget: Int
    var calls = 0
    /// Ask for the exact extent of a one-line label too.
    var tight = true
    /// Numbers only: what was asked and what came back, for the lab.
    var trace: [String]?
    private var abilities = [String: Set<String>]()
    /// Elements in a row, by role, that could not say where a single
    /// character is. Chromium at its basic level knows the extent of a
    /// piece of writing and nothing about what is inside it.
    private var silent = [String: Int]()
    private func blind(_ role: String) -> Bool { silent[role, default: 0] >= 2 }

    init(limit: Double, budget: Int) {
        self.limit = limit
        self.budget = budget
    }

    nonisolated(unsafe) private static let extent =
        [kAXVisibleCharacterRangeAttribute, kAXNumberOfCharactersAttribute] as CFArray

    private var late: Bool { ProcessInfo.processInfo.systemUptime >= limit }

    private mutating func abilities(of element: AXUIElement, role: String) -> Set<String> {
        if let known = abilities[role] { return known }
        var names: CFArray?
        calls += 1
        let found =
            AXUIElementCopyParameterizedAttributeNames(element, &names) == .success
            ? Set(names as? [String] ?? []) : []
        abilities[role] = found
        return found
    }

    private mutating func bounds(_ element: AXUIElement, _ location: Int, _ length: Int) -> CGRect? {
        var range = CFRange(location: location, length: length)
        guard let parameter = AXValueCreate(.cfRange, &range) else { return nil }
        var out: CFTypeRef?
        calls += 1
        guard
            AXUIElementCopyParameterizedAttributeValue(
                element, kAXBoundsForRangeParameterizedAttribute as CFString, parameter, &out) == .success,
            let out, CFGetTypeID(out) == AXValueGetTypeID()
        else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(out as! AXValue, .cgRect, &rect), rect.origin.x.isFinite, rect.origin.y.isFinite,
            rect.width.isFinite, rect.height.isFinite, rect.height > 0, rect.width >= 0
        else { return nil }
        return rect
    }

    private mutating func line(_ element: AXUIElement, at index: Int) -> Int? {
        var out: CFTypeRef?
        calls += 1
        guard
            AXUIElementCopyParameterizedAttributeValue(
                element, kAXLineForIndexParameterizedAttribute as CFString, index as CFNumber, &out) == .success
        else { return nil }
        return out as? Int
    }

    private mutating func range(_ element: AXUIElement, ofLine line: Int) -> CFRange? {
        var out: CFTypeRef?
        calls += 1
        guard
            AXUIElementCopyParameterizedAttributeValue(
                element, kAXRangeForLineParameterizedAttribute as CFString, line as CFNumber, &out) == .success,
            let out, CFGetTypeID(out) == AXValueGetTypeID()
        else { return nil }
        var range = CFRange()
        return AXValueGetValue(out as! AXValue, .cfRange, &range) ? range : nil
    }

    /// Web text reports no character count of its own. Its length can still
    /// be had as a number: the app hands over an opaque marker range for the
    /// element, and is asked how long that range is. The marker is passed
    /// back untouched and never looked into.
    private mutating func markedLength(_ element: AXUIElement) -> Int? {
        var range: CFTypeRef?
        calls += 1
        guard
            AXUIElementCopyParameterizedAttributeValue(
                element, "AXTextMarkerRangeForUIElement" as CFString, element, &range) == .success, let range
        else { return nil }
        var length: CFTypeRef?
        calls += 1
        guard
            AXUIElementCopyParameterizedAttributeValue(
                element, "AXLengthForTextMarkerRange" as CFString, range, &length) == .success
        else { return nil }
        return length as? Int
    }

    /// The characters that are on screen, as a pair of numbers.
    private mutating func span(_ element: AXUIElement) -> (Int, Int)? {
        var values: CFArray?
        calls += 1
        guard AXUIElementCopyMultipleAttributeValues(element, Self.extent, [], &values) == .success,
            let fields = values as? [AnyObject], fields.count == 2
        else { return nil }
        if CFGetTypeID(fields[0]) == AXValueGetTypeID() {
            var range = CFRange()
            if AXValueGetValue(fields[0] as! AXValue, .cfRange, &range), range.length > 0 {
                return (range.location, range.length)
            }
        }
        if let count = fields[1] as? Int, count > 0 { return (0, count) }
        return nil
    }

    mutating func lines(of element: AXUIElement, role: String, shown: CGRect) -> [CGRect] {
        // A short frame holds one line. Without an exact extent, it is the line.
        let short = shown.height <= 24
        if short && !tight {
            budget -= 1
            return [shown]
        }
        let able = abilities(of: element, role: role)
        var extent = able.contains(kAXBoundsForRangeParameterizedAttribute) ? span(element) : nil
        if extent == nil, able.contains(kAXBoundsForRangeParameterizedAttribute),
            able.contains("AXLengthForTextMarkerRange"), let length = markedLength(element), length > 0
        {
            extent = (0, length)
        }
        guard let (start, total) = extent else {
            trace?.append("\(role) \(Int(shown.width))×\(Int(shown.height)) 글자 수를 알 수 없음")
            if short { budget -= 1 }
            return short ? [shown] : []
        }
        let count = min(total, 40_000)
        let asked = calls
        defer {
            trace?.append(
                "\(role) \(Int(shown.width))×\(Int(shown.height)) 글자 \(start)+\(total) 요청 \(calls - asked)회")
        }
        func visible(_ rect: CGRect) -> CGRect? {
            let part = rect.intersection(shown.insetBy(dx: -2, dy: -2))
            // Less than a sliver of a line is not a line to stand on.
            return part.isNull || part.width < 1 || part.height < 6 ? nil : part
        }
        if short {
            budget -= 1
            return [(blind(role) ? nil : bounds(element, start, count)).flatMap(visible) ?? shown]
        }
        // The pixels will have to say where its lines are.
        if blind(role) { return [] }
        var result = [CGRect]()
        let end = start + count
        var position = start
        if able.contains(kAXLineForIndexParameterizedAttribute), able.contains(kAXRangeForLineParameterizedAttribute),
            let first = line(element, at: start), let last = line(element, at: start + count - 1), last >= first
        {
            for number in first...last {
                guard budget > 0, !late else { return result }
                // Chromium answers for the first line only. Whatever the
                // app cannot say is found below from where characters are.
                guard let r = range(element, ofLine: number), r.length > 0 else { break }
                // AppKit counts the first character of a line as part of
                // the line before it, so the first answer can be a line
                // that ends where the reading starts.
                if r.location + r.length <= position { continue }
                guard r.location <= position else { break }
                let from = max(r.location, start), to = min(r.location + r.length, end)
                guard to > from, let box = bounds(element, from, to - from) else { break }
                position = to
                if box.minY > shown.maxY { return result }
                if let part = visible(box) {
                    result.append(part)
                    budget -= 1
                }
            }
            if position >= end { return result }
        }
        // No notion of lines, or not for all of them. Find each line's last
        // character by where a single character is: gallop by the length
        // of the line before, then halve. A few questions per line.
        var estimate = 0
        var spent = 0
        var refused = 0
        while position < end, budget > 0, spent < 260, !late {
            let before = calls
            defer { spent += calls - before }
            guard let head = bounds(element, position, 1) else {
                position += 1
                refused += 1
                // Three characters in a row from the start, and one in the
                // middle: this element is not going to answer.
                if result.isEmpty, refused == 3 {
                    if bounds(element, start + count / 2, 1) == nil {
                        silent[role, default: 0] += 1
                        return []
                    }
                }
                continue
            }
            silent[role] = 0
            let middle = head.midY, tolerance = max(2, head.height * 0.5)
            func same(_ rect: CGRect?) -> Bool { rect.map { abs($0.midY - middle) < tolerance } ?? false }
            var low = position
            var high = end - 1
            if high > low, !same(bounds(element, high, 1)) {
                var step = max(8, estimate)
                var probe = min(end - 1, position + step - 1)
                while probe < high, same(bounds(element, probe, 1)) {
                    low = probe
                    step *= 2
                    probe = min(end - 1, probe + step)
                }
                if probe < high { high = probe }
                while high - low > 1 {
                    let mid = (low + high) / 2
                    if same(bounds(element, mid, 1)) { low = mid } else { high = mid }
                }
            } else {
                low = high
            }
            let box = bounds(element, position, low - position + 1) ?? head
            estimate = low - position + 1
            position = low + 1
            if box.minY > shown.maxY { break }
            guard let part = visible(box) else { continue }
            // A character with no bounds can cut one line in two.
            if let last = result.last, abs(last.midY - part.midY) < max(2, part.height * 0.5) {
                result[result.count - 1] = last.union(part)
            } else {
                result.append(part)
                budget -= 1
            }
        }
        return result
    }
}
