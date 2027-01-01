import Foundation

/// Turns music into steps for two feet.
///
/// Every phrase of a song picks the moments worth a step, then strings together
/// figures: small dance moves such as "hold the right foot while the left one
/// steps three times, then swap". Breaks become a freeze, and the roll before a
/// drop becomes a shuffle.
struct Choreographer {
    struct Style {
        var steps: Double  // per second
        var gap: Double  // shortest time between steps of different feet
        var same: Double  // ... of one foot
        var both: Double  // ... around a step with both feet
        var rest: Double  // from the end of a hold to that foot's next step
        var eighths: Double  // how strong a moment between beats has to be
        var sixteenths: Double
        var walk: Int  // how often feet may simply take turns
    }
    static func style(_ level: Level) -> Style {
        switch level {
        case .easy: Style(steps: 1.0, gap: 0.56, same: 0.70, both: 0.80, rest: 0.42, eighths: 6.5, sixteenths: 99, walk: 4)
        case .normal: Style(steps: 1.7, gap: 0.32, same: 0.46, both: 0.46, rest: 0.30, eighths: 2, sixteenths: 6, walk: 4)
        case .hard: Style(steps: 2.4, gap: 0.225, same: 0.38, both: 0.39, rest: 0.24, eighths: 1, sixteenths: 3.5, walk: 5)
        case .expert: Style(steps: 3.2, gap: 0.16, same: 0.30, both: 0.32, rest: 0.20, eighths: 1, sixteenths: 2, walk: 6)
        }
    }

    enum Family: String, CaseIterable { case walk, twice, triple, gallop, jump, anchor, swap, spring, freeze }
    struct Move: Equatable {
        var family: Family
        var text: String
        var tokens: [String]
        var isLong: Bool { text.contains("[") }
        var hasBoth: Bool { text.contains("J") }
    }
    // A is the leading foot, B the other one, J both at once. "A[" starts a
    // hold that ends at "]". "-" lets a moment pass.
    private static let figures: [(Family, [String])] = [
        (.walk, ["A B A", "A B A B"]),
        (.twice, ["A A B B", "A A B A", "A B B A"]),
        (.triple, ["A A A B", "A A A J", "A A A B A B"]),
        (.gallop, ["A B B A B B", "A B B A B B J", "A B A A B A"]),
        (.jump, ["J", "A B J", "J A B J", "J A A B B J", "J J"]),
        (.anchor, ["A[ B B ]", "A[ B B B ]", "A[ B B B B ]", "A[ B - B B ]"]),
        (.swap, ["A[ B B ] B[ A A ]", "A[ B B B ] B[ A A A ]", "A[ B - B ] B[ A - A ]", "A[ B B B ] B[ A A ] A[ B B ]"]),
        (.spring, ["A[ B B ] J", "A[ B B B ] J", "A[ B B ] J A[ B B ] J"]),
        (.freeze, ["A[ - ]", "A[ - - ] B", "A[ - B ]", "J[ - ]"]),
    ]
    static let moves: [Move] = figures.flatMap { family, list in
        list.map { Move(family: family, text: $0, tokens: $0.split(separator: " ").map(String.init)) }
    }
    private static let likes: [Mood: [Family: Double]] = [
        .intro: [.walk: 3, .twice: 1.5, .anchor: 2, .freeze: 1.5],
        .calm: [.freeze: 3, .anchor: 4, .swap: 2, .spring: 1, .twice: 1, .walk: 1],
        .verse: [.walk: 2, .twice: 1.5, .triple: 0.8, .gallop: 1.3, .jump: 0.5, .anchor: 2.6, .swap: 2, .spring: 1.5, .freeze: 0.5],
        .build: [.triple: 2, .gallop: 2.5, .twice: 1.5, .spring: 2, .jump: 0.8, .walk: 2],
        .peak: [.walk: 1.8, .twice: 1.2, .triple: 1, .gallop: 1.8, .jump: 1.3, .anchor: 2, .swap: 2.8, .spring: 2.5, .freeze: 0.2],
    ]
    private static let energy: [Mood: Double] = [.intro: 0.72, .calm: 0.72, .verse: 1, .build: 1.05, .peak: 1.14]
    private static let longest = 3.6  // seconds, for one hold

