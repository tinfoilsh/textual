import Foundation

// MARK: - Overview
//
// `MathPreprocessor` extracts LaTeX math spans before Foundation's CommonMark parser runs,
// replacing each span with a Private Use Area scalar marker, and restores those markers as
// `Textual.Attachment` runs after Markdown parsing and token expansion finish.
//
// Extracting math before CommonMark prevents CommonMark from unescaping `\(`, `\)`, `\[`, `\]`,
// `\\`, and `\{`, from interpreting `_` or `*` inside equations as emphasis, and from splitting
// surrounding Markdown emphasis (`**bold \(n\) text**`) across segments.

extension AttributedStringMarkdownParser {
  struct MathPreprocessor {
    struct Handler {
      let inlineAttachment: (@MainActor (_ latex: String, _ source: String) -> AnyAttachment?)?
      let blockAttachment: (@MainActor (_ latex: String, _ source: String) -> AnyAttachment?)?
    }

    struct ProtectedEquation {
      let latex: String
      let source: String
      let isBlock: Bool
    }

    struct ProtectedDocument {
      let markdown: String
      let equations: [Unicode.Scalar: ProtectedEquation]
    }

    private struct CodeFence {
      let character: Unicode.Scalar
      let length: Int
      let quoteCount: Int
      let openingIndent: Int
    }

    private static let markerRange: ClosedRange<UInt32> = 0xF0000...0xFFFFD
    private static let objectReplacement = "\u{FFFC}"
    private static let minFenceLength = 3
    private static let maxFenceExtraIndent = 3
    private static let maxParagraphLeadingSpaces = 3

    private let inlineAttachment:
      (@MainActor (_ latex: String, _ source: String) -> AnyAttachment?)?
    private let blockAttachment: (@MainActor (_ latex: String, _ source: String) -> AnyAttachment?)?

    init?(syntaxExtensions: [SyntaxExtension]) {
      let handlers = syntaxExtensions.compactMap(\.mathHandler)
      guard !handlers.isEmpty else {
        return nil
      }
      // Prefer a dedicated inline-only extension when paired with `.math` regardless of order.
      let customInline = handlers.first { $0.inlineAttachment != nil && $0.blockAttachment == nil }?
        .inlineAttachment
      self.inlineAttachment = customInline ?? handlers.compactMap(\.inlineAttachment).first
      self.blockAttachment = handlers.compactMap(\.blockAttachment).first
      guard self.inlineAttachment != nil || self.blockAttachment != nil else {
        return nil
      }
    }

