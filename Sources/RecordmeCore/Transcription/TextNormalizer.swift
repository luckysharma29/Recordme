import Foundation

/// Normalisation used only for *comparing* text (WER scoring, echo detection).
/// Stored transcripts are never normalised (Constitution 1).
public enum TextNormalizer {
    public static func words(_ text: String) -> [String] {
        let lowered = text.lowercased()
        var cleaned = ""
        cleaned.reserveCapacity(lowered.count)
        for scalar in lowered.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) || scalar == "'" {
                cleaned.unicodeScalars.append(scalar)
            } else {
                cleaned.append(" ")
            }
        }
        return cleaned.split(separator: " ").map(String.init)
    }
}

/// Word error rate for the accuracy benchmark. NFR-03, T-QA-01
public struct WordErrorRate: Equatable, Sendable {
    public var substitutions: Int
    public var deletions: Int
    public var insertions: Int
    public var referenceWords: Int

    public init(substitutions: Int, deletions: Int, insertions: Int, referenceWords: Int) {
        self.substitutions = substitutions
        self.deletions = deletions
        self.insertions = insertions
        self.referenceWords = referenceWords
    }

    public var errors: Int { substitutions + deletions + insertions }
    public var value: Double { referenceWords == 0 ? (errors == 0 ? 0 : 1) : Double(errors) / Double(referenceWords) }

    public static func compute(reference: String, hypothesis: String) -> WordErrorRate {
        let ref = TextNormalizer.words(reference)
        let hyp = TextNormalizer.words(hypothesis)
        // Levenshtein over words, tracking the operation mix.
        struct Cell { var cost: Int; var s: Int; var d: Int; var i: Int }
        var prev = (0...hyp.count).map { Cell(cost: $0, s: 0, d: 0, i: $0) }
        for r in stride(from: 1, through: ref.count, by: 1) {
            var row = [Cell(cost: r, s: 0, d: r, i: 0)]
            for h in stride(from: 1, through: hyp.count, by: 1) {
                let same = ref[r - 1] == hyp[h - 1]
                var best = prev[h - 1]
                best.cost += same ? 0 : 1
                if !same { best.s += 1 }
                var del = prev[h]; del.cost += 1; del.d += 1
                var ins = row[h - 1]; ins.cost += 1; ins.i += 1
                if del.cost < best.cost { best = del }
                if ins.cost < best.cost { best = ins }
                row.append(best)
            }
            prev = row
        }
        let last = prev[prev.count - 1]
        return WordErrorRate(substitutions: last.s, deletions: last.d, insertions: last.i, referenceWords: ref.count)
    }
}
