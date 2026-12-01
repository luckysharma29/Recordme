import Foundation
import RecordmeCore

// Scores transcripts against references for the accuracy benchmark (NFR-03, T-QA-01).
//
//   swift run recordme-wer <reference.txt> <hypothesis.txt|transcript.json>
//   swift run recordme-wer --dir <benchmark-dir>   (pairs <name>.ref.txt with <name>.hyp.txt / <name>.json)

func text(at url: URL) throws -> String {
    if url.pathExtension == "json" {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let recording = try decoder.decode(Recording.self, from: Data(contentsOf: url))
        return recording.orderedSegments.map(\.text).joined(separator: " ")
    }
    return try String(contentsOf: url, encoding: .utf8)
}

func report(_ name: String, _ w: WordErrorRate) {
    print(String(format: "%@\tWER %.2f%%\tS=%d D=%d I=%d N=%d", name, w.value * 100, w.substitutions, w.deletions, w.insertions, w.referenceWords))
}

let args = Array(CommandLine.arguments.dropFirst())
do {
    if args.count == 2, args[0] == "--dir" {
        let dir = URL(fileURLWithPath: args[1])
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        var total = WordErrorRate(substitutions: 0, deletions: 0, insertions: 0, referenceWords: 0)
        for ref in files.filter({ $0.hasSuffix(".ref.txt") }).sorted() {
            let name = String(ref.dropLast(".ref.txt".count))
            guard let hyp = ["\(name).hyp.txt", "\(name).json"].first(where: files.contains) else {
                print("\(name)\tmissing hypothesis")
                continue
            }
            let w = WordErrorRate.compute(reference: try text(at: dir.appendingPathComponent(ref)),
                                          hypothesis: try text(at: dir.appendingPathComponent(hyp)))
            report(name, w)
            total.substitutions += w.substitutions
            total.deletions += w.deletions
            total.insertions += w.insertions
            total.referenceWords += w.referenceWords
        }
        report("TOTAL", total)
        exit(total.value <= 0.10 ? 0 : 2) // NFR-03 target
    } else if args.count == 2 {
        report("result", WordErrorRate.compute(reference: try text(at: URL(fileURLWithPath: args[0])),
                                               hypothesis: try text(at: URL(fileURLWithPath: args[1]))))
    } else {
        print("usage: recordme-wer <reference.txt> <hypothesis.txt|transcript.json>\n       recordme-wer --dir <benchmark-dir>")
        exit(64)
    }
} catch {
    print("error: \(error.localizedDescription)")
    exit(1)
}
