import Foundation
import Testing

@testable import Textual

@MainActor
struct TextRevealMarksTests {
  private let reveal = TextReveal(duration: 0.3, spread: 0.1)

  private struct Span: Equatable {
    var text: String
    var time: TimeInterval?
  }

  // The text of each run of `output`, with the time its characters appeared.
  private func spans(_ output: AttributedString) -> [Span] {
    output.runs.map { run in
      Span(text: String(output[run.range].characters), time: run[TextRevealTimeKey.self])
    }
  }

  @Test func showsTheFirstTextWholeAndMarksWhatEachUpdateAdds() {
    let marks = TextRevealMarks()

    #expect(spans(marks.marking("Hello", at: 10, reveal: reveal)) == [Span(text: "Hello")])
    #expect(
      spans(marks.marking("Hello there", at: 10.1, reveal: reveal)) == [
        Span(text: "Hello"), Span(text: " there", time: 10.1),
      ]
    )
    #expect(
      spans(marks.marking("Hello there, you", at: 10.2, reveal: reveal)) == [
        Span(text: "Hello"), Span(text: " there", time: 10.1), Span(text: ", you", time: 10.2),
      ]
    )
  }

  @Test func showsTextThatFinishedFadingInWithoutAMark() {
    let marks = TextRevealMarks()
    _ = marks.marking("Hello", at: 10, reveal: reveal)
    _ = marks.marking("Hello there", at: 10.1, reveal: reveal)

    let finished = 10.1 + reveal.length
    #expect(
      spans(marks.marking("Hello there, you", at: finished, reveal: reveal)) == [
        Span(text: "Hello there"), Span(text: ", you", time: finished),
      ]
    )
  }

  @Test func marksTextThatAnUpdateRewritesFromItsFirstChange() throws {
    let marks = TextRevealMarks()
    _ = marks.marking("Say", at: 10, reveal: reveal)
    _ = marks.marking("Say **hel", at: 10.1, reveal: reveal)

    let output = marks.marking(
      try AttributedString(markdown: "Say **hello**"), at: 10.2, reveal: reveal)

    #expect(
      spans(output) == [
        Span(text: "Say"), Span(text: " ", time: 10.1), Span(text: "hello", time: 10.2),
      ]
    )
  }

  @Test func showsTextWholeAgainOnceTheRevealStops() {
    let marks = TextRevealMarks()
    _ = marks.marking("Hello", at: 10, reveal: reveal)
    _ = marks.forgetting("Hello there")

    #expect(
      spans(marks.marking("Hello there, you", at: 10.2, reveal: reveal)) == [
        Span(text: "Hello there, you")
      ]
    )
  }
}