    func protect(_ input: String, allowsBlockBreak: Bool) -> ProtectedDocument? {
      guard
        input.utf8.contains(UInt8(ascii: "\\")) || input.utf8.contains(UInt8(ascii: "$"))
      else {
        return nil
      }

      let scalars = Array(input.unicodeScalars)
      let count = scalars.count
      var existingMarkers = Set<UInt32>()
      for scalar in scalars where Self.markerRange.contains(scalar.value) {
        existingMarkers.insert(scalar.value)
      }

      var nextMarkerValue = Self.markerRange.lowerBound
      func nextMarker() -> Unicode.Scalar? {
        while nextMarkerValue <= Self.markerRange.upperBound {
          let candidate = nextMarkerValue
          nextMarkerValue += 1
          if !existingMarkers.contains(candidate), let scalar = Unicode.Scalar(candidate) {
            return scalar
          }
        }
        return nil
      }

      var output = String.UnicodeScalarView()
      output.reserveCapacity(count)
      var equations: [Unicode.Scalar: ProtectedEquation] = [:]
      var index = 0

      func appendVerbatim(from start: Int, to end: Int) {
        for cursor in start..<end {
          output.append(scalars[cursor])
        }
      }

      while index < count {
        // 1. Fenced code blocks at line start
        if index == 0 || scalars[index - 1] == "\n" {
          if let fenceEnd = Self.scanFencedCodeBlock(in: scalars, from: index) {
            appendVerbatim(from: index, to: fenceEnd)
            index = fenceEnd
            continue
          }
        }

        let current = scalars[index]

        // 2. Inline backtick code spans
        if current == "`" {
          let runLength = Self.runLength(of: "`", in: scalars, from: index)
          if let closeStart = Self.findCodeSpanClose(
            in: scalars,
            from: index + runLength,
            length: runLength
          ) {
            let spanEnd = closeStart + runLength
            appendVerbatim(from: index, to: spanEnd)
            index = spanEnd
          } else {
            appendVerbatim(from: index, to: index + runLength)
            index += runLength
          }
          continue
        }

        // 3. Inline HTML <code>...</code> / <pre>...</pre> and autolinks <https://...>
        if current == "<" {
          if let htmlEnd = Self.scanVerbatimAngleBracketSpan(in: scalars, from: index) {
            appendVerbatim(from: index, to: htmlEnd)
            index = htmlEnd
            continue
          }
        }

        // 4. Markdown link / image destinations: ](...)
        if current == "]", index + 1 < count, scalars[index + 1] == "(" {
          if let closeParen = Self.findClosingParen(in: scalars, from: index + 2) {
            appendVerbatim(from: index, to: closeParen + 1)
            index = closeParen + 1
            continue
          }
        }

        // 5. Backslash math delimiters: \[...\] and \(...\)
        if current == "\\", index + 1 < count, !Self.isEscaped(scalars, at: index) {
          let delimiter = scalars[index + 1]

          if delimiter == "[" {
            if let closeIndex = Self.findDisplayBracketClose(in: scalars, from: index + 2) {
              let spanEnd = closeIndex + 2
              if blockAttachment != nil,
                let inner = Self.nonEmptySlice(scalars, from: index + 2, to: closeIndex),
                let marker = nextMarker()
              {
                equations[marker] = ProtectedEquation(
                  latex: Self.sanitizeLatex(inner),
                  source: Self.string(scalars, from: index, to: spanEnd),
                  isBlock: true
                )
                Self.appendBlockOrInlineMarker(
                  marker,
                  into: &output,
                  scalars: scalars,
                  openIndex: index,
                  endIndex: spanEnd,
                  allowsBlockBreak: allowsBlockBreak
                )
              } else {
                appendVerbatim(from: index, to: spanEnd)
              }
              index = spanEnd
              continue
            }
          } else if delimiter == "(", inlineAttachment != nil {
            if let closeIndex = Self.findInlineParenClose(in: scalars, from: index + 2) {
              let spanEnd = closeIndex + 2
              if let inner = Self.nonEmptySlice(scalars, from: index + 2, to: closeIndex),
                let marker = nextMarker()
              {
                equations[marker] = ProtectedEquation(
                  latex: Self.sanitizeLatex(inner),
                  source: Self.string(scalars, from: index, to: spanEnd),
                  isBlock: false
                )
                output.append(marker)
                index = spanEnd
                continue
              }
            }
          }
        }

        // 6. Dollar math delimiters: $$...$$ and currency-safe $...$
        if current == "$", !Self.isEscaped(scalars, at: index) {
          if index + 1 < count, scalars[index + 1] == "$" {
            if let closeIndex = Self.findDisplayDollarClose(in: scalars, from: index + 2) {
              let spanEnd = closeIndex + 2
              if blockAttachment != nil,
                let inner = Self.nonEmptySlice(scalars, from: index + 2, to: closeIndex),
                let marker = nextMarker()
              {
                equations[marker] = ProtectedEquation(
                  latex: Self.sanitizeLatex(inner),
                  source: Self.string(scalars, from: index, to: spanEnd),
                  isBlock: true
                )
                Self.appendBlockOrInlineMarker(
                  marker,
                  into: &output,
                  scalars: scalars,
                  openIndex: index,
                  endIndex: spanEnd,
                  allowsBlockBreak: allowsBlockBreak
                )
              } else {
                appendVerbatim(from: index, to: spanEnd)
              }
              index = spanEnd
              continue
            }
          } else if inlineAttachment != nil,
            Self.canOpenSingleDollar(in: scalars, at: index),
            let closeIndex = Self.findSingleDollarClose(in: scalars, from: index + 1)
          {
            let spanEnd = closeIndex + 1
            if let inner = Self.nonEmptySlice(scalars, from: index + 1, to: closeIndex),
              let marker = nextMarker()
            {
              equations[marker] = ProtectedEquation(
                latex: Self.sanitizeLatex(inner),
                source: Self.string(scalars, from: index, to: spanEnd),
                isBlock: false
              )
              output.append(marker)
              index = spanEnd
              continue
            }
          }
        }

        output.append(current)
        index += 1
      }

      guard !equations.isEmpty else {
        return nil
      }

      return ProtectedDocument(markdown: String(output), equations: equations)
    }

