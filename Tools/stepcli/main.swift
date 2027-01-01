// Tries the game's core on files: `stepcli beats song.f32` or `stepcli motion clip.bin`.
@testable import StepCore
import Foundation

func floats(_ path: String) -> [Float] {
    let data = try! Data(contentsOf: URL(fileURLWithPath: path))
    return data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
}
let arguments = CommandLine.arguments
switch arguments.count > 2 ? arguments[1] : "" {
case "beats":
    for path in arguments[2...] {
        let start = Date()
        do {
            let a = try Analysis(samples: floats(path))
            let out: [String: Any] = [
                "file": (path as NSString).lastPathComponent, "bpm": a.bpm, "beats": a.beats, "first": a.first,
                "strength": a.moments.map(\.strength), "parts": a.parts.map { "\($0.bar)\($0.mood.rawValue)" }, "seconds": Date().timeIntervalSince(start),
            ]
            print(String(data: try JSONSerialization.data(withJSONObject: out), encoding: .utf8)!)
        } catch { print("{\"file\":\"\(path)\",\"error\":\"\(error)\"}") }
    }
case "chart":
    for path in arguments[2...] {
        guard let a = try? Analysis(samples: floats(path)) else { continue }
        for level in Level.allCases {
            let c = Choreographer.chart(for: a, level: level, seed: (path as NSString).lastPathComponent)
            let text = c.notes.map { n in "\(n.pair ? "J" : n.foot == .left ? "L" : "R")\(n.isHold ? String(format: "[%.1f]", n.length) : "")" }.joined(separator: " ")
            print((path as NSString).lastPathComponent, level.rawValue, c.notes.count, String(format: "%.2f/s", Double(c.notes.count) / a.duration), c.zones.map { String(format: "%@ %.1f-%.1f", $0.kind.rawValue, $0.from, $0.to) })
            if level == .normal { print("  ", text) }
        }
    }
case "motion":
    // Frames as [time in ms, 160 x height grey pixels], the height comes first.
    for path in arguments[2...] {
        let all = floats(path)
        let size = 160 * Int(all[0])
        let sync = Sync(contentsOf: Bundle.module.url(forResource: "sync", withExtension: "json"))
        let motion = Motion(sync: sync)
        var i = 1, frames = 0
        let start = Date()
        while i + size < all.count + 1, i + size + 1 <= all.count {
            let r = motion.update(gray: Array(all[(i + 1)..<(i + 1 + size)]), time: Double(all[i]))
            for (k, f) in r.feet.enumerated() {
                if f.started { print("start", k, Int(f.began.rounded()), f.fresh ? "fresh" : "") }
                if let t = f.landed { print("land", k, Int(t.rounded())) }
            }
            i += size + 1
            frames += 1
        }
        print("frames", frames, "ms", Date().timeIntervalSince(start) * 1000 / Double(max(1, frames)))
    }
default: print("usage: stepcli beats|chart|motion files")
}