    /// What the feet are doing. It is copied to try a figure out first.
    private struct Feet {
        var free = [-Double.infinity, -Double.infinity]
        var last = -Double.infinity
        var ready = -Double.infinity
        var lane = 1
        var run = 0  // steps in a row in which feet took turns
        var same = 0  // steps in a row with one foot
        var jump = -Double.infinity
        var hops = 0  // steps in a row with both feet

        func can(_ lanes: [Int], _ at: Double, _ style: Style) -> Bool {
            let gap = lanes.count > 1 ? style.both : style.gap
            return at >= max(last + gap, ready) - 0.001 && lanes.allSatisfy { at >= free[$0] - 0.001 }
        }
        mutating func step(_ lanes: [Int], _ at: Double, _ style: Style) {
            for l in lanes { free[l] = at + style.same }
            last = at
            if lanes.count > 1 {
                run = 0
                same = 0
                ready = at + style.both
                jump = at
                hops += 1
                return
            }
            hops = 0
            let again = lanes[0] == lane
            run = again ? 1 : run + 1
            same = again ? same + 1 : 1
            lane = lanes[0]
        }
        mutating func release(_ l: Int, _ at: Double, _ style: Style) { free[l] = at + style.rest }
    }

    private struct Pick {
        var moment: Moment
        var weight: Double
        var big = false
        var time: Double { moment.time }
    }
    private struct Dance {
        var move: Move
        var notes: [Note]
        var next: Int
        var feet: Feet
        var skipped: Int
        var strong: Double
        var run: Int
        var same: Int
    }
    private enum Feel { case beat, off, front, back }

    // MARK: -

    static func chart(for music: Analysis, level: Level, seed: String) -> Chart {
        var phrases = music.phrases()
        let zones = self.zones(&phrases, music: music, level: level, seed: seed)
        let notes = choreograph(phrases, level: level, seed: seed)
        return Chart(notes: notes, zones: zones, length: music.duration)
    }

    /// Freeze right before a drop, shuffle on the roll that leads to it.
    private static func zones(_ phrases: inout [Phrase], music: Analysis, level: Level, seed: String) -> [Zone] {
        var zones: [Zone] = []
        var dice = Dice(seed + level.rawValue + "zones")
        let beat = 60 / music.bpm
        let apart = 11.0
        var busy = -Double.infinity
        for i in phrases.indices.dropFirst(2) where i < phrases.count - 1 {
            let before = phrases[i - 1], now = phrases[i]
            let drop = now.mood == .peak && before.mood != .peak
            let change = now.mood != before.mood || i % 8 == 0
            guard drop || (change && dice.roll() < 0.6), now.from - busy > apart else { continue }
            let span = before.to - before.from
            // A whole number of beats that is long enough to feel.
            let beats = beat < 0.62 ? 4.0 : 2.0
            let wantsShuffle = level != .easy && (before.mood == .build || dice.roll() < 0.45) && span >= 7.5 * beat
            let length = wantsShuffle ? (beat < 0.42 ? 8 : 4) * beat : beats * beat
            guard length < span * 0.62 else { continue }
            let from = now.from - length
            zones.append(Zone(kind: wantsShuffle ? .shuffle : .freeze, from: from, to: now.from - 0.12 * beat))
            phrases[i - 1].to = from
            phrases[i - 1].moments.removeAll { $0.time > from - (wantsShuffle ? 0.3 : 0.45) }
            phrases[i - 1].last = true
            // The drop itself lands with both feet, see `dance`.
            busy = now.from
        }
        return zones
    }

    /// The strongest moments of a phrase, as many as the level wants.
    private static func choose(_ phrase: Phrase, _ style: Style, _ budget: Int, _ feel: Feel) -> [Pick] {
        let middle = (phrase.from + phrase.to) / 2
        var options: [Pick] = []
        for m in phrase.moments where m.strength > 0 {
            switch m.place {
            case .eighth where m.strength < style.eighths: continue
            case .sixteenth where m.strength < style.sixteenths: continue
            default: break
            }
            var weight = m.strength
            switch (feel, m.place) {
            case (.off, .eighth): weight += 1.6
            case (.off, .beat): weight += 0.8
            case (.off, .bar): weight += 2.4
            case (_, .beat): weight += 1.4
            case (_, .bar): weight += 2.2
            default: break
            }
            // Busy first and then a breath, or the other way round.
            if feel == .front && m.time >= middle { weight -= 3 }
            if feel == .back && m.time < middle { weight -= 3 }
            options.append(Pick(moment: m, weight: weight))
        }
        options.sort { $0.weight != $1.weight ? $0.weight > $1.weight : $0.time < $1.time }
        var picks: [Pick] = []
        for o in options {
            if picks.count >= budget { break }
            if picks.allSatisfy({ abs($0.time - o.time) >= style.gap - 0.001 }) { picks.append(o) }
        }
        if !picks.isEmpty {
            let big = picks[picks.count / 3].weight
            for i in picks.indices { picks[i].big = picks[i].weight >= big }
        }
        return picks.sorted { $0.time < $1.time }
    }