    @MainActor
    func restore(
      _ attributedString: AttributedString, using equations: [Unicode.Scalar: ProtectedEquation]
    )
      -> AttributedString
    {
      guard !equations.isEmpty else {
        return attributedString
      }

      var output = AttributedString()
      for run in attributedString.runs {
        let scalars = attributedString[run.range].unicodeScalars
        var start = scalars.startIndex
        var replacedInRun = false

        for cursor in scalars.indices {
          let scalar = scalars[cursor]
          guard
            Self.markerRange.contains(scalar.value),
            let equation = equations[scalar]
          else {
            continue
          }

          replacedInRun = true
          if start < cursor {
            output.append(attributedString[start..<cursor])
          }
          start = scalars.index(after: cursor)

          let makeAttachment = equation.isBlock ? blockAttachment : inlineAttachment
          if !run.isBlockPreformatted,
            !run.isInlineCode,
            run.imageURL == nil,
            let attachment = makeAttachment?(equation.latex, equation.source)
          {
            output.append(
              AttributedString(
                Self.objectReplacement,
                attributes: run.attributes.attachment(attachment)
              )
            )
          } else {
            output.append(AttributedString(equation.source, attributes: run.attributes))
          }
        }

        if !replacedInRun {
          output.append(attributedString[run.range])
        } else if start < run.range.upperBound {
          output.append(attributedString[start..<run.range.upperBound])
        }
      }

      return output
    }
  }
}

// MARK: - Scanners & LaTeX Normalization

extension AttributedStringMarkdownParser.MathPreprocessor {
  /// Normalizes `\text{... \( ... \) ...}` into sibling `\text{...}` and math runs.
  static func sanitizeLatex(_ latex: String) -> String {
    let trimmed = latex.trimmingCharacters(in: .whitespacesAndNewlines)
    let base = trimmed.isEmpty ? latex : trimmed
    guard base.contains("\\text{") else { return base }
    return normalizeTextCommands(in: base)
  }

  private static func normalizeTextCommands(in latex: String) -> String {
    var result = ""
    var index = latex.startIndex

    while index < latex.endIndex {
      if latex[index...].hasPrefix("\\text{") {
        let contentStart = latex.index(index, offsetBy: 6)
        var cursor = contentStart
        var depth = 1

        while cursor < latex.endIndex, depth > 0 {
          let character = latex[cursor]
          if character == "\\" {
            let escaped = latex.index(after: cursor)
            cursor = escaped < latex.endIndex ? latex.index(after: escaped) : escaped
            continue
          }
          if character == "{" {
            depth += 1
          } else if character == "}" {
            depth -= 1
            if depth == 0 { break }
          }
          cursor = latex.index(after: cursor)
        }

        if depth == 0 {
          let content = String(latex[contentStart..<cursor])
          result += rewriteTextContent(content)
          index = latex.index(after: cursor)
        } else {
          result += String(latex[index...])
          break
        }
      } else {
        result.append(latex[index])
        index = latex.index(after: index)
      }
    }

    return result
  }

