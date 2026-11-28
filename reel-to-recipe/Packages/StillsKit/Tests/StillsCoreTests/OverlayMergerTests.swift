import Foundation
import Testing
@testable import StillsCore

@Suite struct OverlayMergerTests {
    func obs(_ t: Double, _ s: String, _ c: Double = 0.1) -> TextObservation {
        TextObservation(time: t, text: s, coverage: c)
    }

    @Test func mergesConsecutiveSimilarText() {
        let o = [obs(0, "200g Noodles", 0.1), obs(1, "200g noodles!", 0.2), obs(2, "200g noodles", 0.15),
                 obs(5, "Add chili oil", 0.1)]
        let m = OverlayMerger.merge(o, sampleInterval: 1)
        #expect(m.count == 2)
        #expect(m[0].start == 0 && m[0].end == 3)
        #expect(m[0].coverage == 0.2)
        #expect(m[0].text == "200g noodles" || m[0].text == "200g Noodles" || m[0].text == "200g noodles!")
        #expect(m[1].text == "Add chili oil")
        #expect(m[1].start == 5 && m[1].end == 6)
    }

    @Test func gapSplitsOverlays() {
        let o = [obs(0, "Stir well"), obs(1, "Stir well"), obs(4, "Stir well")]
        let m = OverlayMerger.merge(o, sampleInterval: 1)
        #expect(m.count == 2)
    }

    @Test func mostFrequentVariantWins() {
        let o = [obs(0, "Soy sauce"), obs(1, "Soy sauce"), obs(2, "Soy sauc3")]
        let m = OverlayMerger.merge(o, sampleInterval: 1)
        #expect(m.count == 1)
        #expect(m[0].text == "Soy sauce")
    }

    @Test func dropsWatermarksHandlesPlatformsAndNoise() {
        var o: [TextObservation] = []
        for t in 0..<10 { o.append(obs(Double(t), "@chef.maria")); o.append(obs(Double(t), "Persistent Logo Text")) }
        o.append(obs(2, "TikTok")); o.append(obs(3, "ab")); o.append(obs(4, "Mix the sauce"))
        let m = OverlayMerger.merge(o, sampleInterval: 1)
        #expect(m.map(\.text) == ["Mix the sauce"])
    }

    @Test func handleDroppedEvenWithFewSamples() {
        let m = OverlayMerger.merge([obs(0, "@someone"), obs(0, "Fold gently")], sampleInterval: 1)
        #expect(m.map(\.text) == ["Fold gently"])
    }
}
