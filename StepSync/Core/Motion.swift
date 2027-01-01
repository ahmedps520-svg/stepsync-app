import Foundation

/// Notices movement on the left and right side of the camera picture.
///
/// Nothing here knows what a foot looks like. Every frame is compared with the
/// picture from a tenth of a second ago. The movement of the phone itself is
/// taken out first. What still changed must have moved on its own, and the side
/// it happened on tells which foot it was. Any kind of step works.
/// Times are in milliseconds.
final class Motion {
    static let width = 160
    private static let back = 100.0  // ms between the two compared pictures
    private static let cell = 8

    enum Sensitivity: String, Codable, CaseIterable { case low, normal, high }

    struct Foot {
        var level = 0.0  // how much moves right now, a clear step is 5 or more
        var need = 1.2  // the level that counts as a step right now
        var moving = false
        var began = 0.0
        var seen = 0.0
        var x = 0.5
        var y = 0.5
        var started = false
        var fresh = false  // not the second half of the same step
        var landed: Double?  // when a movement ended, usually the landing
    }
    struct Result {
        var ready = false
        var dark = false
        var shaky = false
        var feet = [Foot(), Foot()]
    }
    struct Map {
        var columns: Int
        var rows: Int
        var cells: [Float]
    }
    struct Side {
        var all = 0.0, x = 0.0, y = 0.0, level = 0.0
    }
    final class State {
        var level = 0.0, calm = 0.3, need = 1.2, moving = false, began = 0.0, ended = -Double.infinity
        var peak = 0.0, trough = 0.0, x: Double, y = 0.5
        fileprivate var before: [Layer]?
        init(x: Double) { self.x = x }
    }
    fileprivate final class Layer {
        let w: Int, h: Int
        var data: [Float], gx: [Float], gy: [Float]
        init(_ w: Int, _ h: Int) {
            self.w = w
            self.h = h
            data = [Float](repeating: 0, count: w * h)
            gx = data
            gy = data
        }
    }
    typealias Pose = [Double]  // tx, ty, zoom, turn, gain, light

    var divider = 0.5
    var auto = true  // let the divider follow the feet
    var both = false  // the song asks for both feet right now
    var sensitivity: Sensitivity { didSet { limit = Self.limit(sensitivity) } }
    private(set) var map: Map?
    private(set) var pose: Pose = [0, 0, 0, 0, 0, 0]
    private(set) var sides = [State(x: 0.25), State(x: 0.75)]
    private let sync: Sync?
    private var limit: Double
    private var past: [(time: Double, layers: [Layer])] = []
    private var quietUntil = -Double.infinity
    private var dark = false
    private var seen = 0.0
    private var middle = Middle()

    init(sensitivity: Sensitivity = .normal, sync: Sync? = nil) {
        self.sensitivity = sensitivity
        self.sync = sync
        limit = Self.limit(sensitivity)
    }
    private static func limit(_ s: Sensitivity) -> Double { s == .low ? 2 : s == .high ? 0.55 : 1 }

    func reset() {
        past = []
        quietUntil = -.infinity
        dark = false
        map = nil
        middle = Middle()
        sync?.reset()
        sides = [State(x: 0.25), State(x: 0.75)]
    }

    /// Ignores the picture for a moment, for example while the light changes.
    func settle(_ time: Double) {
        past = []
        map = nil
        sync?.reset()
        quietUntil = time
        for s in sides {
            s.moving = false
            s.level = 0
        }
    }

    func update(gray: [Float], time: Double) -> Result {
        seen = time - Self.back * 0.5
        var sum: Float = 0
        var i = 0
        while i < gray.count { sum += gray[i]; i += 61 }
        dark = sum * 61 / Float(gray.count) < 14
        // Uncovering the lens is not a step.
        if dark { settle(time + 200) }
        let now = Self.layers(gray)
        if past.first?.layers[0].h != now[0].h { past = [] }
        past.removeAll { time - $0.time >= 260 }
        // The picture closest to a tenth of a second old.
        var old: (time: Double, layers: [Layer])?
        for p in past {
            if let o = old, abs(time - o.time - Self.back) < abs(time - p.time - Self.back) { continue }
            old = p
        }
        let before = past.last?.time ?? time
        past.append((time, now))
        guard let old, time - old.time >= 45, time >= quietUntil else { return result() }
        pose = Self.align(old.layers, now)
        let map = Self.changes(old.layers, now, pose)
        self.map = map
        let scale = Self.back / (time - old.time)
        let split = weigh(map, scale, time - before)
        sync?.update(self, split, scale, time)
        return result([follow(0, time, old.layers), follow(1, time, old.layers)])
    }

