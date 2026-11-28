import Foundation
import Testing
@testable import StillsCore

@Suite struct FrameSelectorTests {
    func frame(_ t: Double, score: Double, scene: Int = 0) -> FrameCandidate {
        FrameCandidate(id: FrameCandidate.id(for: t), time: t,
                       metrics: FrameMetrics(sharpness: 0.5, aesthetics: 0.5, textCoverage: 0, sceneIndex: scene),
                       score: score, fileName: "x.jpg")
    }

    @Test func scoreFormula() {
        let m = FrameMetrics(sharpness: 1, aesthetics: 1, textCoverage: 0)
        #expect(abs(FrameSelector.score(m) - 1) < 1e-9)
        let t = FrameMetrics(sharpness: 1, aesthetics: 0, textCoverage: 0.5)
        #expect(abs(FrameSelector.score(t) - 0.45) < 1e-9)
        let u = FrameMetrics(sharpness: 1, aesthetics: 1, textCoverage: 0, isUtility: true)
        #expect(abs(FrameSelector.score(u) - 0.3) < 1e-9)
        let low = FrameMetrics(sharpness: 0, aesthetics: 0, textCoverage: 1)
        #expect(FrameSelector.score(low) == 0)
    }

    @Test func shortlistPrefersSceneBestAndSpacing() {
        let frames = [
            frame(0, score: 0.9, scene: 0), frame(0.5, score: 0.95, scene: 0),
            frame(5, score: 0.2, scene: 1), frame(6, score: 0.8, scene: 0),
            frame(10, score: 0.6, scene: 2),
        ]
        let two = FrameSelector.shortlist(frames, maxCount: 3, minSpacing: 0.75)
        // Scene bests: 0.5 (0.95), 10 (0.6), 5 (0.2); the 0.8 frame loses to them.
        #expect(two.map(\.time) == [0.5, 5, 10])
        let all = FrameSelector.shortlist(frames, maxCount: 10, minSpacing: 0.75)
        // 0 is within 0.75 s of 0.5 so it is skipped.
        #expect(all.map(\.time) == [0.5, 5, 6, 10])
        #expect(FrameSelector.shortlist([], maxCount: 3).isEmpty)
    }

    @Test func bestInWindow() {
        let frames = [frame(1, score: 0.3), frame(2, score: 0.9), frame(3, score: 0.5), frame(8, score: 0.7)]
        #expect(FrameSelector.best(in: frames, from: 0.5, to: 3.5)?.time == 2)
        #expect(FrameSelector.best(in: frames, from: 3.5, to: 0.5)?.time == 2)
    }

    @Test func nearestTieGoesToHigherScore() {
        let frames = [frame(3, score: 0.5), frame(8, score: 0.7)]
        #expect(FrameSelector.best(in: frames, from: 5, to: 6)?.time == 8)
        #expect(FrameSelector.best(in: [], from: 0, to: 1) == nil)
    }
}