  private static func rewriteTextContent(_ content: String) -> String {
    guard content.contains("\\(") else {
      return "\\text{\(content)}"
    }

    var result = ""
    var currentIndex = content.startIndex

    while let openRange = content.range(of: "\\(", range: currentIndex..<content.endIndex) {
      let textSegment = String(content[currentIndex..<openRange.lowerBound])
      if !textSegment.isEmpty {
        result += "\\text{\(textSegment)}"
      }

      let mathStart = openRange.upperBound
      guard let closeRange = content.range(of: "\\)", range: mathStart..<content.endIndex) else {
        let remainder = String(content[openRange.lowerBound..<content.endIndex])
        if !remainder.isEmpty {
          result += "\\text{\(remainder)}"
        }
        return result
      }

      result += String(content[mathStart..<closeRange.lowerBound])
      currentIndex = closeRange.upperBound
    }

    let trailingText = String(content[currentIndex..<content.endIndex])
    if !trailingText.isEmpty {
      result += "\\text{\(trailingText)}"
    }

    return result
  }

  private static func appendBlockOrInlineMarker(
    _ marker: Unicode.Scalar,
    into output: inout String.UnicodeScalarView,
    scalars: [Unicode.Scalar],
    openIndex: Int,
    endIndex: Int,
    allowsBlockBreak: Bool
  ) {
    guard
      allowsBlockBreak,
      isStandaloneBlockOnLines(scalars: scalars, openIndex: openIndex, endIndex: endIndex)
    else {
      output.append(marker)
      return
    }
    output.append("\n")
    output.append("\n")
    output.append(marker)
    output.append("\n")
    output.append("\n")
  }

  private static func isStandaloneBlockOnLines(
    scalars: [Unicode.Scalar],
    openIndex: Int,
    endIndex: Int
  ) -> Bool {
    var leadingSpaces = 0
    var cursor = openIndex
    while cursor > 0, scalars[cursor - 1] != "\n" {
      cursor -= 1
      guard scalars[cursor] == " " else { return false }
      leadingSpaces += 1
      if leadingSpaces > maxParagraphLeadingSpaces {
        return false
      }
    }

    var after = endIndex
    while after < scalars.count, scalars[after] != "\n" {
      let ch = scalars[after]
      guard ch == " " || ch == "\t" || ch == "\r" else { return false }
      after += 1
    }
    return true
  }

  private static func isEscaped(_ scalars: [Unicode.Scalar], at index: Int) -> Bool {
    var backslashes = 0
    var cursor = index
    while cursor > 0, scalars[cursor - 1] == "\\" {
      backslashes += 1
      cursor -= 1
    }
    return !backslashes.isMultiple(of: 2)
  }

  private static func runLength(
    of target: Unicode.Scalar,
    in scalars: [Unicode.Scalar],
    from start: Int
  ) -> Int {
    var cursor = start
    while cursor < scalars.count, scalars[cursor] == target {
      cursor += 1
    }
    return cursor - start
  }

  private static func lineEnd(in scalars: [Unicode.Scalar], from start: Int) -> Int {
    var cursor = start
    while cursor < scalars.count, scalars[cursor] != "\n" {
      cursor += 1
    }
    return cursor
  }

  private static func isBlankLine(in scalars: [Unicode.Scalar], from start: Int) -> Bool {
    let end = lineEnd(in: scalars, from: start)
    for cursor in start..<end {
      let ch = scalars[cursor]
      if ch != " ", ch != "\t", ch != "\r" {
        return false
      }
    }
    return true
  }