    // MARK: - Pictures

    /// The picture at half and quarter size, slightly blurred, with its slopes.
    private static func layers(_ gray: [Float]) -> [Layer] {
        var w = width, h = gray.count / width
        var source = gray
        return (0..<2).map { _ in
            let layer = Layer(w / 2, h / 2)
            let W = layer.w, H = layer.h
            var small = [Float](repeating: 0, count: W * H)
            source.withUnsafeBufferPointer { s in
                small.withUnsafeMutableBufferPointer { out in
                    for y in 0..<H {
                        for x in 0..<W {
                            let i = 2 * y * w + 2 * x
                            out[y * W + x] = (s[i] + s[i + 1] + s[i + w] + s[i + w + 1]) / 4
                        }
                    }
                }
            }
            layer.data = small
            small.withUnsafeBufferPointer { d in
                layer.data.withUnsafeMutableBufferPointer { soft in
                    for y in 1..<H - 1 {
                        for i in y * W + 1..<y * W + W - 1 {
                            let cross = d[i - 1] + d[i + 1] + d[i - W] + d[i + W]
                            let corner = d[i - W - 1] + d[i - W + 1] + d[i + W - 1] + d[i + W + 1]
                            soft[i] = (4 * d[i] + 2 * cross + corner) / 16
                        }
                    }
                    for y in 1..<H - 1 {
                        for i in y * W + 1..<y * W + W - 1 {
                            layer.gx[i] = (soft[i + 1] - soft[i - 1]) / 2
                            layer.gy[i] = (soft[i + W] - soft[i - W]) / 2
                        }
                    }
                }
            }
            w = W
            h = H
            source = small
            return layer
        }
    }

    private static let unit = [1, 1, 0.05, 0.05, 0.02, 1]
    private static let most = [3, 3, 0.05, 0.05, 0.2, 30]
    // A gentle pull towards no change keeps a blank floor stable.
    private static let pull = [0.01, 0.01, 0.4, 0.4, 0.4, 0.02]

    private static func solve(_ A: inout [Double], _ b: inout [Double], _ n: Int) -> Bool {
        for i in 0..<n {
            var p = i
            for r in i + 1..<max(n, i + 1) where abs(A[r * n + i]) > abs(A[p * n + i]) { p = r }
            if abs(A[p * n + i]) < 1e-9 { return false }
            if p != i {
                for c in 0..<n { A.swapAt(i * n + c, p * n + c) }
                b.swapAt(i, p)
            }
            for r in i + 1..<max(n, i + 1) {
                let f = A[r * n + i] / A[i * n + i]
                for c in i..<n { A[r * n + c] -= f * A[i * n + c] }
                b[r] -= f * b[i]
            }
        }
        for i in stride(from: n - 1, through: 0, by: -1) {
            for c in i + 1..<max(n, i + 1) { b[i] -= A[i * n + c] * b[c] }
            b[i] /= A[i * n + i]
        }
        return true
    }

