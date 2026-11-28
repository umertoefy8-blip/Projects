import Testing
import Foundation
@testable import StillsCore

@Suite("Media helpers")
struct MediaHelpersTests {
    @Test func planUsesFullRateForShortVideo() {
        let t = SamplingPlan.times(duration: 10, sampleFPS: 2, maxSamples: 600)
        #expect(t.count == 20)
        #expect(t.first == 0.25)
        #expect(t.allSatisfy { $0 >= 0 && $0 < 10 })
        #expect(zip(t, t.dropFirst()).allSatisfy { $0 < $1 })
    }

    @Test func planCapsSamplesForLongVideo() {
        let t = SamplingPlan.times(duration: 1000, sampleFPS: 2, maxSamples: 600)
        #expect(t.count == 600)
        #expect(t.last! < 1000)
        #expect(SamplingPlan.effectiveFPS(duration: 1000, sampleFPS: 2, maxSamples: 600) == 0.6)
    }

    @Test func planHandlesTinyAndInvalid() {
        #expect(SamplingPlan.times(duration: 0.2, sampleFPS: 2, maxSamples: 600).count == 1)
        #expect(SamplingPlan.times(duration: 0, sampleFPS: 2, maxSamples: 600).isEmpty)
        #expect(SamplingPlan.times(duration: .nan, sampleFPS: 2, maxSamples: 600).isEmpty)
        #expect(SamplingPlan.times(duration: 5, sampleFPS: 0, maxSamples: 600).isEmpty)
        #expect(SamplingPlan.ocrInterval(fps: 2, ocrEvery: 2) == 1)
    }

    @Test func fillNearest() {
        #expect(SamplingPlan.fillNearest([0.1, nil, nil, 0.4, nil]) == [0.1, 0.1, 0.4, 0.4, 0.4])
        #expect(SamplingPlan.fillNearest([nil, nil]) == [0, 0])
        #expect(SamplingPlan.fillNearest([]).isEmpty)
    }

    @Test func scenesSplitAtLargeDistances() {
        var d = [Double](repeating: 0.1, count: 20)
        d[0] = 0
        d[8] = 0.9
        d[15] = 0.9
        let s = SceneSegmenter.sceneIndices(distances: d, minSceneLength: 3)
        #expect(s.count == 20)
        #expect(s[7] == 0)
        #expect(s[8] == 1)
        #expect(s[14] == 1)
        #expect(s[15] == 2)
        #expect(s.last == 2)
    }

    @Test func scenesRespectMinLength() {
        var d = [Double](repeating: 0.05, count: 20)
        d[0] = 0
        d[5] = 0.9
        d[6] = 0.9
        let s = SceneSegmenter.sceneIndices(distances: d, minSceneLength: 3)
        #expect(s[5] == 1)
        #expect(s[6] == 1)
    }

    @Test func scenesFlatAndEmpty() {
        #expect(SceneSegmenter.sceneIndices(distances: []).isEmpty)
        #expect(SceneSegmenter.sceneIndices(distances: [0]) == [0])
        let flat = SceneSegmenter.sceneIndices(distances: [Double](repeating: 0.01, count: 30))
        #expect(Set(flat) == [0])
    }

    @Test func normalizeIsMonotonicAndBounded() {
        #expect(SharpnessScale.normalize(variance: 0) == 0)
        #expect(SharpnessScale.normalize(variance: .nan) == 0)
        #expect(SharpnessScale.normalize(variance: 1e9) == 1)
        let a = SharpnessScale.normalize(variance: 50)
        let b = SharpnessScale.normalize(variance: 500)
        #expect(a > 0 && a < b && b < 1)
    }

    @Test func laplacianFlatVsCheckerboard() {
        let w = 16, h = 16
        let flat = [UInt8](repeating: 128, count: w * h)
        #expect(SharpnessScale.laplacianVariance(pixels: flat, width: w, height: h) == 0)
        var checker = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h { for x in 0..<w { checker[y * w + x] = (x + y) % 2 == 0 ? 255 : 0 } }
        let v = SharpnessScale.laplacianVariance(pixels: checker, width: w, height: h)
        #expect(v > 100_000)
        #expect(SharpnessScale.normalize(variance: v) == 1)
        #expect(SharpnessScale.laplacianVariance(pixels: [1, 2], width: 2, height: 1) == 0)
    }

    @Test func laplacianHonoursStride() {
        let w = 8, h = 8, stride = 12
        var px = [UInt8](repeating: 0, count: stride * h)
        for y in 0..<h { for x in 0..<w { px[y * stride + x] = (x + y) % 2 == 0 ? 255 : 0 } }
        let v = SharpnessScale.laplacianVariance(pixels: px, width: w, height: h, bytesPerRow: stride)
        #expect(v > 100_000)
    }

    @Test func mergeDropsEmptyAndFoldsShort() {
        let segs = [
            TranscriptSegment(start: 0, end: 4, text: "Chop the onions finely and set aside."),
            TranscriptSegment(start: 4.1, end: 4.5, text: "okay"),
            TranscriptSegment(start: 5, end: 5.5, text: "   "),
            TranscriptSegment(start: 6, end: 10, text: "Now heat the oil in a large pan."),
        ]
        let m = TranscriptMerger.merge(segs)
        #expect(m.count == 2)
        #expect(m[0].text.hasSuffix("okay"))
        #expect(m[0].end == 4.5)
        #expect(m[1].start == 6)
    }

    @Test func mergeLeadingShortJoinsNext() {
        let m = TranscriptMerger.merge([
            TranscriptSegment(start: 0, end: 0.4, text: "Hi"),
            TranscriptSegment(start: 0.5, end: 5, text: "today we are making pasta"),
        ])
        #expect(m.count == 1)
        #expect(m[0].text == "Hi today we are making pasta")
        #expect(TranscriptMerger.merge([]).isEmpty)
    }
}
