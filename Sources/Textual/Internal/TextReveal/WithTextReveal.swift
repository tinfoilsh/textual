import SwiftUI

// MARK: - Overview
//
// `WithTextReveal` marks the text that each update adds to a structured text with the time it
// appeared, so that the fragments that render it can fade it in (see `TextRevealAnimation`).
//
// It compares the characters of each update with those of the one before. The characters from the
// first that differ to the end are new, and take the time of the update. The marks travel with the
// attributed string as `TextRevealTimeKey` attributes, through block splitting and inline styling,
// until `TextBuilder` turns them into `TextRevealAttribute`s on the rendered text. A mark whose
// characters have finished fading in is dropped, so finished text renders as it would without a
// reveal.

struct WithTextReveal<Content: View>: View {
  @Environment(\.textReveal) private var reveal
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var marks = TextRevealMarks()

  private let input: AttributedString
  private let content: (AttributedString) -> Content

  init(
    _ input: AttributedString,
    @ViewBuilder content: @escaping (AttributedString) -> Content
  ) {
    self.input = input
    self.content = content
  }

  var body: some View {
    let output =
      if let reveal, !reduceMotion {
        marks.marking(input, at: Date.now.timeIntervalSinceReferenceDate, reveal: reveal)
      } else {
        marks.forgetting(input)
      }
    content(output)
  }
}

// The times at which the characters of a text appeared, for those still fading in.
@MainActor
final class TextRevealMarks {
  private struct Mark {
    // The characters from this offset up to the next mark's appeared at `time`.
    var offset: Int
    var time: TimeInterval
  }

  private var shownCharacters: String?
  private var marks: [Mark] = []

  // Marks the characters of `input` that differ from the last input with `time`, and those of
  // earlier inputs still fading in with theirs. The first input shows whole.
  func marking(
    _ input: AttributedString,
    at time: TimeInterval,
    reveal: TextReveal
  ) -> AttributedString {
    let characters = String(input.characters)
    if let shownCharacters {
      let kept = zip(shownCharacters, characters).prefix { $0 == $1 }.count
      marks.removeAll { $0.offset >= kept }
      if characters.count > kept {
        marks.append(Mark(offset: kept, time: time))
      }
    }
    shownCharacters = characters
    // Marks appear in the order of their offsets, so the characters of every mark before one that
    // finished fading in have finished too.
    marks.removeAll { $0.time + reveal.length <= time }

    guard !marks.isEmpty else {
      return input
    }

    var output = input
    for (index, mark) in marks.enumerated() {
      let lowerBound = output.characters.index(output.startIndex, offsetBy: mark.offset)
      let upperBound =
        index + 1 < marks.count
        ? output.characters.index(output.startIndex, offsetBy: marks[index + 1].offset)
        : output.endIndex
      output[lowerBound..<upperBound][TextRevealTimeKey.self] = mark.time
    }
    return output
  }

  // Shows `input` whole, and forgets the text shown so far.
  func forgetting(_ input: AttributedString) -> AttributedString {
    shownCharacters = nil
    marks.removeAll()
    return input
  }
}

// The time at which a character of a structured text appeared, while it fades in.
enum TextRevealTimeKey: AttributedStringKey {
  typealias Value = TimeInterval
  static let name = "Textual.TextRevealTime"
}

extension AttributedStringProtocol {
  // The time at which the latest characters still fading in appeared.
  var latestRevealTime: TimeInterval? {
    runs.compactMap { $0[TextRevealTimeKey.self] }.max()
  }
}
