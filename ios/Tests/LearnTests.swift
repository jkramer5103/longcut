import XCTest
@testable import Longcut

final class LearnTests: XCTestCase {
    private let zero = [Float](repeating: 0, count: Feat.count)

    private func feats(_ set: [Int: Int]) -> [Int] { (0..<Feat.count).map { set[$0] ?? 0 } }
    private func walk(_ liked: Bool?, walked: Double = 1000, arrived: Bool = true, segs: [Seg]? = nil) -> Walk {
        let s = segs ?? [Seg(i: 0, beauty: 50, lenM: 1000, durS: 700, f: feats([Feat.sea: 255, Feat.ugly: 255]))]
        let r = Route(kind: .scenic, durS: 700, lenM: 1000, upM: 0, downM: 0, beauty: 50, line: [], segs: s)
        return Walk(id: 1, end: 2, profile: .foot, to: "", route: r, walkedM: walked, arrived: arrived, liked: liked)
    }

    func testLikedRaisesPresentFeaturesOnlyInSmallSteps() {
        let l = learn(zero, walk(true))
        XCTAssertEqual(l[Feat.sea], 0.08, accuracy: 1e-6)
        XCTAssertEqual(l[Feat.ugly], 0)
        XCTAssertEqual(l[Feat.forest], 0)
    }

    func testDislikedLowersIncludingUgly() {
        let l = learn(zero, walk(false))
        XCTAssertEqual(l[Feat.sea], -0.08, accuracy: 1e-6)
        XCTAssertEqual(l[Feat.ugly], -0.08, accuracy: 1e-6)
    }

    func testLimitsHold() {
        var up = zero, down = zero
        for _ in 0..<20 {
            up = learn(up, walk(true))
            down = learn(down, walk(false))
        }
        XCTAssertEqual(up[Feat.sea], 0.5, accuracy: 1e-6)
        XCTAssertEqual(down[Feat.sea], -0.5, accuracy: 1e-6)
        XCTAssertEqual(forget(zero, walk(false))[Feat.ugly], 0)
    }

    func testShortOrUnansweredChangesNothing() {
        XCTAssertEqual(learn(zero, walk(true, walked: 299)), zero)
        XCTAssertEqual(learn(zero, walk(nil)), zero)
    }

    func testChangedAnswerCountsOnce() {
        let first = walk(true)
        var changed = first
        changed.liked = false
        let after = learn(forget(learn(zero, first), first), changed)
        for (a, b) in zip(learn(zero, changed), after) { XCTAssertEqual(a, b, accuracy: 1e-6) }
    }

    func testAbortedWalkOnlyLearnsFromWalkedSegments() {
        let segs = [Seg(i: 0, beauty: 50, lenM: 500, durS: 300, f: feats([Feat.sea: 255])),
                    Seg(i: 1, beauty: 50, lenM: 500, durS: 300, f: feats([Feat.forest: 255]))]
        let l = learn(zero, walk(true, walked: 500, arrived: false, segs: segs))
        XCTAssertEqual(l[Feat.sea], 0.08, accuracy: 1e-6)
        XCTAssertEqual(l[Feat.forest], 0)
    }

    func testTimeWeighs() {
        let segs = [Seg(i: 0, beauty: 50, lenM: 500, durS: 900, f: feats([Feat.sea: 255])),
                    Seg(i: 1, beauty: 50, lenM: 500, durS: 100, f: feats([Feat.forest: 255]))]
        let l = learn(zero, walk(true, segs: segs))
        XCTAssertEqual(l[Feat.sea], 0.08, accuracy: 1e-6)
        XCTAssertEqual(l[Feat.forest], 0)
    }

    /// The way to a shared route has features, the shared part none: neither says anything about taste.
    func testSharedRoutesTeachNothing() {
        var liked = walk(true), disliked = walk(false)
        liked.shared = true
        disliked.shared = true
        XCTAssertEqual(learn(zero, liked), zero)
        XCTAssertEqual(learn(zero, disliked), zero)
    }
}
