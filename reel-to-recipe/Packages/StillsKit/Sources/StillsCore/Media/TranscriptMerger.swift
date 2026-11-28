import Foundation

/// Tidies raw speech-recognition results into transcript segments.
public enum TranscriptMerger {
    /// Drops empty segments and merges ones shorter than `minDuration` seconds (or under
    /// `minCharacters` characters) into the previous segment, or the next if first.
    public static func merge(_ segments: [TranscriptSegment], minDuration: Double = 1.0, minCharacters: Int = 12) -> [TranscriptSegment] {
        let cleaned = segments
            .map { TranscriptSegment(start: $0.start, end: max($0.end, $0.start), text: $0.text.trimmingCharacters(in: .whitespacesAndNewlines)) }
            .filter { !$0.text.isEmpty }
            .sorted { $0.start < $1.start }
        var out: [TranscriptSegment] = []
        var pending: TranscriptSegment?
        for seg in cleaned {
            var current = seg
            if let p = pending {
                current = TranscriptSegment(start: p.start, end: max(p.end, seg.end), text: p.text + " " + seg.text)
                pending = nil
            }
            let short = (current.end - current.start) < minDuration || current.text.count < minCharacters
            if short, let last = out.last, (current.start - last.end) < 2 {
                out.removeLast()
                out.append(TranscriptSegment(start: last.start, end: max(last.end, current.end), text: last.text + " " + current.text))
            } else if short, out.isEmpty {
                pending = current
            } else {
                out.append(current)
            }
        }
        if let p = pending { out.append(p) }
        return out
    }
}
