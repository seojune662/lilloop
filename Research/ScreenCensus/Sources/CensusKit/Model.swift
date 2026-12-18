import CoreGraphics
import Foundation

/// What an element is, as far as a character on the screen cares. The
/// vocabulary is closed: nothing here can hold a title, a value or a word.
public enum Kind: String, Sendable, CaseIterable, Codable {
    case window, group, toolbar, table, row, cell
    case button, toggle, link, menu, tab, field, slider, knob, scrollbar, progress
    case text, heading, image, separator
    /// A box or a rule that was only found in the pixels.
    case box, rule
    /// Something drawn that nothing else accounts for: writing the app did
    /// not list, an icon, a doodle on a canvas.
    case mark
    case other

    /// Something a hand would press, drag or type into.
    public var isControl: Bool {
        switch self {
        case .button, .toggle, .link, .menu, .tab, .field, .slider, .knob: true
        default: false
        }
    }
    /// A surface that only holds other things.
    public var isContainer: Bool {
        switch self {
        case .window, .group, .toolbar, .table, .row, .cell: true
        default: false
        }
    }
}

public struct Flags: OptionSet, Sendable, Hashable, Codable {
    public let rawValue: UInt16
    public init(rawValue: UInt16) { self.rawValue = rawValue }
    /// The app reports the control as disabled.
    public static let disabled = Flags(rawValue: 1 << 0)
    /// Close, minimize, zoom and full screen. Never a target.
    public static let windowControl = Flags(rawValue: 1 << 1)
    /// A password field. Never a target, and never measured in pixels.
    public static let secure = Flags(rawValue: 1 << 2)
    /// Part of the frame lies outside the scroll area or the window.
    public static let clipped = Flags(rawValue: 1 << 3)
    /// Inside web content.
    public static let web = Flags(rawValue: 1 << 4)
    /// The frame was moved onto an edge that is visible in the pixels.
    public static let snapped = Flags(rawValue: 1 << 5)
    /// Found in the pixels only; no app element stands behind it.
    public static let visual = Flags(rawValue: 1 << 6)
    /// Covered by a window in front.
    public static let covered = Flags(rawValue: 1 << 7)
    /// Drawn inside a picture or a canvas.
    public static let pictured = Flags(rawValue: 1 << 8)
    /// A plain container with no role of its own that the app says can be
    /// pressed. Common in web pages.
    public static let roleless = Flags(rawValue: 1 << 9)
    /// A drawn box no taller than a control, with a label or an icon in it
    /// and nothing else: what a button looks like when nothing says it is
    /// one. Set on boxes found in the pixels and on plain containers.
    public static let inscribed = Flags(rawValue: 1 << 10)
}

/// One thing on the screen. Rectangles are global points with the origin at
/// the top-left corner of the primary display, as Accessibility reports them.
public struct Item: Sendable, Equatable, Codable {
    public var kind: Kind
    /// As the app reports it.
    public var frame: CGRect
    /// The part that is inside every enclosing scroll area and the window.
    public var shown: CGRect
    /// The drawn edge, when the pixels were consulted. Nil means unknown.
    public var drawn: CGRect?
    public var depth: Int
    public var parent: Int
    public var flags: Flags

    public init(
        _ kind: Kind, frame: CGRect, shown: CGRect? = nil, drawn: CGRect? = nil, depth: Int = 0, parent: Int = -1,
        flags: Flags = []
    ) {
        self.kind = kind
        self.frame = frame
        self.shown = shown ?? frame
        self.drawn = drawn
        self.depth = depth
        self.parent = parent
        self.flags = flags
    }

    /// Where a foot or a fingertip would actually meet it.
    public var contact: CGRect { drawn ?? shown }
}

/// One visual line of writing. Only where it is, never what it says.
public struct TextLine: Sendable, Equatable, Codable {
    public var owner: Int
    public var rect: CGRect
    /// Runs of ink separated by a word-sized gap, when the pixels were read.
    public var words: [CGRect]
    public init(owner: Int, rect: CGRect, words: [CGRect] = []) {
        self.owner = owner
        self.rect = rect
        self.words = words
    }
}

extension TextLine {
    /// One visual line is often several pieces: a run of plain text, a link
    /// in the middle of it, more text. Pieces that sit on the same line with
    /// no more than a space between them are one line to stand on.
    public static func joined(_ pieces: [TextLine]) -> [TextLine] {
        var lines = [TextLine]()
        for piece in pieces.sorted(by: { ($0.rect.minY, $0.rect.minX) < ($1.rect.minY, $1.rect.minX) }) {
            let rect = piece.rect
            var merged = false
            for index in lines.indices.reversed() {
                let other = lines[index].rect
                if other.maxY < rect.minY - rect.height { break }
                let shared = min(other.maxY, rect.maxY) - max(other.minY, rect.minY)
                let gap = max(rect.minX - other.maxX, other.minX - rect.maxX)
                let tall = min(other.height, rect.height)
                guard shared >= tall * 0.6, max(other.height, rect.height) <= tall * 1.6, gap <= tall * 0.5 else {
                    continue
                }
                lines[index].rect = other.union(rect)
                // Two readings of one stretch of a line give its words twice.
                var words = [CGRect]()
                for word in (lines[index].words + piece.words).sorted(by: { $0.minX < $1.minX }) {
                    if let last = words.last, min(last.maxX, word.maxX) - word.minX > min(last.width, word.width) * 0.5 {
                        words[words.count - 1] = last.union(word)
                    } else {
                        words.append(word)
                    }
                }
                lines[index].words = words
                merged = true
                break
            }
            if !merged { lines.append(piece) }
        }
        return lines
    }
}

/// Everything read in one window during one pass.
public struct Census: Sendable {
    public struct Stats: Sendable, Codable {
        /// Round trips to the other app.
        public var calls = 0
        public var nodes = 0
        /// Subtrees that were skipped because they are scrolled out of view.
        public var pruned = 0
        public var failures = 0
        public var seconds = 0.0
        /// The pass stopped at its deadline or its size limit.
        public var truncated = false
        public var textCalls = 0
        public init() {}
    }
    public var window: CGRect
    public var items: [Item]
    public var lines: [TextLine]
    public var stats: Stats
    /// Notes from the lab's tracing. Counts and sizes only.
    public var notes: [String] = []
    /// Frames of the windows in front of this one. What lies under them
    /// cannot be seen, stood on or measured.
    public var covers: [CGRect] = []

    public init(window: CGRect, items: [Item] = [], lines: [TextLine] = [], stats: Stats = Stats()) {
        self.window = window
        self.items = items
        self.lines = lines
        self.stats = stats
    }

    public func count(_ kind: Kind) -> Int { items.reduce(0) { $0 + ($1.kind == kind ? 1 : 0) } }

    public var histogram: [(Kind, Int)] {
        var table = [Kind: Int]()
        for item in items { table[item.kind, default: 0] += 1 }
        return Kind.allCases.compactMap { kind in table[kind].map { (kind, $0) } }
    }
}

extension CGRect {
    /// Finite, and big enough to be drawn.
    var isSolid: Bool {
        origin.x.isFinite && origin.y.isFinite && width.isFinite && height.isFinite && width > 0 && height > 0
    }
    var area: CGFloat { isNull ? 0 : width * height }
    func overlap(_ other: CGRect) -> CGFloat {
        let both = intersection(other)
        return both.isNull ? 0 : both.width * both.height
    }
    /// Intersection over union.
    public func similarity(to other: CGRect) -> CGFloat {
        let shared = overlap(other)
        let total = area + other.area - shared
        return total > 0 ? shared / total : 0
    }
}
