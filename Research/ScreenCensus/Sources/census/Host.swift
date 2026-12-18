import AppKit
import WebKit

/// A window whose every element is known to the process that drew it. It runs
/// as its own process so that it is read across the same boundary as any
/// other app, and it writes what it drew to `truth.json`.
@MainActor
final class Host: NSObject, NSApplicationDelegate, WKNavigationDelegate, NSTableViewDataSource, NSTableViewDelegate {
    struct Entry: Encodable {
        var kind: String
        var name: String
        var rect: [CGFloat]
        var visible = true
        var clip: [CGFloat]?
        var lines: [[CGFloat]]?
        var pixelOnly: Bool?
        /// The frame the view reports, when it differs from what is painted.
        var frame: [CGFloat]?
        /// `rect` is exactly what is painted.
        var painted: Bool?
        /// `lines` hug the ink instead of the line box.
        var ink: Bool?
    }
    struct Document: Encodable {
        var origin: [CGFloat]
        var items: [Entry]
        var pid: Int32
    }

    private let folder: URL
    private let web: Bool
    private var window: NSWindow!
    private var page: WKWebView?
    private var tracked = [(String, String, NSView, Bool)]()
    private var table: NSTableView?
    private var prose: NSTextView?
    private var story: NSTextView?
    private let rows = 100_000

    init(folder: URL, web: Bool) {
        self.folder = folder
        self.web = web
    }

