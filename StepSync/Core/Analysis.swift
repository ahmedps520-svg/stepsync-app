import Foundation

/// What the game knows about a piece of music. Made once per song and saved.
struct Analysis: Codable, Equatable {
    static let version = 3

    struct Part: Codable, Equatable {
        var bar: Int
        var mood: Mood
    }

    var version = Analysis.version
    var duration: Double
    var bpm: Double
    var beats: [Double]
    /// The first beat that starts a bar.
    var first: Int
    /// Four per beat.
    var moments: [Moment]
    /// From the beginning of each part to the next one.
    var parts: [Part]
    /// How loud bass and treble are, 30 times a second, 0...255. The worlds dance to it.
    var bass: [UInt8]
    var treble: [UInt8]

    enum Problem: LocalizedError {
        case short, silent, noBeat
        var errorDescription: String? {
            switch self {
            case .short: "This is too short. Choose something of at least ten seconds."
            case .silent: "This file has no sound in it."
            case .noBeat: "There is no clear beat in here. Try music with drums."
            }
        }
    }

    static let rate = 22050.0  // of the samples `init` takes
    private static let hop = 220
    private static let size = 1024
    private static let fps = rate / Double(hop)

    /// Listens to mono samples at 22,050 Hz.
    init(samples: [Float], progress: ((Double) -> Void)? = nil) throws {
        let fps = Self.fps, hop = Self.hop, size = Self.size
        duration = Double(samples.count) / Self.rate
        (bpm, beats, first, moments, parts, bass, treble) = (120, [], 0, [], [], [], [])
        guard duration >= 10 else { throw Problem.short }

        // 1. The spectrum in 30 bands, and how much each band rises.
        let fourier = Fourier(size: size)
        let frames = samples.count / hop
        let count = 30
        let edges = (0...count).map { i -> Int in
            let hz = 35 * pow(10000.0 / 35, Double(i) / Double(count))
            return Int((hz / Self.rate * Double(size)).rounded())
        }
        // Low bands can be narrower than one bin.
        var ranges: [Range<Int>] = []
        for i in 0..<count {
            let low = max(1, edges[i], ranges.last.map { $0.upperBound } ?? 1)
            ranges.append(low..<max(low + 1, edges[i + 1]))
        }
        let lowBands = ranges.firstIndex { Double($0.lowerBound) * Self.rate / Double(size) > 160 } ?? 4
        let highBands = ranges.firstIndex { Double($0.lowerBound) * Self.rate / Double(size) > 3000 } ?? 22

        var bands = [Float](repeating: 0, count: frames * count)
        var power = [Float](repeating: 0, count: frames)
        var bassLevel = power, trebleLevel = power
        samples.withUnsafeBufferPointer { p in
            var mags = [Float](repeating: 0, count: size / 2)
            var re = [Float](repeating: 0, count: size), im = re
            for f in 0..<frames {
                fourier.magnitudes(p, from: f * hop - size / 2, into: &mags, re: &re, im: &im)
                for b in 0..<count {
                    var sum: Float = 0
                    for k in ranges[b] { sum += mags[k] * mags[k] }
                    let level = sum.squareRoot()
                    bands[f * count + b] = log(1 + 12 * level)
                    power[f] += sum
                    if b < lowBands { bassLevel[f] += sum }
                    if b >= highBands { trebleLevel[f] += sum }
                }
                if f % 500 == 0 { progress?(0.8 * Double(f) / Double(frames)) }
            }
        }
        for f in 0..<frames {
            power[f] = power[f].squareRoot()
            bassLevel[f] = bassLevel[f].squareRoot()
            trebleLevel[f] = trebleLevel[f].squareRoot()
        }
        let loudest = power.sorted()[max(0, frames * 95 / 100 - 1)]
        guard loudest > 0.05 else { throw Problem.silent }

        var low = [Float](repeating: 0, count: frames), mid = low, high = low
        for f in 2..<frames {
            for b in 0..<count {
                // Compare with the neighbours too, so that vibrato is no onset.
                var old = bands[(f - 2) * count + b]
                if b > 0 { old = max(old, bands[(f - 2) * count + b - 1]) }
                if b < count - 1 { old = max(old, bands[(f - 2) * count + b + 1]) }
                let rise = max(0, bands[f * count + b] - old)
                if b < lowBands { low[f] += rise } else if b < highBands { mid[f] += rise } else { high[f] += rise }
            }
        }
        low = Self.whiten(low.map { $0 / Float(lowBands) })
        mid = Self.whiten(mid.map { $0 / Float(highBands - lowBands) })
        high = Self.whiten(high.map { $0 / Float(count - highBands) })
        var onset = [Float](repeating: 0, count: frames)
        for f in 0..<frames { onset[f] = 1.2 * low[f] + 1.1 * mid[f] + 0.7 * high[f] }
        progress?(0.85)

        // 2. The tempo, then the path of beats that fits best.
        guard let found = Self.pulse(onset, low: low) else { throw Problem.noBeat }
        var track = found.frames
        guard track.count >= 12 else { throw Problem.noBeat }
        track = Self.smooth(track)
        // The window sees an attack a little before its center gets there.
        let shift = Self.attack
        var times = track.map { ($0 / fps) + shift }
        while let t = times.first, t < 0.02 { times.removeFirst(); track.removeFirst() }
        while let t = times.last, t > duration - 0.05 { times.removeLast(); track.removeLast() }
        guard times.count >= 12 else { throw Problem.noBeat }
        beats = times
        let gaps = zip(times.dropFirst(), times).map { $0 - $1 }.sorted()
        bpm = 60 / gaps[gaps.count / 2]
        progress?(0.92)

        // 3. How strong the music is on each sixteenth.
        func peak(_ curve: [Float], _ time: Double, _ reach: Double) -> (Float, Double) {
            let from = max(0, Int(((time - reach - shift) * fps).rounded(.up)))
            let to = min(frames - 1, Int((time + reach - shift) * fps))
            guard from <= to else { return (0, time) }
            var best = from
            for f in from...to where curve[f] > curve[best] { best = f }
            return (curve[best], Double(best) / fps + shift)
        }
        var raw: [(time: Double, value: Float, place: Moment.Place)] = []
        var kicks: [Float] = []
        for i in beats.indices {
            let length = i + 1 < beats.count ? beats[i + 1] - beats[i] : 60 / bpm
            let quiet = loudest * 0.06
            for k in 0..<4 {
                let t = beats[i] + length * Double(k) / 4
                let (value, at) = peak(onset, t, min(0.045, length / 9))
                let f = min(frames - 1, Int(t * fps))
                if k == 0 { kicks.append(peak(low, t, 0.045).0) }
                let around = power[max(0, f - 8)...min(frames - 1, f + 8)].max()!
                // Steps follow what is played. The grid itself stays even.
                let time = value > 1.2 ? t + 0.35 * max(-0.03, min(0.03, at - t)) : t
                raw.append((time, around < quiet ? 0 : value, k == 0 ? .beat : k == 2 ? .eighth : .sixteenth))
            }
        }
        let ranked = raw.map(\.value).filter { $0 > 0 }.sorted()
        guard ranked.count > 8 else { throw Problem.noBeat }
        let top = max(0.5, ranked[ranked.count * 92 / 100])
        moments = raw.map { m in
            var strength = m.value <= 0 ? 0 : min(9, Double(9 * m.value / top))
            if m.place == .beat && m.value > 0 { strength = max(3, strength) }
            return Moment(time: m.time, strength: (strength * 10).rounded() / 10, place: m.place)
        }

        // 4. Where bars start: bass drum, and where the harmony changes.
        var change = [Double](repeating: 0, count: beats.count)
        func color(_ beat: Int) -> [Float] {
            let from = Int(beats[beat] * fps), to = min(frames, from + Int(0.8 * 60 / bpm * fps))
            var sum = [Float](repeating: 0, count: count)
            guard from < to else { return sum }
            for f in from..<to { for b in 0..<count { sum[b] += bands[f * count + b] } }
            return sum.map { $0 / Float(to - from) }
        }
        let colors = beats.indices.map(color)
        for i in beats.indices.dropFirst() {
            change[i] = Double(zip(colors[i], colors[i - 1]).reduce(0) { $0 + abs($1.0 - $1.1) })
        }
        func score(_ values: [Double], _ phase: Int, _ step: Int) -> Double {
            let mean = values.reduce(0, +) / Double(values.count)
            let own = stride(from: phase, to: values.count, by: step).map { values[$0] }
            return own.isEmpty || mean <= 0 ? 0 : own.reduce(0, +) / Double(own.count) / mean
        }
        let kick = kicks.map(Double.init)
        first = (0..<4).max {
            score(change, $0, 4) + 0.2 * score(kick, $0, 4) < score(change, $1, 4) + 0.2 * score(kick, $1, 4)
        }!
        for i in stride(from: first, to: beats.count, by: 2) { moments[4 * i].place = .bar }

        // 5. Parts of the song by how full they sound.
        let bars = stride(from: first, to: beats.count, by: 4).map { $0 }
        var full = bars.map { i -> Double in
            let end = min(i + 4, beats.count) - 1
            let from = Int(beats[i] * fps), to = min(frames, Int((beats[end] + 60 / bpm) * fps))
            guard from < to else { return 0 }
            let level = Double(power[from..<to].reduce(0, +)) / Double(to - from) / Double(loudest)
            let hits = (4 * i..<4 * (end + 1)).map { min(9, moments[$0].strength) }.reduce(0, +) / Double(16 * 5)
            let deep = Double(bassLevel[from..<to].reduce(0, +)) / Double(to - from) / Double(loudest)
            return level + 0.5 * hits + 0.7 * deep
        }
        let usual = full.sorted()[full.count / 2]
        full = full.map { $0 / max(0.01, usual) }
        // Parts change every four bars. Find out on which of them.
        func jump(_ bar: Int) -> Double {
            guard bar > 1, bar + 1 < full.count else { return 0 }
            return abs((full[bar] + full[bar + 1]) - (full[bar - 1] + full[bar - 2]))
        }
        let offset = (0..<4).max { a, b in
            stride(from: a, to: full.count, by: 4).reduce(0) { $0 + jump($1) }
                < stride(from: b, to: full.count, by: 4).reduce(0) { $0 + jump($1) }
        }!
        var starts = [0]
        for bar in stride(from: offset == 0 ? 4 : offset, to: full.count, by: 4) where bar - starts.last! >= 2 { starts.append(bar) }
        var list: [Part] = []
        for (n, start) in starts.enumerated() {
            let end = n + 1 < starts.count ? starts[n + 1] : full.count
            let level = full[start..<end].reduce(0, +) / Double(end - start)
            list.append(Part(bar: start, mood: level < 0.72 ? .calm : level > 1.1 ? .peak : .verse))
        }
        // The loudest third is the peak even in songs that stay loud.
        if !list.contains(where: { $0.mood == .peak }), list.count > 2 {
            let levels = starts.enumerated().map { n, start -> Double in
                let end = n + 1 < starts.count ? starts[n + 1] : full.count
                return full[start..<end].reduce(0, +) / Double(end - start)
            }
            let bar = levels.sorted()[levels.count * 2 / 3]
            for i in list.indices where levels[i] >= bar && list[i].mood == .verse { list[i].mood = .peak }
        }
        for i in list.indices.dropLast() where i > 0 && list[i + 1].mood == .peak && list[i].mood != .peak { list[i].mood = .build }
        if let mood = list.first?.mood, mood != .peak || list.count > 3 { list[0].mood = .intro }
        parts = list

        // 6. What the worlds dance to.
        func curve(_ level: [Float]) -> [UInt8] {
            let top = max(0.0001, level.sorted()[level.count * 97 / 100])
            return (0..<Int(duration * 30)).map { i in
                let f = min(frames - 1, Int(Double(i) / 30 * fps)), g = min(frames - 1, f + 4)
                return UInt8(min(255, 255 * level[f...g].max()! / top))
            }
        }
        bass = curve(bassLevel)
        treble = curve(trebleLevel)
        progress?(1)
    }

