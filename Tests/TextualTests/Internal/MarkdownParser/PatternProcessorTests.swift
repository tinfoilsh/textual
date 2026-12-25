import Foundation
import Testing

@testable import Textual

extension AttributedStringMarkdownParser {
  struct PatternProcessorTests {
    private enum Fixtures {
      static let dogeEmoji = Emoji(
        shortcode: "doge",
        url: URL(string: "https://example.com/doge.png")!
      )
      static let sadDogEmoji = Emoji(
        shortcode: "sad_dog",
        url: URL(string: "https://example.com/sad_dog.png")!
      )
      static let emoji: Set<Emoji> = [dogeEmoji, sadDogEmoji]
    }

    @Test func expandsEmojiInText() throws {
      // given
      let processor = PatternProcessor(syntaxExtensions: [.emoji(Fixtures.emoji)])
      let input = try AttributedString(markdown: "Hello :doge: and :sad_dog:")

      var expected = try AttributedString(markdown: "Hello doge and sad_dog")

      let doge = try #require(expected.range(of: "doge"))
      let sadDog = try #require(expected.range(of: "sad_dog"))

      expected[doge].textual.emojiURL = Fixtures.dogeEmoji.url
      expected[sadDog].textual.emojiURL = Fixtures.sadDogEmoji.url

      // when
      let output = try processor.expand(input)

      // then
      #expect(output == expected)
    }

    @Test func ignoresEmojiInInlineCode() throws {
      // given
      let processor = PatternProcessor(syntaxExtensions: [.emoji(Fixtures.emoji)])
      let input = try AttributedString(markdown: "Hello `:doge:` and :doge:")

      var expected = try AttributedString(markdown: "Hello `:doge:` and doge")

      let doge = try #require(expected.range(of: "doge", options: .backwards))
      expected[doge].textual.emojiURL = Fixtures.dogeEmoji.url

      // when
      let output = try processor.expand(input)

      // then
      #expect(output == expected)
    }

    @Test func ignoresEmojiInCodeBlock() throws {
      // given
      let processor = PatternProcessor(syntaxExtensions: [.emoji(Fixtures.emoji)])
      let input = try AttributedString(
        markdown: """
          ```
          :doge:
          ```
          :doge:
          """
      )

      var expected = try AttributedString(
        markdown: """
          ```
          :doge:
          ```
          doge
          """
      )

      let doge = try #require(expected.range(of: "doge", options: .backwards))
      expected[doge].textual.emojiURL = Fixtures.dogeEmoji.url

      // when
      let output = try processor.expand(input)

      // then
      #expect(output == expected)
    }

    @Test func ignoresEmojiInNestedCodeBlock() throws {
      // given
      let processor = PatternProcessor(syntaxExtensions: [.emoji(Fixtures.emoji)])
      let input = try AttributedString(
        markdown: """
          > ```
          > :doge:
          > ```
          > :doge:
          """
      )

      var expected = try AttributedString(
        markdown: """
          > ```
          > :doge:
          > ```
          > doge
          """
      )

      let doge = try #require(expected.range(of: "doge", options: .backwards))
      expected[doge].textual.emojiURL = Fixtures.dogeEmoji.url

      // when
      let output = try processor.expand(input)

      // then
      #expect(output == expected)
    }

    @Test func insertsColorSwatchesInProseBoldAndInlineCode() throws {
      let processor = PatternProcessor(syntaxExtensions: [.colorSwatches])
      let input = try AttributedString(
        markdown: "Accent **#004444**, surface `#f9f8f6`, overlay #05252e80."
      )

      let output = try processor.expand(input)

      let swatches = output.runs.compactMap { run -> ColorSwatchAttachment? in
        run.textual.attachment?.base as? ColorSwatchAttachment
      }
      #expect(swatches.count == 3)
      #expect(swatches[0] == ColorSwatchAttachment.parseHex("#004444"))
      #expect(swatches[1] == ColorSwatchAttachment.parseHex("#f9f8f6"))
      #expect(swatches[2] == ColorSwatchAttachment.parseHex("#05252e80"))
      #expect(swatches.allSatisfy { $0.description.isEmpty })
    }

    @Test func skipsColorSwatchesInCodeBlocksLinksAndInvalidTokens() throws {
      let processor = PatternProcessor(syntaxExtensions: [.colorSwatches])
      let input = try AttributedString(
        markdown: """
          Issue #123, #abc, [anchor](https://example.com/#004444), [#004444](https://example.com), foo#004444, ##004444, &#004444, #0044441.

          ```css
          :root { --accent: #004444; }
          ```
          """
      )

      let output = try processor.expand(input)

      let swatches = output.runs.compactMap { run -> ColorSwatchAttachment? in
        run.textual.attachment?.base as? ColorSwatchAttachment
      }
      #expect(swatches.isEmpty)
    }
  }
}