    /// Dances one figure from pick `start` on, beginning with the foot `lead`.
    private static func dance(_ move: Move, _ picks: [Pick], _ start: Int, lead: Int, feet: Feet, style: Style, end: Double) -> Dance? {
        var state = feet
        var notes: [Note] = []
        var open: [Int?] = [nil, nil]
        var i = start, skipped = 0, strong = 1.0, jumps = 0
        var run = state.run, same = state.same
        var previous: Pick?
        for token in move.tokens {
            if token == "]" {
                guard let previous else { return nil }
                let next = i < picks.count ? picks[i].time : end
                // Let go shortly before the next moment, so the foot is free.
                let until = min(previous.time + max(0.5 * (next - previous.time), 0.18), next - style.rest)
                for lane in 0...1 {
                    guard let n = open[lane] else { continue }
                    let length = until - notes[n].time
                    guard length >= (notes[n].pair ? 1.0 : 0.62), length <= longest, until > previous.time else { return nil }
                    notes[n].length = length
                    open[lane] = nil
                    state.release(lane, until, style)
                }
                continue
            }
            let letter = token.first!
            let lanes = letter == "J" ? [0, 1] : [letter == "A" ? lead : 1 - lead]
            // A moment that comes too soon for this foot passes without a step.
            var tries = 0
            while i < picks.count, letter != "-", !state.can(lanes, picks[i].time, style) {
                skipped += 1
                i += 1
                tries += 1
                if tries > 1 { return nil }
            }
            guard i < picks.count else { return nil }
            let pick = picks[i]
            i += 1
            // Nobody wants to stand on one foot through a break in the music.
            if let previous, pick.time - previous.time > 1.9 { return nil }
            previous = pick
            if letter == "-" { continue }
            for lane in lanes {
                if token.hasSuffix("[") { open[lane] = notes.count }
                notes.append(Note(time: pick.time, foot: Foot(rawValue: lane)!, pair: lanes.count > 1))
            }
            if letter == "J" {
                // Both feet are for the big moments, and only now and then.
                strong *= pick.big ? 1.5 : 0.3
                if jumps == 0, pick.time - feet.jump < 4 { strong *= 0.03 }
                jumps += 1
            }
            state.step(lanes, pick.time, style)
            if state.hops > 2 { return nil }
            run = max(run, state.run)
            same = max(same, state.same)
        }
        return Dance(move: move, notes: notes, next: i, feet: state, skipped: skipped, strong: strong, run: run, same: same)
    }

    /// The steps of the phrase before with left and right swapped, where the
    /// music repeats as well.
    private static func answer(_ before: (phrase: Phrase, notes: [Note]), _ phrase: Phrase, _ feet: Feet, _ style: Style) -> ([Note], Feet)? {
        var state = feet
        var notes: [Note] = []
        for old in before.notes {
            let at = old.time - before.phrase.from + phrase.from
            guard let moment = phrase.moments.first(where: { $0.strength > 0 && abs($0.time - at) < 0.05 }) else { return nil }
            var n = old
            n.time = moment.time
            n.foot = old.foot.other
            if n.end > phrase.to { return nil }
            notes.append(n)
        }
        // Keep the left tile of a pair first.
        notes.sort { ($0.time, $0.foot.rawValue) < ($1.time, $1.foot.rawValue) }
        var i = 0
        while i < notes.count {
            let group = notes[i].pair ? Array(notes[i...min(i + 1, notes.count - 1)]) : [notes[i]]
            let lanes = group.map(\.foot.rawValue)
            guard state.can(lanes, notes[i].time, style) else { return nil }
            state.step(lanes, notes[i].time, style)
            if state.run > style.walk + 2 || state.same > 4 || state.hops > 2 { return nil }
            for n in group where n.isHold { state.release(n.foot.rawValue, n.end, style) }
            i += group.count
        }
        return (notes, state)
    }

