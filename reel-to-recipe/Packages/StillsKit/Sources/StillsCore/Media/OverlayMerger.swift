import Foundation

public enum OverlayMerger {
    /// Merge per-frame OCR into time ranges: near-identical text in consecutive samples becomes
    /// one overlay; persistent watermarks (handle, platform name) and 1–2 character noise are
    /// dropped. `sampleInterval` is the seconds between OCR samples.
    public static func merge(_ observations: [TextObservation], sampleInterval: Double) -> [TextOverlay] {
        let interval = max(sampleInterval, 0.001)
        let items: [(obs: TextObservation, norm: String)] = observations
            .map { ($0, normalize($0.text)) }
            .filter { $0.1.count >= 3 }
            .sorted { $0.0.time < $1.0.time }
        guard !items.isEmpty else { return [] }

        // Watermark detection uses all (non-noise) distinct sample times of the whole input.
        let allTimes = Set(observations.map(\.time))
        var watermarkGroups: [String] = []   // representative normalised texts
        if allTimes.count >= 5 {
            var groups: [(rep: String, times: Set<Double>)] = []
            for item in items {
                if let i = groups.firstIndex(where: { isSame($0.rep, item.norm) }) {
                    groups[i].times.insert(item.obs.time)
                } else {
                    groups.append((item.norm, [item.obs.time]))
                }
            }
            for g in groups where Double(g.times.count) / Double(allTimes.count) >= 0.7 {
                watermarkGroups.append(g.rep)
            }
        }

        struct Track {
            var rep: String
            var firstTime: Double
            var lastTime: Double
            var coverage: Double
            var variants: [String: (count: Int, first: Int)]
        }
        var open: [Track] = []
        var finished: [Track] = []
        var order = 0

        for item in items {
            let t = item.obs.time
            // Close tracks that can no longer continue.
            var stillOpen: [Track] = []
            for tr in open {
                if t - tr.lastTime > 1.5 * interval + 1e-9 { finished.append(tr) } else { stillOpen.append(tr) }
            }
            open = stillOpen
            if let i = open.firstIndex(where: { isSame($0.rep, item.norm) }) {
                open[i].lastTime = max(open[i].lastTime, t)
                open[i].coverage = max(open[i].coverage, item.obs.coverage)
                let key = item.obs.text.trimmingCharacters(in: .whitespacesAndNewlines)
                if var v = open[i].variants[key] {
                    v.count += 1
                    open[i].variants[key] = v
                } else {
                    open[i].variants[key] = (1, order)
                }
            } else {
                var tr = Track(rep: item.norm, firstTime: t, lastTime: t, coverage: item.obs.coverage, variants: [:])
                tr.variants[item.obs.text.trimmingCharacters(in: .whitespacesAndNewlines)] = (1, order)
                open.append(tr)
            }
            order += 1
        }
        finished += open

        var result: [TextOverlay] = []
        for tr in finished {
            if watermarkGroups.contains(where: { isSame($0, tr.rep) }) { continue }
            let text = tr.variants.max { a, b in
                a.value.count != b.value.count ? a.value.count < b.value.count : a.value.first > b.value.first
            }?.key ?? tr.rep
            if isPlatformOrHandle(text) || tr.variants.keys.contains(where: isPlatformOrHandle) { continue }
            result.append(TextOverlay(start: tr.firstTime, end: tr.lastTime + interval, text: text, coverage: tr.coverage))
        }
        return result.sorted { $0.start != $1.start ? $0.start < $1.start : $0.text < $1.text }
    }

    // MARK: helpers

    static let platformNames: Set<String> = ["tiktok", "instagram", "youtube", "reels", "shorts", "capcut"]

    static func isPlatformOrHandle(_ original: String) -> Bool {
        let t = original.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if t.hasPrefix("@"), t.count > 1, !t.contains(" ") { return true }
        return platformNames.contains(normalize(t))
    }

    /// Lowercase, strip punctuation, collapse whitespace.
    static func normalize(_ text: String) -> String {
        var out = ""
        for scalar in text.lowercased().unicodeScalars {
            if CharacterSet.letters.contains(scalar) || CharacterSet.decimalDigits.contains(scalar) {
                out.unicodeScalars.append(scalar)
            } else if CharacterSet.whitespacesAndNewlines.contains(scalar) {
                out.append(" ")
            }
        }
        return out.split(separator: " ").joined(separator: " ")
    }

    static func isSame(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        let maxLen = max(a.count, b.count)
        guard maxLen > 0 else { return true }
        return 1 - Double(levenshtein(a, b)) / Double(maxLen) >= 0.8
    }

    static func levenshtein(_ a: String, _ b: String) -> Int {
        let x = Array(a), y = Array(b)
        if x.isEmpty { return y.count }
        if y.isEmpty { return x.count }
        var prev = Array(0...y.count)
        var cur = [Int](repeating: 0, count: y.count + 1)
        for i in 1...x.count {
            cur[0] = i
            for j in 1...y.count {
                let cost = x[i - 1] == y[j - 1] ? 0 : 1
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost)
            }
            swap(&prev, &cur)
        }
        return prev[y.count]
    }
}