    /// How the phone moved between two pictures: shift, zoom and turn, plus a
    /// change in brightness. Whatever moves differently gets little say.
    private static func fit(_ old: Layer, _ now: Layer, _ start: Pose, rounds: Int, reach: Double) -> Pose {
        let n = 6, w = old.w, h = old.h
        let cx = Double(w - 1) / 2, cy = Double(h - 1) / 2
        let step = w > 60 ? 2 : 1
        var pose = start
        var done = false
        old.data.withUnsafeBufferPointer { a in
            old.gx.withUnsafeBufferPointer { gx in
                old.gy.withUnsafeBufferPointer { gy in
                    now.data.withUnsafeBufferPointer { d in
                        for round in 0..<rounds where !done {
                            var A = [Double](repeating: 0, count: n * n)
                            var B = [Double](repeating: 0, count: n)
                            // Start tolerant, then listen only to what agrees.
                            let strict = reach * max(0.35, 1 - Double(round) * 0.22)
                            let (tx, ty, zoom, turn, gain, light) = (pose[0], pose[1], pose[2], pose[3], pose[4], pose[5])
                            A.withUnsafeMutableBufferPointer { A in
                                B.withUnsafeMutableBufferPointer { B in
                                    withUnsafeTemporaryAllocation(of: Double.self, capacity: n) { J in
                                        var y = 2
                                        while y < h - 2 {
                                            var x = 2
                                            while x < w - 2 {
                                                defer { x += step }
                                                let i = y * w + x
                                                let sx = Double(gx[i]), sy = Double(gy[i])
                                                let slope = (sx * sx + sy * sy).squareRoot()
                                                if slope < 0.6 { continue }
                                                let u = Double(x) - cx, v = Double(y) - cy
                                                let X = Double(x) + tx + zoom * u - turn * v
                                                let Y = Double(y) + ty + zoom * v + turn * u
                                                if !(X >= 1 && Y >= 1 && X < Double(w - 2) && Y < Double(h - 2)) { continue }
                                                let ix = Int(X), iy = Int(Y)
                                                let k = iy * w + ix
                                                let fx = X - Double(ix), fy = Y - Double(iy)
                                                let top = Double(d[k]) * (1 - fx) + Double(d[k + 1]) * fx
                                                let low = Double(d[k + w]) * (1 - fx) + Double(d[k + w + 1]) * fx
                                                let own = Double(a[i])
                                                let error = top * (1 - fy) + low * fy - own * (1 + gain) - light
                                                // In pixels of movement, so a bold edge counts no more
                                                // than a faint line on the floor.
                                                let size = slope + 2.5
                                                let off = error / size / strict
                                                let calm = 1 + off * off
                                                let keep = 1 / (calm * calm) / (size * size)
                                                J[0] = sx
                                                J[1] = sy
                                                J[2] = (sx * u + sy * v) * 0.05
                                                J[3] = (sy * u - sx * v) * 0.05
                                                J[4] = -own * 0.02
                                                J[5] = -1
                                                for r in 0..<n {
                                                    let g = keep * J[r]
                                                    B[r] -= g * error
                                                    for c in r..<n { A[r * n + c] += g * J[c] }
                                                }
                                            }
                                            y += step
                                        }
                                    }
                                }
                            }
                            for r in 0..<n {
                                A[r * n + r] += pull[r]
                                for c in 0..<r { A[r * n + c] = A[c * n + r] }
                            }
                            guard solve(&A, &B, n) else { done = true; break }
                            for r in 0..<n { pose[r] += max(-most[r], min(most[r], B[r] * unit[r])) }
                            if abs(B[0]) + abs(B[1]) < 0.02 { done = true }
                        }
                    }
                }
            }
        }
        return pose
    }
    private static func align(_ old: [Layer], _ now: [Layer]) -> Pose {
        var p = fit(old[1], now[1], [0, 0, 0, 0, 0, 0], rounds: 7, reach: 1.4)
        p[0] *= 2
        p[1] *= 2
        return fit(old[0], now[0], p, rounds: 5, reach: 1.1)
    }

