import Foundation

/// How demanding a song is, from 1 to 4. The number comes from its steps: how
/// many there are, how dense the busiest eight seconds get, and how often one
/// foot stays down, both jump, or one has to go twice in a row.
enum Rating {
    /// They split the bundled songs into four groups of about the same size.
    static let edges = [3.736, 3.839, 3.943]

    static func effort(_ notes: [Note]) -> Double {
        guard let first = notes.first, let last = notes.last, last.time > first.time else { return 0 }
        var dense = 0.0, busy = 0.0, twice = 0.0, from = 0
        for (i, n) in notes.enumerated() {
            while n.time - notes[from].time > 8 { from += 1 }
            dense = max(dense, Double(i - from + 1) / 8)
            if i > 0, notes[i - 1].foot == n.foot, n.time - notes[i - 1].time < 0.7 { twice += 1 }
            if n.isHold {
                for next in notes[(i + 1)...] {
                    if next.time >= n.end { break }
                    if next.foot != n.foot { busy += 1 }
                }
            }
        }
        let pairs = Double(notes.filter(\.pair).count) / 2
        return 0.5 * dense + (Double(notes.count) + 0.5 * busy + 0.5 * pairs + 0.3 * twice) / (last.time - first.time)
    }
    static func demand(_ music: Analysis, seed: String) -> Double {
        [Level.normal, .expert].reduce(0) { $0 + effort(Choreographer.chart(for: music, level: $1, seed: seed).notes) } / 2
    }
    static func of(_ music: Analysis, seed: String) -> Int {
        let d = demand(music, seed: seed)
        return 1 + edges.filter { d >= $0 }.count
    }
}