  private static func scanFencedCodeBlock(in scalars: [Unicode.Scalar], from lineStart: Int) -> Int?
  {
    let end = lineEnd(in: scalars, from: lineStart)
    var cursor = lineStart
    var quoteCount = 0
    var indentAfterLastContainer = 0

    // Advance past optional container prefixes (`>`, `- `, `* `, `+ `, `1. `, `1) `)
    while cursor < end {
      var spaces = 0
      while cursor < end, scalars[cursor] == " " || scalars[cursor] == "\t" {
        spaces += 1
        cursor += 1
      }
      if cursor < end, scalars[cursor] == ">" {
        quoteCount += 1
        cursor += 1
        indentAfterLastContainer = 0
        continue
      }
      if cursor + 1 < end,
        scalars[cursor] == "-" || scalars[cursor] == "*" || scalars[cursor] == "+",
        scalars[cursor + 1] == " " || scalars[cursor + 1] == "\t"
      {
        cursor += 1
        indentAfterLastContainer = 0
        continue
      }
      var digits = 0
      var digitCursor = cursor
      while digitCursor < end, scalars[digitCursor] >= "0", scalars[digitCursor] <= "9", digits < 9
      {
        digits += 1
        digitCursor += 1
      }
      if digits > 0,
        digitCursor + 1 < end,
        scalars[digitCursor] == "." || scalars[digitCursor] == ")",
        scalars[digitCursor + 1] == " " || scalars[digitCursor + 1] == "\t"
      {
        cursor = digitCursor + 1
        indentAfterLastContainer = 0
        continue
      }
      indentAfterLastContainer = spaces
      break
    }

    guard
      indentAfterLastContainer <= maxParagraphLeadingSpaces,
      cursor < end,
      scalars[cursor] == "`" || scalars[cursor] == "~"
    else {
      return nil
    }

    let fenceChar = scalars[cursor]
    let fenceLength = runLength(of: fenceChar, in: scalars, from: cursor)
    guard fenceLength >= minFenceLength else { return nil }

    // CommonMark forbids backticks in the info string of a backtick code fence.
    if fenceChar == "`" {
      for infoIndex in (cursor + fenceLength)..<end where scalars[infoIndex] == "`" {
        return nil
      }
    }

    let fence = CodeFence(
      character: fenceChar,
      length: fenceLength,
      quoteCount: quoteCount,
      openingIndent: indentAfterLastContainer
    )

    var nextLineStart = end + 1
    while nextLineStart <= scalars.count {
      let nextLineEnd = lineEnd(in: scalars, from: nextLineStart)
      var lineCursor = nextLineStart
      var matchedQuotes = 0
      while matchedQuotes < fence.quoteCount {
        while lineCursor < nextLineEnd, scalars[lineCursor] == " " || scalars[lineCursor] == "\t" {
          lineCursor += 1
        }
        guard lineCursor < nextLineEnd, scalars[lineCursor] == ">" else {
          return nextLineStart - 1
        }
        matchedQuotes += 1
        lineCursor += 1
      }
      var indent = 0
      while lineCursor < nextLineEnd, scalars[lineCursor] == " " || scalars[lineCursor] == "\t" {
        indent += 1
        lineCursor += 1
      }
      if indent <= fence.openingIndent + maxFenceExtraIndent,
        lineCursor < nextLineEnd,
        scalars[lineCursor] == fence.character
      {
        let closeRun = runLength(of: fence.character, in: scalars, from: lineCursor)
        if closeRun >= fence.length {
          var trailing = lineCursor + closeRun
          while trailing < nextLineEnd,
            scalars[trailing] == " " || scalars[trailing] == "\t" || scalars[trailing] == "\r"
          {
            trailing += 1
          }
          if trailing == nextLineEnd {
            return nextLineEnd
          }
        }
      }
      nextLineStart = nextLineEnd + 1
    }

    return scalars.count
  }

  private static func findCodeSpanClose(
    in scalars: [Unicode.Scalar],
    from start: Int,
    length: Int
  ) -> Int? {
    var cursor = start
    while cursor < scalars.count {
      if scalars[cursor] == "\n",
        length < minFenceLength || isBlankLine(in: scalars, from: cursor + 1)
      {
        return nil
      }
      guard scalars[cursor] == "`" else {
        cursor += 1
        continue
      }
      let run = runLength(of: "`", in: scalars, from: cursor)
      if run == length {
        return cursor
      }
      cursor += run
    }
    return nil
  }

