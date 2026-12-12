import Foundation
import Combine

/// 確認用のログ。いつ・何で・誰を拾えたかを残す（テスト版だけの画面で見る）
final class Log: ObservableObject {
    static let shared = Log()
    struct Line: Codable, Identifiable {
        var id = UUID()
        let at: Date
        let text: String
    }
    @Published private(set) var lines: [Line] = []
    private let url: URL = {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("log.json")
    }()
    private let q = DispatchQueue(label: "walkshake.log")

    private init() {
        if let d = try? Data(contentsOf: url), let l = try? JSONDecoder().decode([Line].self, from: d) { lines = l }
    }

    static func add(_ text: String) { shared.append(text) }

    private func append(_ text: String) {
        let line = Line(at: Date(), text: text)
        DispatchQueue.main.async {
            self.lines.insert(line, at: 0)
            if self.lines.count > 800 { self.lines.removeLast(self.lines.count - 800) }
            let snapshot = self.lines
            self.q.async { try? JSONEncoder().encode(snapshot).write(to: self.url, options: .atomic) }
        }
    }

    func clear() {
        lines = []
        q.async { try? FileManager.default.removeItem(at: self.url) }
    }

    /// 共有用のテキスト（ログをそのまま送ってもらう用）
    func text() -> String {
        let f = DateFormatter(); f.dateFormat = "MM/dd HH:mm:ss"
        return lines.reversed().map { "\(f.string(from: $0.at))  \($0.text)" }.joined(separator: "\n")
    }
}
