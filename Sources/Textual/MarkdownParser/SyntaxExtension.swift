import Foundation

extension AttributedStringMarkdownParser {
  /// A syntax extension that replaces matched tokens after Markdown parsing.
  public struct SyntaxExtension {
    let patterns: [PatternTokenizer.Pattern]
    let cacheIdentity: AnyHashable
    let appliesToInlineCode: Bool
    let skipsLinks: Bool
    let mathHandler: MathPreprocessor.Handler?
    let replace:
      (
        _ token: PatternTokenizer.Token,
        _ attributes: AttributeContainer
      ) -> AttributedString?

    init(
      patterns: [PatternTokenizer.Pattern],
      cacheIdentity: AnyHashable,
      appliesToInlineCode: Bool = false,
      skipsLinks: Bool = false,
      mathHandler: MathPreprocessor.Handler? = nil,
      replace:
        @escaping (
          _ token: PatternTokenizer.Token,
          _ attributes: AttributeContainer
        ) -> AttributedString?
    ) {
      self.patterns = patterns
      self.cacheIdentity = cacheIdentity
      self.appliesToInlineCode = appliesToInlineCode
      self.skipsLinks = skipsLinks
      self.mathHandler = mathHandler
      self.replace = replace
    }
  }
}

extension AttributedStringMarkdownParser.SyntaxExtension {
  /// Replaces `:shortcode:` sequences using the provided custom emoji definitions.
  public static func emoji(_ emoji: Set<Emoji>) -> Self {
    guard !emoji.isEmpty else {
      return Self(
        patterns: [],
        cacheIdentity: "emoji-empty",
        replace: { _, _ in nil }
      )
    }

    let emojiMap = Dictionary(
      uniqueKeysWithValues: emoji.map { emoji in
        (emoji.shortcode, emoji)
      }
    )
    let cacheIdentity =
      emoji
      .map { "\($0.shortcode)\u{0}\($0.url.absoluteString)" }
      .sorted()

    return Self(patterns: [.emoji], cacheIdentity: cacheIdentity) { token, attributes in
      guard let shortcode = token.capturedContent, let emoji = emojiMap[shortcode] else {
        return nil
      }

      return AttributedString(
        shortcode,
        attributes: attributes.emojiURL(emoji.url)
      )
    }
  }

  /// Replaces inline and block math expressions with attachments.
  public static var math: Self {
    let makeMath:
      @MainActor (_ latex: String, _ style: MathAttachment.DisplayStyle) -> AnyAttachment? = {
        latex, style in
        guard MathAttachment.canRender(latex) else {
          return nil
        }
        return AnyAttachment(MathAttachment(latex: latex, style: style))
      }
    return .init(
      patterns: [],
      cacheIdentity: "math",
      mathHandler: .init(
        inlineAttachment: { latex, _ in makeMath(latex, .inline) },
        blockAttachment: { latex, _ in makeMath(latex, .block) }
      ),
      replace: { _, _ in nil }
    )
  }

  /// Replaces inline math expressions (`\(...\)` and `$...$`) with attachments produced by `makeAttachment`.
  ///
  /// Expressions are protected before Markdown parsing so TeX operators and surrounding Markdown
  /// formatting remain intact. Returning `nil` from `makeAttachment` leaves the expression text unchanged.
  /// Combine with ``math`` in `syntaxExtensions` to pair a custom inline renderer with built-in block math.
  public static func inlineMath(
    cacheIdentity: AnyHashable,
    _ makeAttachment: @escaping @MainActor (_ latex: String, _ source: String) -> (any Attachment)?
  ) -> Self {
    .init(
      patterns: [],
      cacheIdentity: cacheIdentity,
      mathHandler: .init(
        inlineAttachment: { latex, source in makeAttachment(latex, source).map(AnyAttachment.init)
        },
        blockAttachment: nil
      ),
      replace: { _, _ in nil }
    )
  }

  /// Inserts a decorative color swatch before 6- and 8-digit hex color literals.
  public static var colorSwatches: Self {
    .init(
      patterns: [.hexColor],
      cacheIdentity: "colorSwatches",
      appliesToInlineCode: true,
      skipsLinks: true
    ) { token, attributes in
      guard let hex = token.capturedContent, let attachment = ColorSwatchAttachment.parseHex(hex)
      else {
        return nil
      }

      var result = AttributedString(
        "\u{FFFC}", attributes: attributes.attachment(.init(attachment)))
      result.append(AttributedString(hex, attributes: attributes))
      return result
    }
  }
}