  private static func scanVerbatimAngleBracketSpan(
    in scalars: [Unicode.Scalar],
    from start: Int
  ) -> Int? {
    // Autolinks: <https://...>, <http://...>, <mailto:...>
    for prefix in ["https://", "http://", "mailto:"] {
      if matchesASCIIPrefix(prefix, in: scalars, at: start + 1) {
        var cursor = start + 1 + prefix.utf8.count
        while cursor < scalars.count {
          let ch = scalars[cursor]
          if ch == ">" { return cursor + 1 }
          if ch == " " || ch == "\t" || ch == "\n" || ch == "\r" || ch == "<" { return nil }
          cursor += 1
        }
        return nil
      }
    }

    // Inline HTML <code>...</code> or <pre>...</pre>
    for tag in ["code", "pre"] {
      let tagEnd = start + 1 + tag.utf8.count
      guard
        matchesASCIIPrefix(tag, in: scalars, at: start + 1),
        tagEnd < scalars.count
      else {
        continue
      }
      let next = scalars[tagEnd]
      guard next == ">" || next == " " || next == "\t" || next == "\n" || next == "\r" else {
        continue
      }
      var openEnd = tagEnd
      while openEnd < scalars.count, scalars[openEnd] != ">" {
        openEnd += 1
      }
      guard openEnd < scalars.count else { return nil }
      if openEnd > start, scalars[openEnd - 1] == "/" {
        return openEnd + 1
      }
      let closingTag = "</\(tag)>"
      var cursor = openEnd + 1
      while cursor < scalars.count {
        if scalars[cursor] == "<", matchesASCIIPrefix(closingTag, in: scalars, at: cursor) {
          return cursor + closingTag.utf8.count
        }
        cursor += 1
      }
      return scalars.count
    }

    // Generic HTML tags (such as `<a href="$x$">` or `</a>`): skip tag attributes through `>`.
    return scanHTMLTag(in: scalars, from: start)
  }

  private static func scanHTMLTag(in scalars: [Unicode.Scalar], from start: Int) -> Int? {
    guard start + 2 < scalars.count else { return nil }
    var cursor = scalars[start + 1] == "/" ? start + 2 : start + 1
    guard cursor < scalars.count, isASCIILetter(scalars[cursor]) else { return nil }
    cursor += 1
    while cursor < scalars.count {
      let ch = scalars[cursor]
      if isASCIILetter(ch) || (ch >= "0" && ch <= "9") || ch == "-" {
        cursor += 1
      } else {
        break
      }
    }
    guard cursor < scalars.count else { return nil }
    let boundary = scalars[cursor]
    guard
      boundary == ">" || boundary == "/" || boundary == " " || boundary == "\t"
        || boundary == "\n" || boundary == "\r"
    else {
      return nil
    }

    var quote: Unicode.Scalar?
    while cursor < scalars.count {
      let ch = scalars[cursor]
      if let activeQuote = quote {
        if ch == activeQuote {
          quote = nil
        }
      } else if ch == "\"" || ch == "'" {
        quote = ch
      } else if ch == ">" {
        return cursor + 1
      } else if ch == "<" {
        return nil
      }
      cursor += 1
    }
    return nil
  }

  private static func isASCIILetter(_ scalar: Unicode.Scalar) -> Bool {
    (scalar >= "a" && scalar <= "z") || (scalar >= "A" && scalar <= "Z")
  }

  private static func matchesASCIIPrefix(
    _ prefix: String,
    in scalars: [Unicode.Scalar],
    at start: Int
  ) -> Bool {
    let bytes = Array(prefix.utf8)
    guard start + bytes.count <= scalars.count else { return false }
    for offset in 0..<bytes.count {
      let value = scalars[start + offset].value
      let lowered = (value >= 65 && value <= 90) ? (value + 32) : value
      if lowered != UInt32(bytes[offset]) {
        return false
      }
    }
    return true
  }

  private static func findClosingParen(in scalars: [Unicode.Scalar], from start: Int) -> Int? {
    var depth = 1
    var cursor = start
    while cursor < scalars.count {
      let ch = scalars[cursor]
      if ch == "\n" || ch == "\r" { return nil }
      if ch == "\\", cursor + 1 < scalars.count {
        cursor += 2
        continue
      }
      if ch == "(" {
        depth += 1
      } else if ch == ")" {
        depth -= 1
        if depth == 0 { return cursor }
      }
      cursor += 1
    }
    return nil
  }

