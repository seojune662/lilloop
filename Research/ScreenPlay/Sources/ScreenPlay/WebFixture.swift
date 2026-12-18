#if DEBUG
import AppKit
import ApplicationServices
import PlayKit
import WebKit

/// A disposable web surface. Its test document is local, script-free and
/// includes a content policy that blocks remote resources. The probe never
/// connects to a user's browser, profile, tabs or browsing history.
@MainActor extension Controller: WKNavigationDelegate {
    private struct Case {
        let label: String
        let x, y: Int
        let action: Action
        let surface: Surface?
        let tag: String
        let size = CGSize(width: 182, height: 64)
        init(_ label: String, _ col: Int, _ row: Int, _ action: Action, _ expected: Surface?, _ tag: String) {
            self.label = label
            x = 34 + col * 220
            y = 28 + row * 104
            self.action = action
            surface = expected
            self.tag = tag
        }
        var css: String { "left:\(x)px;top:\(y)px;width:\(Int(size.width))px;height:\(Int(size.height))px;" }
    }
    private static var scenarios: [Case] {
        [
            Case("button", 0, 0, .hover, .button, "<button @>별 보내기</button>"),
            Case("link", 1, 0, .hover, .link, "<a href='#demo' @>달 보러 가기</a>"),
            Case("ARIA button", 2, 0, .hover, .button, "<div role='button' tabindex='0' @>별자리</div>"),
            Case("disabled", 3, 0, .hover, nil, "<button disabled @>멈춤</button>"),
            Case("checkbox", 0, 1, .click, .check, "<input type='checkbox' aria-label='편지' @>"),
            Case("range", 1, 1, .slide, .slider, "<input type='range' aria-label='기차' @>"),
            Case(
                "SVG image", 2, 1, .hover, .thumbnail,
                "<img @ alt='노을' src='data:image/svg+xml,%3Csvg xmlns=%22http://www.w3.org/2000/svg%22 viewBox=%220 0 100 40%22%3E%3Ccircle fill=%22gold%22 cx=%2250%22 cy=%2220%22 r=%2219%22/%3E%3C/svg%3E'>"
            ),
            Case(
                "scroller", 3, 1, .scroll, .region,
                "<div @ role='region' aria-label='받은 편지' tabindex='0' class='pane'><div style='height:400px'>친구들</div></div>"
            ),
            Case("password", 0, 2, .hover, nil, "<input type='password' placeholder='비밀번호' @>"),
            Case("input", 1, 2, .hover, nil, "<input placeholder='입력' @>"),
            Case("text area", 2, 2, .hover, nil, "<textarea @></textarea>"),
            Case("canvas", 3, 2, .hover, nil, "<canvas @ aria-hidden='true'></canvas>"),
            Case("static text", 0, 3, .hover, nil, "<span @>편지</span>"),
            Case("div", 1, 3, .hover, nil, "<div @>배경</div>"),
            Case("editable", 2, 3, .hover, nil, "<div contenteditable='true' @>편집</div>"),
            Case("nested", 3, 3, .click, .button, "<button @><span>친구 선택</span></button>"),
            Case("PNG image", 0, 4, .hover, .thumbnail, "<img alt='별' @ src='data:image/png;base64,PNG_DATA'>"),
            Case("ARIA image", 1, 4, .hover, .thumbnail, "<div role='img' aria-label='별' @>☀</div>"),
            Case("radio", 2, 4, .click, .check, "<input type='radio' aria-label='해' @>"),
            Case("unmarked scroll", 3, 4, .scroll, nil, "<div @ class='pane'><div style='height:320px'>행</div></div>"),
        ]
    }
    func runWebFixture() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 930, height: 550), configuration: config)
        web.navigationDelegate = self
        desk.addSubview(web)
        window.title = "LIL LOOP · 로컬 웹 요소 검사"
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        let icon = bitmap(CGSize(width: 60, height: 60), scale: 1) { Ink.dot(30, 30, 21, .systemBlue) }
        let png = icon.representation(using: .png, properties: [:])!.base64EncodedString()
        let nodes = Self.scenarios.map { $0.tag.replacingOccurrences(of: "@", with: "style='\($0.css)'") }.joined()
            .replacingOccurrences(of: "PNG_DATA", with: png)
        let html = """
            <!doctype html><html lang="ko"><head><meta charset="utf-8">
            <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'">
            <style>*{box-sizing:border-box} body{margin:0;background:#f8f5ed;color:#212c43}
            body>*{position:absolute;display:grid;place-items:center;border-radius:16px;
            font:bold 15px -apple-system;background:#fff;margin:0;border:1px solid #e7e4d8}
            .pane{overflow-y:scroll}button{background:#f16d4b;color:white}button:disabled{opacity:.5}</style>
            </head><body>\(nodes)</body></html>
            """
        web.loadHTMLString(html, baseURL: nil)
        Task {
            try? await Task.sleep(for: .seconds(15))
            NSApp.terminate(nil)
        }
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let frame = window.convertToScreen(webView.convert(webView.bounds, to: nil))
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            print(getpid(), frame.minX, frame.maxY, separator: ",")
            fflush(nil)
            _ = await Task.detached { try? FileHandle.standardInput.read(upToCount: 1) }.value
            NSApp.terminate(nil)
        }
    }

    func runWebProbe() async throws {
        guard AXIsProcessTrusted(), let top = NSScreen.screens.first?.frame.maxY else {
            print("No existing AX permission. Web test skipped without prompting.")
            return
        }
        let child = Process(), output = Pipe(), commands = Pipe()
        child.executableURL = Bundle.main.executableURL
        child.arguments = ["--web-fixture"]
        child.standardOutput = output
        child.standardInput = commands
        try child.run()
        defer { try? commands.fileHandleForWriting.close() }
        var lines = output.fileHandleForReading.bytes.lines.makeAsyncIterator()
        let row = try await lines.next()?.split(separator: ",") ?? []
        guard child.isRunning, row.count == 3, Int32(row[0]) == child.processIdentifier,
            let x = Double(row[1]), let y = Double(row[2])
        else { throw WebFailure.webLoad }
        let reader = GeometryReader(pid: child.processIdentifier)
        let space = DesktopSpace(primaryTop: top)
        var csv = "fixture,expected,observed,center_error_x_pt,center_error_y_pt\n"
        var accepted = 0, skipped = 0
        for i in 0...1 {
            if i > 0 { try await Task.sleep(for: .milliseconds(280)) }
            for item in Self.scenarios {
                guard child.isRunning else { throw WebFailure.webLoad }
                let p = CGPoint(
                    x: x + Double(item.x) + item.size.width / 2, y: y - Double(item.y) - item.size.height / 2)
                let mark = await reader.measure(.hit(p, item.action), space: space)
                if i == 0 { continue }
                let goal = item.surface.map { String(describing: $0) } ?? "skip"
                let actual = mark.map { String(describing: $0.kind) } ?? "skip"
                let delta = mark.map { "\($0.rect.midX-p.x),\($0.rect.midY-p.y)" } ?? ","
                csv += "\(item.label),\(goal),\(actual),\(delta)\n"
                print(item.label, "expected", goal, "observed", actual, delta)
                if item.surface == nil {
                    guard mark == nil else { throw WebFailure.unwanted }
                    skipped += 1
                } else if mark?.kind == item.surface || (item.surface == .slider && mark?.kind == .thumb) {
                    guard let mark, mark.rect.middle.distance(to: p) < 2 else { throw WebFailure.wrongPoint }
                    accepted += 1
                }
            }
        }
        let out = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".build/review")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        try csv.write(to: out.appendingPathComponent("web.csv"), atomically: true, encoding: .utf8)
        print("WebKit matches", accepted, "of", Self.scenarios.count - skipped, "ignored", skipped)
    }
    private enum WebFailure: Error { case webLoad, unwanted, wrongPoint }
}
#endif