    static func choreograph(_ phrases: [Phrase], level: Level, seed: String) -> [Note] {
        let style = self.style(level)
        var dice = Dice(seed + level.rawValue)
        var notes: [Note] = []
        var feet = Feet()
        var carry = 0.0
        var before: (phrase: Phrase, notes: [Note])?
        var answered = false
        var recent: [Move] = []
        var count = [1.0, 1.0]
        func add(_ list: [Note]) {
            for n in list {
                notes.append(n)
                count[n.foot.rawValue] += 1
            }
        }
        for (index, original) in phrases.enumerated() {
            var phrase = original
            if phrase.mood == .end {
                // Land on the last beat with both feet and stay there.
                guard let last = phrase.moments.max(by: { $0.strength < $1.strength }) else { continue }
                if feet.can([0, 1], last.time, style) {
                    add(Foot.allCases.map { Note(time: last.time, foot: $0, length: 1.2, pair: true) })
                }
                continue
            }
            // Leave room for the landing at the very end.
            if index + 1 < phrases.count, phrases[index + 1].mood == .end {
                let until = phrase.to - max(style.both, style.same)
                phrase.moments.removeAll { $0.time > until }
            }
            if let old = before, !answered, dice.roll() < 0.4, old.phrase.mood == phrase.mood,
                let (echo, after) = answer(old, phrase, feet, style), echo.count > 3
            {
                add(echo)
                feet = after
                before = (phrase, echo)
                answered = true
                continue
            }
            let feels: [Feel] = [.beat, .beat, .off, .front, .back]
            let feel = phrase.mood == .intro ? .beat : feels[dice.pick(5)]
            carry = min(1, carry) + style.steps * (phrase.to - phrase.from) * (energy[phrase.mood] ?? 1)
            let picks = choose(phrase, style, Int(carry), feel)
            carry -= Double(picks.count)
            var own: [Note] = []
            let likes = self.likes[phrase.mood] ?? self.likes[.verse]!
            var i = 0
            // After a freeze or a shuffle the drop lands on both feet.
            if index > 0, phrases[index - 1].last, let first = picks.first, feet.can([0, 1], first.time, style) {
                own = Foot.allCases.map { Note(time: first.time, foot: $0, pair: true) }
                add(own)
                feet.step([0, 1], first.time, style)
                i = 1
            }
            while i < picks.count {
                var options: [(Dance, Double)] = []
                for move in moves {
                    guard let like = likes[move.family] else { continue }
                    // Songs begin with short steps, one foot at a time.
                    if notes.isEmpty && move.isLong { continue }
                    if phrase.mood == .intro && move.hasBoth { continue }
                    for lead in 0...1 {
                        guard let made = dance(move, picks, i, lead: lead, feet: feet, style: style, end: phrase.to) else { continue }
                        if made.run > style.walk + 2 { continue }
                        var weight = like * made.strong * pow(0.55, Double(made.skipped))
                        if let ago = recent.firstIndex(where: { $0.family == move.family }) {
                            weight *= ago < 3 ? [0.06, 0.3, 0.6][ago] : 1
                        }
                        if recent.contains(move) { weight *= 0.5 }
                        if made.run > style.walk { weight *= 0.05 }
                        // One foot can go on for a while if the other is held.
                        if made.same > (move.isLong ? 4 : 3) { weight *= 0.02 }
                        // Use both feet about equally often.
                        weight *= pow(count[1 - lead] / count[lead], 3)
                        if lead == feet.lane { weight *= 0.7 }
                        options.append((made, weight))
                    }
                }
                var roll = dice.roll() * options.reduce(0) { $0 + $1.1 }
                if let (made, _) = options.first(where: { roll -= $0.1; return roll <= 0 }) {
                    own += made.notes
                    add(made.notes)
                    feet = made.feet
                    i = made.next
                    recent.insert(made.move, at: 0)
                    if recent.count > 5 { recent.removeLast() }
                    continue
                }
                // Too little left for a figure: one step with whichever foot is free.
                let at = picks[i].time
                i += 1
                let lane = [1 - feet.lane, feet.lane].first {
                    feet.can([$0], at, style) && ($0 == feet.lane ? feet.same < 3 : feet.run < style.walk)
                }
                guard let lane else { continue }
                let n = Note(time: at, foot: Foot(rawValue: lane)!)
                own.append(n)
                add([n])
                feet.step([lane], at, style)
            }
            before = (phrase, own)
            answered = false
        }
        return notes
    }
}