    static func run(_ arguments: Arguments) {
        guard let out = arguments.string("out") else {
            print("--out <folder> 가 필요합니다.")
            return
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let host = Host(folder: URL(fileURLWithPath: out), web: arguments.has("webkit"))
        app.delegate = host
        withExtendedLifetime(host) { app.run() }
    }

    /// Top-left global points, the space Accessibility uses.
    private func global(_ rect: CGRect, in view: NSView) -> [CGFloat] {
        let onScreen = window.convertToScreen(view.convert(rect, to: nil))
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        return [onScreen.minX, top - onScreen.maxY, onScreen.width, onScreen.height]
    }

    /// What the view actually paints inside its bounds.
    private func painted(_ view: NSView) -> CGRect? {
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        guard let data = bitmap.bitmapData, bitmap.samplesPerPixel == 4 else { return nil }
        let w = bitmap.pixelsWide, h = bitmap.pixelsHigh, stride = bitmap.bytesPerRow
        var left = w, right = -1, top = h, bottom = -1
        for y in 0..<h {
            for x in 0..<w where data[y * stride + x * 4 + 3] > 40 {
                left = min(left, x); right = max(right, x); top = min(top, y); bottom = max(bottom, y)
            }
        }
        guard right >= left, bottom >= top else { return nil }
        let sx = view.bounds.width / CGFloat(w), sy = view.bounds.height / CGFloat(h)
        // The bitmap's first row is the top of the view.
        let y = view.isFlipped ? CGFloat(top) * sy : view.bounds.height - CGFloat(bottom + 1) * sy
        return CGRect(
            x: CGFloat(left) * sx, y: y, width: CGFloat(right - left + 1) * sx, height: CGFloat(bottom - top + 1) * sy)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let frame = NSRect(x: web ? 80 : 700, y: 200, width: 760, height: 660)
        window = NSWindow(
            contentRect: frame, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.title = "census"
        window.isReleasedWhenClosed = false
        if web { buildPage() } else { buildControls() }
        // Shown without taking the keyboard from whoever is working.
        window.orderFrontRegardless()
        if !web {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.writeControls() }
        }
    }

    // MARK: Web content in WebKit

    private func buildPage() {
        let view = WKWebView(frame: window.contentView!.bounds)
        view.autoresizingMask = [.width, .height]
        view.navigationDelegate = self
        window.contentView = view
        page = view
        let file = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
        let candidates = [
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Fixture/page.html"),
            file.appendingPathComponent("../../Fixture/page.html").standardizedFileURL,
        ]
        guard let url = candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }) else {
            print("Fixture/page.html 을 찾을 수 없습니다.")
            exit(1)
        }
        view.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in self?.writePage() }
    }

    private func writePage() {
        guard let page else { return }
        page.evaluateJavaScript("JSON.stringify(censusTruth())") { [weak self] value, _ in
            MainActor.assumeIsolated {
                guard let self, let text = value as? String, let data = text.data(using: .utf8),
                    var object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                else { return }
                // The page's origin is the top-left corner of the web view.
                let top = self.global(page.bounds, in: page)
                object["origin"] = [top[0], top[1]]
                object["pid"] = ProcessInfo.processInfo.processIdentifier
                if let out = try? JSONSerialization.data(withJSONObject: object) { self.save(out) }
            }
        }
    }

    // MARK: AppKit controls

    private final class Flipped: NSView {
        override var isFlipped: Bool { true }
    }
    /// Drawn by hand: nothing tells Accessibility that these exist.
    private final class Card: NSView {
        var filled = false
        override var isFlipped: Bool { true }
        override func draw(_ dirtyRect: NSRect) {
            let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 10, yRadius: 10)
            if filled {
                NSColor(srgbRed: 0.86, green: 0.91, blue: 0.98, alpha: 1).setFill()
                NSBezierPath(roundedRect: bounds, xRadius: 10, yRadius: 10).fill()
            } else {
                NSColor.white.setFill()
                path.fill()
                NSColor(srgbRed: 0.78, green: 0.78, blue: 0.82, alpha: 1).setStroke()
                path.stroke()
            }
        }
    }

    private func track(_ kind: String, _ name: String, _ view: NSView, in root: NSView, _ frame: CGRect, paint: Bool = true)
    {
        view.frame = frame
        root.addSubview(view)
        tracked.append((kind, name, view, paint))
    }

    private func buildControls() {
        let root = Flipped(frame: window.contentView!.bounds)
        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor(srgbRed: 0.955, green: 0.955, blue: 0.965, alpha: 1).cgColor
        root.autoresizingMask = [.width, .height]
        window.contentView = root
        window.appearance = NSAppearance(named: .aqua)

        let title = NSTextField(labelWithString: "화면 속 글줄")
        title.font = .systemFont(ofSize: 20, weight: .semibold)
        track("text", "title", title, in: root, CGRect(x: 24, y: 18, width: 300, height: 28))

        let wide = NSTextField(labelWithString: "짧은 글")
        track("text", "wide-label", wide, in: root, CGRect(x: 360, y: 22, width: 360, height: 18))

        let push = NSButton(title: "저장하기", target: nil, action: nil)
        push.bezelStyle = .rounded
        track("button", "push", push, in: root, CGRect(x: 24, y: 62, width: 110, height: 32))
        let plain = NSButton(title: "더 보기", target: nil, action: nil)
        plain.isBordered = false
        plain.contentTintColor = .linkColor
        track("button", "plain", plain, in: root, CGRect(x: 146, y: 62, width: 90, height: 32))
        let symbol = NSButton(
            image: NSImage(systemSymbolName: "plus", accessibilityDescription: nil)!, target: nil, action: nil)
        symbol.bezelStyle = .texturedRounded
        track("button", "symbol", symbol, in: root, CGRect(x: 248, y: 62, width: 40, height: 32))
        let check = NSButton(checkboxWithTitle: "동의", target: nil, action: nil)
        check.state = .on
        track("toggle", "check", check, in: root, CGRect(x: 304, y: 66, width: 90, height: 24))
        let radio = NSButton(radioButtonWithTitle: "선택", target: nil, action: nil)
        radio.state = .on
        track("toggle", "radio", radio, in: root, CGRect(x: 400, y: 66, width: 90, height: 24))
        let toggle = NSSwitch()
        toggle.state = .on
        track("toggle", "switch", toggle, in: root, CGRect(x: 500, y: 64, width: 46, height: 28), paint: false)
        let pop = NSPopUpButton(frame: .zero, pullsDown: false)
        pop.addItems(withTitles: ["첫째", "둘째"])
        track("menu", "popup", pop, in: root, CGRect(x: 566, y: 62, width: 110, height: 32))

        let field = NSTextField(string: "")
        field.placeholderString = "이름"
        track("field", "text", field, in: root, CGRect(x: 24, y: 112, width: 180, height: 26))
        let search = NSSearchField()
        track("field", "search", search, in: root, CGRect(x: 216, y: 112, width: 170, height: 26))
        let slider = NSSlider(value: 40, minValue: 0, maxValue: 100, target: nil, action: nil)
        track("slider", "slider", slider, in: root, CGRect(x: 400, y: 112, width: 150, height: 26))
        let progress = NSProgressIndicator()
        progress.isIndeterminate = false
        progress.doubleValue = 60
        track("progress", "progress", progress, in: root, CGRect(x: 566, y: 116, width: 150, height: 18), paint: false)

        let line = NSBox()
        line.boxType = .separator
        track("rule", "separator", line, in: root, CGRect(x: 24, y: 152, width: 700, height: 1), paint: false)

        let card = Card()
        track("box", "card", card, in: root, CGRect(x: 24, y: 168, width: 300, height: 110), paint: false)
        tracked[tracked.count - 1].3 = false
        let cardTitle = NSTextField(labelWithString: "테두리 카드")
        cardTitle.font = .systemFont(ofSize: 13, weight: .semibold)
        track("text", "card-title", cardTitle, in: root, CGRect(x: 38, y: 180, width: 200, height: 18))
        let open = NSButton(title: "열기", target: nil, action: nil)
        open.bezelStyle = .rounded
        track("button", "card-button", open, in: root, CGRect(x: 34, y: 236, width: 80, height: 32))
        let tint = Card()
        tint.filled = true
        track("box", "tint", tint, in: root, CGRect(x: 340, y: 168, width: 220, height: 110), paint: false)
        let picture = NSImageView(image: NSImage(systemSymbolName: "photo.fill", accessibilityDescription: nil)!)
        picture.imageScaling = .scaleProportionallyUpOrDown
        picture.contentTintColor = .systemOrange
        track("image", "picture", picture, in: root, CGRect(x: 590, y: 178, width: 110, height: 86))

        // A paragraph whose lines the layout manager can report exactly.
        let text = NSTextView(frame: CGRect(x: 24, y: 296, width: 330, height: 96))
        text.isEditable = false
        text.isSelectable = true
        text.drawsBackground = false
        text.textContainerInset = .zero
        text.textContainer?.lineFragmentPadding = 0
        text.font = .systemFont(ofSize: 14)
        text.string = "글줄마다 위치를 알고 있는 문단이다. 창의 너비보다 길어서 여러 줄로 나뉘고, 각 줄의 사각형은 레이아웃 관리자가 알려 준다. Lines have known rectangles."
        root.addSubview(text)
        prose = text

        // Many rows, a few of them on screen.
        let scroll = NSScrollView(frame: CGRect(x: 380, y: 296, width: 340, height: 150))
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        let list = NSTableView()
        let column = NSTableColumn(identifier: .init("c"))
        column.width = 300
        list.addTableColumn(column)
        list.headerView = nil
        list.rowHeight = 24
        list.dataSource = self
        list.delegate = self
        scroll.documentView = list
        root.addSubview(scroll)
        table = list

        // A long text, scrolled part of the way down.
        let reader = NSScrollView(frame: CGRect(x: 24, y: 410, width: 330, height: 150))
        reader.hasVerticalScroller = true
        reader.borderType = .bezelBorder
        let long = NSTextView(frame: CGRect(x: 0, y: 0, width: 312, height: 150))
        long.isEditable = false
        long.font = .systemFont(ofSize: 13)
        long.textContainerInset = NSSize(width: 4, height: 4)
        long.string = (1...120).map { "문단 \($0). 스크롤 밖에 있는 줄은 세지 않는다." }.joined(separator: "\n")
        long.isVerticallyResizable = true
        long.autoresizingMask = [.width]
        reader.documentView = long
        root.addSubview(reader)
        story = long
    }

    func numberOfRows(in tableView: NSTableView) -> Int { rows }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let cell = NSTableCellView()
        let label = NSTextField(labelWithString: "행 \(row + 1)")
        label.frame = CGRect(x: 6, y: 3, width: 200, height: 18)
        cell.addSubview(label)
        cell.textField = label
        return cell
    }

    private func lines(of text: NSTextView, clip: CGRect? = nil) -> [[CGFloat]] {
        guard let layout = text.layoutManager, let container = text.textContainer else { return [] }
        layout.ensureLayout(for: container)
        var result = [[CGFloat]]()
        let origin = text.textContainerOrigin
        let string = text.string as NSString
        layout.enumerateLineFragments(forGlyphRange: layout.glyphRange(for: container)) { _, used, _, glyphs, _ in
            // From the first letter to the last: the used rectangle also
            // counts the padding and the space the line was broken at.
            var letters = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
            while letters.length > 0,
                let scalar = UnicodeScalar(string.character(at: letters.location + letters.length - 1)),
                CharacterSet.whitespacesAndNewlines.contains(scalar)
            {
                letters.length -= 1
            }
            guard letters.length > 0 else { return }
            let tight = layout.boundingRect(
                forGlyphRange: layout.glyphRange(forCharacterRange: letters, actualCharacterRange: nil), in: container)
            var rect = CGRect(x: tight.minX, y: used.minY, width: tight.width, height: used.height)
                .offsetBy(dx: origin.x, dy: origin.y)
            if let clip {
                rect = rect.intersection(clip)
                // Less than a sliver of a line is not a line to stand on.
                if rect.isNull || rect.height < 6 { return }
            }
            guard rect.width > 1 else { return }
            result.append(self.global(rect, in: text))
        }
        return result
    }

    private func writeControls() {
        if let story { story.scroll(NSPoint(x: 0, y: 400)) }
        window.displayIfNeeded()
        var items = [Entry]()
        for (kind, name, view, paint) in tracked {
            let frame = global(view.bounds, in: view)
            var entry = Entry(kind: kind, name: name, rect: frame)
            // A view can say what it painted itself: the letters of a label,
            // the shape of a picture. A system bezel is drawn by the window
            // server's materials and does not show up this way, so nothing
            // is claimed about where a button's edge is.
            if paint, kind == "text" || kind == "image", let ink = painted(view) {
                entry.rect = global(ink, in: view)
                entry.frame = frame
                if kind == "text" {
                    entry.lines = [entry.rect]
                    entry.ink = true
                } else {
                    entry.painted = true
                }
            }
            if view is Card {
                entry.pixelOnly = true
                entry.painted = true
            }
            if kind == "rule" { entry.painted = true }
            items.append(entry)
        }
        if let prose {
            let all = lines(of: prose)
            items.append(Entry(kind: "text", name: "prose", rect: global(prose.bounds, in: prose), lines: all))
        }
        if let story {
            let seen = lines(of: story, clip: story.visibleRect)
            items.append(Entry(kind: "text", name: "story", rect: global(story.visibleRect, in: story), lines: seen))
        }
        if let table {
            let seen = table.rows(in: table.visibleRect)
            for row in seen.location..<(seen.location + seen.length) {
                let rect = table.rect(ofRow: row).intersection(table.visibleRect)
                guard !rect.isNull, rect.height >= 3 else { continue }
                items.append(Entry(kind: "row", name: "row\(row)", rect: global(rect, in: table)))
            }
        }
        let document = Document(origin: [0, 0], items: items, pid: ProcessInfo.processInfo.processIdentifier)
        if let data = try? JSONEncoder().encode(document) { save(data) }
    }

    private func save(_ data: Data) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appendingPathComponent("truth.json")
        try? data.write(to: target, options: .atomic)
    }
}