    /// Seconds from the moment the rise is largest to the audible attack.
    /// Measured on clicks with known times, see AnalysisTests.
    private static let attack = -0.0005

    /// Takes the slow changes out, so quiet parts count as much as loud ones.
    private static func whiten(_ x: [Float]) -> [Float] {
        let reach = 50
        var out = x
        var sum: Float = 0, square: Float = 0
        for i in 0..<x.count + reach {
            if i < x.count { sum += x[i]; square += x[i] * x[i] }
            let old = i - 2 * reach - 1
            if old >= 0 { sum -= x[old]; square -= x[old] * x[old] }
            let k = i - reach
            guard k >= 0 else { continue }
            let n = Float(min(i, x.count - 1) - max(0, old + 1) + 1)
            let mean = sum / n
            let spread = max(0, square / n - mean * mean).squareRoot()
            out[k] = max(0, x[k] - mean) / (spread + 0.04)
        }
        return out
    }

    private static func pulse(_ onset: [Float], low: [Float]) -> (frames: [Double], period: Double)? {
        let n = onset.count
        let longest = min(n / 2, Int(4.2 * fps))
        func correlate(_ x: [Float]) -> [Double] {
            var out = [Double](repeating: 0, count: longest)
            x.withUnsafeBufferPointer { x in
                for lag in 0..<longest {
                    var sum: Float = 0
                    for i in lag..<n { sum += x[i] * x[i - lag] }
                    out[lag] = Double(sum) / Double(n - lag)
                }
            }
            return out
        }
        let capped = onset.map { min($0, 6) }
        let all = correlate(capped), deep = correlate(low.map { min($0, 5) })
        guard all[0] > 0 else { return nil }
        func at(_ c: [Double], _ lag: Double) -> Double {
            // The best value close by, because lags are not whole frames.
            let i = Int(lag.rounded())
            guard i + 1 < c.count else { return 0 }
            return max(c[i - 1] * 0.97, c[i], c[i + 1] * 0.97)
        }
        var options: [(period: Double, score: Double)] = []
        var lag = 60 / 190.0 * fps
        while lag < 60 / 62.0 * fps {
            var score = 0.0
            for (k, w) in [(1.0, 1.0), (2, 0.9), (3, 0.35), (4, 0.9)] where lag * k < Double(longest) - 2 {
                score += w * (at(all, lag * k) / all[0] + 0.5 * at(deep, lag * k) / max(1e-9, deep[0]))
            }
            let octaves = log2(60 * fps / lag / 122)
            score *= exp(-0.5 * pow(octaves / 0.75, 2))
            options.append((lag, score))
            lag += 0.25
        }
        options.sort { $0.score > $1.score }
        var tried: [Double] = []
        var best: (frames: [Double], period: Double)?
        var bestScore = -Double.infinity
        for o in options {
            if tried.contains(where: { abs(log2($0 / o.period)) < 0.08 }) { continue }
            if o.score < 0.72 * options[0].score || tried.count >= 3 { break }
            tried.append(o.period)
            let path = follow(capped, period: o.period)
            guard path.count > 4 else { continue }
            // How much is played on the beats compared with half way between.
            var on = 0.0, off = 0.0
            for (a, b) in zip(path, path.dropFirst()) {
                let i = Int(a.rounded()), m = Int(((a + b) / 2).rounded())
                on += Double(capped[max(0, i - 1)...min(n - 1, i + 1)].max()!)
                off += Double(capped[max(0, m - 1)...min(n - 1, m + 1)].max()!)
            }
            let score = o.score * (0.6 + 0.4 * on / max(0.001, on + off))
            if score > bestScore {
                bestScore = score
                best = (path, o.period)
            }
        }
        return best
    }

