import Foundation

/// One 0…1 value per character of a lyric line: how far the karaoke sweep has
/// passed it. The desktop lyrics and the menu bar item share it, so both
/// colour a line the same way.
@MainActor
enum LyricLineReveal {
    static func progress(for line: LyricLine, in lines: [LyricLine], at time: TimeInterval) -> [Double] {
        if let words = line.words, !words.isEmpty {
            let syllables = words.map {
                LyricSyllable(text: $0.text, startTime: $0.start, endTime: $0.end)
            }
            var values = TimedLyricTextBuilder.attributes(from: syllables).map {
                LyricHighlightRevealProgress.progress(
                    playbackTime: time, timing: $0, detectionMode: .character, durationThreshold: 0.95
                )
            }
            let joined = words.map(\.text).joined()
            if joined.count != line.text.count {
                let leading = joined.count - joined.drop(while: \.isWhitespace).count
                values = Array(values.dropFirst(leading).prefix(line.text.count))
            }
            return values
        }
        // Only line-level timing exists, so sweep the line over the time it
        // stays up.
        let next = lines.firstIndex(where: { $0.id == line.id }).flatMap { index -> TimeInterval? in
            let next = lines.index(after: index)
            return next < lines.endIndex ? lines[next].time : nil
        }
        let span = min(max((next ?? line.time + 4) - line.time, 0.6), 8)
        let played = min(max((time - line.time) / span, 0), 1) * Double(line.text.count)
        return (0..<line.text.count).map { min(max(played - Double($0), 0), 1) }
    }
}