    /// How far each patch of the picture moved on its own, in pixels.
    private static func changes(_ old: [Layer], _ now: [Layer], _ pose: Pose) -> Map {
        let a = old[0], b = now[0], w = a.w, h = a.h
        let columns = w / cell, rows = h / cell
        var cells = [Float](repeating: 0, count: columns * rows)
        let cx = Double(w - 1) / 2, cy = Double(h - 1) / 2
        var error = [Float](repeating: -1, count: w * h)
        var slope = [Float](repeating: 0, count: w * h)
        var spread = [Int](repeating: 0, count: 64)
        var count = 0
        let (tx, ty, zoom, turn, gain, light) = (pose[0], pose[1], pose[2], pose[3], pose[4], pose[5])
        a.data.withUnsafeBufferPointer { ad in
            b.data.withUnsafeBufferPointer { d in
                a.gx.withUnsafeBufferPointer { ax in
                    a.gy.withUnsafeBufferPointer { ay in
                        b.gx.withUnsafeBufferPointer { bx in
                            b.gy.withUnsafeBufferPointer { by in
                                for y in 0..<rows * cell {
                                    for x in 0..<columns * cell {
                                        let u = Double(x) - cx, v = Double(y) - cy
                                        let X = Double(x) + tx + zoom * u - turn * v
                                        let Y = Double(y) + ty + zoom * v + turn * u
                                        if !(X >= 1 && Y >= 1 && X < Double(w - 2) && Y < Double(h - 2)) { continue }
                                        let ix = Int(X), iy = Int(Y)
                                        let k = iy * w + ix, i = y * w + x
                                        let fx = Float(X - Double(ix)), fy = Float(Y - Double(iy))
                                        let value = (d[k] * (1 - fx) + d[k + 1] * fx) * (1 - fy) + (d[k + w] * (1 - fx) + d[k + w + 1] * fx) * fy
                                        let e = abs(value - ad[i] * Float(1 + gain) - Float(light))
                                        error[i] = e
                                        slope[i] = max(ax[i] * ax[i] + ay[i] * ay[i], bx[k] * bx[k] + by[k] * by[k]).squareRoot()
                                        spread[min(63, Int(e * 16))] += 1
                                        count += 1
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        // Most of the picture stands still. What differs there is camera noise.
        var half = 0, seen = 0
        while half < 63 {
            seen += spread[half]
            if Double(seen) >= Double(count) / 2 { break }
            half += 1
        }
        let noise = Float(max(0.4, min(1.6, 2.5 * Double(half + 1) / 16)))
        for c in cells.indices {
            let start = c / columns * cell * w + c % columns * cell
            var diff: Float = 0, edge: Float = 0
            var n = 0
            for y in 0..<cell {
                for i in start + y * w..<start + y * w + cell where error[i] >= 0 {
                    diff += max(0, error[i] - noise)
                    edge += slope[i]
                    n += 1
                }
            }
            if Double(n) > Double(cell * cell) / 3 { cells[c] = min(3, diff / (edge + 2.2 * Float(n))) }
        }
        return Map(columns: columns, rows: rows, cells: cells)
    }

    // MARK: - Feet

    /// Where the two feet are, learned from where single feet moved. The phone
    /// drifts in the hand, so the line between left and right has to follow.
    private struct Middle {
        static let count = 24
        var bins = [Double](repeating: 0, count: count)
        /// Takes the center of one movement and returns the middle between both
        /// feet, or nil while only one of them has moved.
        mutating func add(_ x: Double, _ weight: Double) -> Double? {
            let count = Self.count
            for i in 0..<count { bins[i] *= 0.985 }
            bins[max(0, min(count - 1, Int(x * Double(count))))] += weight
            let all = bins.reduce(0, +)
            let sum = bins.enumerated().reduce(0) { $0 + $1.1 * (Double($1.0) + 0.5) }
            var left = 0.0, leftSum = 0.0, best = 0.0
            var middle: Double?
            for i in 0..<count - 1 {
                left += bins[i]
                leftSum += bins[i] * (Double(i) + 0.5)
                let right = all - left
                if left < 0.12 * all || right < 0.12 * all || all < 2 { continue }
                let a = leftSum / left, b = (sum - leftSum) / right
                let score = left * right * (b - a) * (b - a)
                if score <= best { continue }
                best = score
                // One foot also wanders a little. Two feet are further apart.
                middle = (b - a) / Double(count) > 0.16 ? (a + b) / 2 / Double(count) : nil
            }
            return middle
        }
    }

    private func split(_ map: Map) -> (sides: [Side], single: Bool, total: Double, center: Double) {
        var sides = [Side(), Side()]
        var square = 0.0
        for (i, v) in map.cells.enumerated() {
            // Slight changes are leftovers of the phone's own movement.
            let m = Double(v) - 0.1
            if m <= 0 { continue }
            let x = (Double(i % map.columns) + 0.5) / Double(map.columns)
            let y = (Double(i / map.columns) + 0.5) / Double(map.rows)
            let right = max(0, min(1, (x - divider) * Double(map.columns) + 0.5))
            square += m * x * x
            for side in 0...1 {
                let k = m * (side == 1 ? right : 1 - right)
                sides[side].all += k
                sides[side].x += k * x
                sides[side].y += k * y
            }
        }
        let total = sides[0].all + sides[1].all
        let center = total > 0 ? (sides[0].x + sides[1].x) / total : 0
        // A movement in one narrow place is a single foot, even on the line.
        let single = total > 0 && square / total - center * center < 0.15 * 0.15
        if single {
            let own = center > divider ? 1 : 0
            sides[own].all += sides[1 - own].all
            sides[own].x += sides[1 - own].x
            sides[own].y += sides[1 - own].y
            sides[1 - own] = Side()
        }
        // What happens on both sides at once is mostly the phone or the body.
        let shared = min(sides[0].all, sides[1].all)
        for i in 0...1 { sides[i].level = sides[i].all - (both ? 0.25 : 0.75) * shared }
        return (sides, single, total, center)
    }

    private func weigh(_ map: Map, _ scale: Double, _ passed: Double) -> [Side] {
        let (split, single, total, center) = split(map)
        if single, auto, total * scale > 1.2, let m = middle.add(center, min(1, total * scale / 4)) {
            divider += 0.12 * (max(0.2, min(0.8, m)) - divider)
        }
        // A flicker lasts one frame, a movement several.
        let fresh = 1 - pow(0.3, passed / 33)
        for (i, s) in sides.enumerated() {
            s.level += fresh * (split[i].level * scale - s.level)
            if split[i].all > 0.4 {
                s.x += 0.4 * (split[i].x / split[i].all - s.x)
                s.y += 0.4 * (split[i].y / split[i].all - s.y)
            }
        }
        return split
    }

    /// Lifting a foot and putting it down again is one step, even with a pause
    /// in between. While the foot is up, the picture still differs from the one
    /// before the step.
    private func landing(_ s: State, _ side: Int, _ old: [Layer]) -> Bool {
        let pause = s.began - s.ended
        if pause < 60 { return true }
        guard pause <= 450, let before = s.before, before[0].h == old[0].h else { return false }
        let map = Self.changes(before, old, Self.align(before, old))
        return split(map).sides[side].level > 0.5 * max(s.peak, s.need)
    }

    private struct Change {
        var started = false
        var fresh = false
        var landed: Double?
    }
    /// One movement runs from the first clear change until it dies down.
    private func follow(_ side: Int, _ time: Double, _ old: [Layer]) -> Change {
        let s = sides[side], other = sides[1 - side]
        // A steady phone lets small steps through. A restless one asks for
        // more, but never for more than a clear step gives.
        var start = max(0.25, min(4, 0.25 + 3.5 * s.calm)) * limit
        if let sync { start *= 1 - 0.75 * max(0, min(1, 3 * sync.sure[side] - 1.5)) }
        s.need = start
        if !s.moving {
            s.trough = min(s.trough, s.level)
            // A foot that swings across the middle also stirs the other side.
            if s.level > max(start, 1.4 * s.trough), s.level > 0.45 * other.level {
                s.moving = true
                s.began = time - Self.back * 0.5
                let fresh = !landing(s, side, old)
                if fresh { s.before = old }
                s.peak = s.level
                return Change(started: true, fresh: fresh)
            }
            s.calm += 0.05 * (min(s.level, 2) - s.calm)
            return Change()
        }
        s.peak = max(s.peak * 0.985, s.level)
        if s.level > max(0.45 * s.peak, 0.6 * start) { return Change() }
        s.moving = false
        s.trough = s.level
        s.ended = time - 78
        return Change(landed: s.ended)
    }

    private func result(_ changes: [Change] = [Change(), Change()]) -> Result {
        Result(
            ready: past.count > 1 && !dark,
            dark: dark,
            // The phone moves so much that small steps drown in it.
            shaky: sides.allSatisfy { $0.calm > 0.9 },
            feet: sides.enumerated().map { i, s in
                Foot(level: s.level, need: s.need, moving: s.moving, began: s.began, seen: seen, x: s.x, y: s.y, started: changes[i].started, fresh: changes[i].fresh, landed: changes[i].landed)
            }
        )
    }
}