    /// The row of beats that hits the strongest onsets while staying even.
    private static func follow(_ onset: [Float], period: Double) -> [Double] {
        let n = onset.count
        // Blur a little, so that near misses still count.
        var soft = onset
        for i in 2..<n - 2 { soft[i] = 0.5 * onset[i] + 0.2 * (onset[i - 1] + onset[i + 1]) + 0.05 * (onset[i - 2] + onset[i + 2]) }
        let mean = soft.reduce(0, +) / Float(n)
        var total = [Double](repeating: 0, count: n)
        var from = [Int](repeating: -1, count: n)
        let near = max(1, Int(period * 0.6)), far = Int(period * 1.6)
        let cost = (0...far).map { lag -> Double in
            lag == 0 ? 0 : -3000 * pow(log(Double(lag) / period), 2)
        }
        for i in 0..<n {
            var best = 0.0, index = -1
            if i >= near {
                for lag in near...min(far, i) {
                    let value = total[i - lag] + cost[lag]
                    if value > best { best = value; index = i - lag }
                }
            }
            total[i] = Double(soft[i] / max(0.001, mean)) + best
            from[i] = index
        }
        // End on the best of the last beats.
        let tail = max(0, n - Int(1.5 * period))
        var i = (tail..<n).max { total[$0] < total[$1] }!
        var path: [Double] = []
        while i >= 0 {
            // Between two frames, where the peak really is.
            var at = Double(i)
            if i > 0, i < n - 1 {
                let a = Double(soft[i - 1]), b = Double(soft[i]), c = Double(soft[i + 1])
                let d = a - 2 * b + c
                if d < -0.0001 { at += max(-0.5, min(0.5, 0.5 * (a - c) / d)) }
            }
            path.append(at)
            i = from[i]
        }
        return path.reversed()
    }

