import Foundation

/// Splits a model answer into short, speakable requests for the gateway's
/// 1,200-character Kokoro endpoint. The first chunk is deliberately shorter so
/// playback can begin while the remaining chunks are synthesized.
public enum SpeechTextChunker {
    public static func split(
        _ text: String,
        maximumUTF16: Int = 140,
        firstChunkMaximumUTF16: Int = 72
    ) -> [String] {
        precondition(maximumUTF16 > 0 && firstChunkMaximumUTF16 > 0)
        let clean = text
            .replacingOccurrences(of: "```[\\s\\S]*?```", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\[(\\d+)\\]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return [] }

        var chunks = greedyChunks(clean, maximumUTF16: maximumUTF16)
        if let first = chunks.first, first.utf16.count > firstChunkMaximumUTF16 {
            let firstParts = greedyChunks(first, maximumUTF16: firstChunkMaximumUTF16)
            chunks = firstParts + Array(chunks.dropFirst())
        }
        return chunks
    }

    private static func greedyChunks(_ text: String, maximumUTF16: Int) -> [String] {
        var result: [String] = []
        var current = ""

        func appendCurrent() {
            let value = current.trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty { result.append(value) }
            current = ""
        }

        for wordSlice in text.split(whereSeparator: \.isWhitespace) {
            let word = String(wordSlice)
            if word.utf16.count > maximumUTF16 {
                appendCurrent()
                var part = ""
                for character in word {
                    if part.utf16.count + String(character).utf16.count > maximumUTF16 {
                        if !part.isEmpty { result.append(part) }
                        part = ""
                    }
                    part.append(character)
                }
                current = part
                continue
            }

            let candidate = current.isEmpty ? word : current + " " + word
            if candidate.utf16.count > maximumUTF16 {
                appendCurrent()
                current = word
            } else {
                current = candidate
            }

            if current.utf16.count >= maximumUTF16 * 3 / 4,
               let last = current.last,
               ".!?;".contains(last) {
                appendCurrent()
            }
        }

        appendCurrent()
        return result
    }
}
