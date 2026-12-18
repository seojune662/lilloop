import AppKit
import ApplicationServices
import CensusKit
import Foundation

/// The lab's command line. Every command prints counts, rectangles and
/// timings only. None of them reads or prints a title or any written text.
@main
struct Tool {
    static func main() async {
        var arguments = Array(CommandLine.arguments.dropFirst())
        let command = arguments.isEmpty ? "help" : arguments.removeFirst()
        let options = Arguments(arguments)
        patience = Float(options.double("patience", 0.25))
        switch command {
        case "scan": Scan.run(options)
        case "bench": Scan.bench(options)
        case "tree": Tree.run(options)
        case "switch": Switch.run(options)
        case "trigger": Trigger.run(options)
        case "accuracy": await Accuracy.run(options)
        case "host": await Host.run(options)
        case "terrain": await Ground.run(options)
        case "screen": await Whole.run(options)
        default:
            print(
                """
                census scan     [--strategy naive|batched|pruned] [--no-lines] [--windows N] [--hidden]
                census bench    [--runs N] [--windows N]
                census screen   [--runs N] [--front] [--pixels-only] [--draw out.png]
                                보이는 화면 전체를 한 번에 읽고 시간을 잽니다
                census terrain  [--truth truth.json] [--body baby|cat|athlete|bird] [--draw out]
                census accuracy --truth truth.json [--pixels-only] [--detail] [--draw out.png]
                census host     --out <folder> [--webkit]          정답을 아는 시험 창을 띄웁니다
                census tree     --pid N [--from-windows] [--depth N]
                census switch   --pid N                            Electron 시험 창의 접근성을 켭니다
                census trigger  --pid N --truth truth.json         무엇이 Electron 시험 창을 깨우는지 봅니다
                """)
        }
    }
}

struct Arguments {
    private var flags = Set<String>()
    private var values = [String: String]()
    private(set) var rest = [String]()

    init(_ raw: [String]) {
        var index = 0
        while index < raw.count {
            let word = raw[index]
            if word.hasPrefix("--") {
                let name = String(word.dropFirst(2))
                if index + 1 < raw.count, !raw[index + 1].hasPrefix("--") {
                    values[name] = raw[index + 1]
                    index += 1
                } else {
                    flags.insert(name)
                }
            } else {
                rest.append(word)
            }
            index += 1
        }
    }
    func has(_ name: String) -> Bool { flags.contains(name) || values[name] != nil }
    func string(_ name: String) -> String? { values[name] }
    func int(_ name: String, _ fallback: Int) -> Int { values[name].flatMap(Int.init) ?? fallback }
    func double(_ name: String, _ fallback: Double) -> Double { values[name].flatMap(Double.init) ?? fallback }
}

/// How long one question may take. Set once from `--patience`.
nonisolated(unsafe) var patience: Float = 0.25

func requireTrust() {
    guard AXIsProcessTrusted() else {
        FileHandle.standardError.write(Data("손쉬운 사용 권한이 없는 환경입니다.\n".utf8))
        exit(77)
    }
    AXCensus.setPatience(patience)
}

/// Pad by display width: a Hangul syllable takes two columns.
func pad(_ text: String, _ width: Int) -> String {
    var columns = 0
    for scalar in text.unicodeScalars { columns += scalar.value >= 0x1100 ? 2 : 1 }
    return text + String(repeating: " ", count: max(0, width - columns))
}

func milliseconds(_ seconds: Double) -> String { String(format: "%.1f", seconds * 1000) }

func median(_ values: [Double]) -> Double {
    guard !values.isEmpty else { return 0 }
    let sorted = values.sorted()
    return sorted.count.isMultiple(of: 2)
        ? (sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2 : sorted[sorted.count / 2]
}