    /// Fits a straight line through the beats around each one. Music keeps its
    /// tempo, single drum hits do not.
    private static func smooth(_ x: [Double]) -> [Double] {
        x.indices.map { i in
            let list = max(0, i - 8)...min(x.count - 1, i + 8)
            func fit(_ use: [Int]) -> (Double, Double) {
                let n = Double(use.count)
                let mx = use.reduce(0) { $0 + Double($1) } / n, my = use.reduce(0) { $0 + x[$1] } / n
                let top = use.reduce(0) { $0 + (Double($1) - mx) * (x[$1] - my) }
                let bottom = use.reduce(0) { $0 + pow(Double($1) - mx, 2) }
                let slope = bottom > 0 ? top / bottom : 0
                return (slope, my - slope * mx)
            }
            var (a, b) = fit(Array(list))
            let good = list.filter { abs(x[$0] - a * Double($0) - b) < 2.5 }
            if good.count > 5 { (a, b) = fit(good) }
            return a * Double(i) + b
        }
    }

    // MARK: -

    /// The song as phrases of two bars, or four when bars are short.
    func phrases() -> [Phrase] {
        let bar = 4 * 60 / bpm
        let bars = bar < 1.75 ? 4 : 2
        var out: [Phrase] = []
        func mood(_ b: Int) -> Mood { parts.last { $0.bar <= b }?.mood ?? .verse }
        let count = (beats.count - first + 3) / 4
        func time(_ b: Int) -> Double {
            let i = first + 4 * b
            return i < beats.count ? beats[i] : beats.last! + 60 / bpm * Double(i - beats.count + 1)
        }
        // Nobody can step before the first tile had time to arrive.
        let begin = max(1.2, beats[0])
        var edges = Set(parts.map(\.bar))
        var b = 0
        while b < count { edges.insert(b); b += bars }
        var starts: [Int] = []
        for e in edges.sorted() where e < count {
            // A part that starts inside a phrase cuts it, unless too little is left.
            if let last = starts.last, e - last < 1 { continue }
            starts.append(e)
        }
        let finale = beats.count - 1
        for (n, s) in starts.enumerated() {
            let from = n == 0 ? 0 : time(s), to = n + 1 < starts.count ? time(starts[n + 1]) : beats[finale] - 0.01
            guard to > from else { continue }
            let list = moments.filter { $0.time >= max(begin, from - 0.02) && $0.time < to - 0.02 }
            if list.isEmpty { continue }
            out.append(Phrase(from: max(from, list[0].time), to: to, mood: mood(s), moments: list))
        }
        // The last strong beat that still leaves time to stand still.
        if let i = (0..<beats.count).last(where: { beats[$0] < duration - 1.5 && ($0 - first) % 2 == 0 && moments[4 * $0].strength > 0 }) {
            let at = beats[i]
            for n in out.indices { out[n].moments.removeAll { $0.time > at - 0.3 } }
            out.removeAll { $0.moments.isEmpty }
            if let n = out.indices.last { out[n].to = min(out[n].to, at) }
            out.append(Phrase(from: at, to: at + 1.3, mood: .end, moments: [Moment(time: at, strength: 9, place: .bar)]))
        }
        return out
    }

    /// Bass and treble at a moment, 0...1.
    func level(at time: Double) -> (bass: Float, treble: Float) {
        let i = Int(time * 30)
        guard i >= 0, i < bass.count else { return (0, 0) }
        return (Float(bass[i]) / 255, Float(treble[i]) / 255)
    }

    /// Beats since the start, with the part of the current one behind the point.
    func beat(at time: Double) -> Double {
        var low = 0, high = beats.count - 1
        if time < beats[0] { return (time - beats[0]) * bpm / 60 }
        if time >= beats[high] { return Double(high) + (time - beats[high]) * bpm / 60 }
        while high - low > 1 {
            let mid = (low + high) / 2
            if beats[mid] <= time { low = mid } else { high = mid }
        }
        return Double(low) + (time - beats[low]) / (beats[high] - beats[low])
    }

    func mood(at time: Double) -> Mood {
        let bar = (Int(beat(at: time).rounded(.down)) - first) / 4
        return parts.last { $0.bar <= bar }?.mood ?? .intro
    }
}
