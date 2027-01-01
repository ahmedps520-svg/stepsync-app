import XCTest
@testable import StepCore

final class RatingTests: XCTestCase {
    private struct Item: Decodable {
        var id: String
        var rating: Int
    }

    /// The flames on a song fit the steps this app makes for it. They are shared
    /// with the website, where the steps differ a little, so they may be one off.
    func testTheFlamesFitTheSteps() throws {
        let music = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("StepSync/Music")
        let songs = try JSONDecoder().decode([Item].self, from: Data(contentsOf: music.appendingPathComponent("songs.json")))
        XCTAssertEqual(songs.count, 48)
        var demands: [Int: [Double]] = [:]
        for s in songs {
            let a = try PropertyListDecoder().decode(Analysis.self, from: Data(contentsOf: music.appendingPathComponent("\(s.id).beats")))
            let demand = Rating.demand(a, seed: s.id), own = 1 + Rating.edges.filter { demand >= $0 }.count
            XCTAssertEqual(own, Rating.of(a, seed: s.id))
            XCTAssertLessThanOrEqual(abs(own - s.rating), 1, s.id)
            demands[s.rating, default: []].append(demand)
        }
        XCTAssertEqual(demands.keys.sorted(), [1, 2, 3, 4])
        let means: [Double] = (1...4).map { (n: Int) -> Double in
            let group: [Double] = demands[n] ?? []
            return group.reduce(0, +) / Double(max(1, group.count))
        }
        for i in 1..<4 { XCTAssertGreaterThan(means[i], means[i - 1] + 0.05) }
        for n in 1...4 { XCTAssertGreaterThanOrEqual(demands[n]!.count, 8) }
    }

    func testMoreStepsAreMoreDemanding() {
        func steps(_ gap: Double, same: Bool = false, hold: Bool = false) -> [Note] {
            (0..<60).map { (i: Int) -> Note in
                let foot: Foot = same || i % 2 == 0 ? .left : .right
                let length: Double = hold && i % 8 == 0 ? 3 * gap : 0
                return Note(time: Double(i) * gap, foot: foot, length: length)
            }
        }
        XCTAssertGreaterThan(Rating.effort(steps(0.4)), Rating.effort(steps(0.6)))
        XCTAssertGreaterThan(Rating.effort(steps(0.6, same: true)), Rating.effort(steps(0.6)))
        XCTAssertGreaterThan(Rating.effort(steps(0.6, hold: true)), Rating.effort(steps(0.6)))
        XCTAssertEqual(Rating.effort([]), 0)
    }
}