  private static func findDisplayBracketClose(
    in scalars: [Unicode.Scalar],
    from start: Int
  ) -> Int? {
    var cursor = start
    while cursor + 1 < scalars.count {
      if scalars[cursor] == "\\", scalars[cursor + 1] == "]", !isEscaped(scalars, at: cursor) {
        return cursor
      }
      cursor += 1
    }
    return nil
  }

  private static func findInlineParenClose(
    in scalars: [Unicode.Scalar],
    from start: Int
  ) -> Int? {
    var braceDepth = 0
    var parenDepth = 0
    var cursor = start

    while cursor < scalars.count {
      let ch = scalars[cursor]
      if ch == "\n", isBlankLine(in: scalars, from: cursor + 1) {
        return nil
      }
      if ch == "{", !isEscaped(scalars, at: cursor) {
        braceDepth += 1
        cursor += 1
        continue
      }
      if ch == "}", !isEscaped(scalars, at: cursor) {
        braceDepth = max(0, braceDepth - 1)
        cursor += 1
        continue
      }
      if ch == "\\", cursor + 1 < scalars.count, !isEscaped(scalars, at: cursor) {
        let next = scalars[cursor + 1]
        if next == "(" {
          guard braceDepth > 0 else { return nil }
          parenDepth += 1
          cursor += 2
          continue
        }
        if next == ")" {
          if parenDepth == 0 {
            return cursor
          }
          parenDepth -= 1
          cursor += 2
          continue
        }
      }
      cursor += 1
    }
    return nil
  }

  private static func findDisplayDollarClose(
    in scalars: [Unicode.Scalar],
    from start: Int
  ) -> Int? {
    var cursor = start
    while cursor + 1 < scalars.count {
      if scalars[cursor] == "$", scalars[cursor + 1] == "$", !isEscaped(scalars, at: cursor) {
        return cursor
      }
      cursor += 1
    }
    return nil
  }

  private static func canOpenSingleDollar(in scalars: [Unicode.Scalar], at index: Int) -> Bool {
    guard index + 1 < scalars.count else { return false }
    let next = scalars[index + 1]
    if next == "$" || next == " " || next == "\t" || next == "\n" || next == "\r" {
      return false
    }
    if index > 0 {
      let prev = scalars[index - 1]
      if prev == "$" || (prev >= "0" && prev <= "9") {
        return false
      }
    }
    return true
  }

  private static func findSingleDollarClose(
    in scalars: [Unicode.Scalar],
    from start: Int
  ) -> Int? {
    var cursor = start
    while cursor < scalars.count {
      let ch = scalars[cursor]
      if ch == "\n" || ch == "\r" {
        return nil
      }
      if ch == "]", cursor + 1 < scalars.count, scalars[cursor + 1] == "(",
        let closeParen = findClosingParen(in: scalars, from: cursor + 2)
      {
        cursor = closeParen + 1
        continue
      }
      if ch == "$", !isEscaped(scalars, at: cursor) {
        let prev = scalars[cursor - 1]
        if prev == " " || prev == "\t" || prev == "(" || prev == "[" || prev == "{" {
          return nil
        }
        if cursor + 1 < scalars.count {
          let after = scalars[cursor + 1]
          if after == "$"
            || (after >= "0" && after <= "9")
            || (after >= "A" && after <= "Z")
            || after == "_"
          {
            return nil
          }
        }
        return cursor
      }
      cursor += 1
    }
    return nil
  }

  private static func nonEmptySlice(
    _ scalars: [Unicode.Scalar],
    from start: Int,
    to end: Int
  ) -> String? {
    guard start < end else { return nil }
    let raw = string(scalars, from: start, to: end)
    guard !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      return nil
    }
    return raw
  }

  private static func string(
    _ scalars: [Unicode.Scalar],
    from start: Int,
    to end: Int
  ) -> String {
    var view = String.UnicodeScalarView()
    view.reserveCapacity(end - start)
    for cursor in start..<end {
      view.append(scalars[cursor])
    }
    return String(view)
  }
}
