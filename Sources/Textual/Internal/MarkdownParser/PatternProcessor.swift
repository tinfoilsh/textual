import Foundation

// MARK: - Overview
//
// `PatternProcessor` applies pattern-based substitutions to an `AttributedString` after parsing.
// It walks each run, skips preformatted content, tokenizes the run’s text, and replaces tokens
// using the first matching syntax extension.
//
// The processor keeps run attributes intact for unchanged text and allows replacement logic to
// inject new attributes (for example, emoji URLs) while preserving the rest of the run’s metadata.
//
// Syntax extensions are opt-in; when no extensions are provided, the input is returned unchanged.

extension AttributedStringMarkdownParser {
  struct PatternProcessor {
    private let syntaxExtensions: [SyntaxExtension]
    private let tokenizer: PatternTokenizer

    init(syntaxExtensions: [SyntaxExtension]) {
      self.syntaxExtensions = syntaxExtensions
      self.tokenizer = PatternTokenizer(patterns: syntaxExtensions.flatMap(\.patterns))
    }

    func expand(_ attributedString: AttributedString) throws -> AttributedString {
      guard !syntaxExtensions.isEmpty else {
        return attributedString
      }

      var output = AttributedString()

      for run in attributedString.runs {
        if run.isBlockPreformatted {
          output.append(attributedString[run.range])
          continue
        }

        let isInlineCode = run.isInlineCode
        let isLink = run.link != nil
        let runExtensions: [SyntaxExtension]
        let runTokenizer: PatternTokenizer

        if !isInlineCode && !isLink {
          runExtensions = syntaxExtensions
          runTokenizer = tokenizer
        } else {
          runExtensions = syntaxExtensions.filter { ext in
            (!isInlineCode || ext.appliesToInlineCode) && (!isLink || !ext.skipsLinks)
          }
          guard !runExtensions.isEmpty else {
            output.append(attributedString[run.range])
            continue
          }
          runTokenizer = PatternTokenizer(patterns: runExtensions.flatMap(\.patterns))
        }

        let text = String(attributedString[run.range].characters[...])
        let tokens = try runTokenizer.tokenize(text)

        if tokens.count == 1, tokens.first?.type == .text {
          // There are no patterns detected
          output.append(attributedString[run.range])
        } else {
          for token in tokens {
            if let syntaxExtension = runExtensions.firstMatching(token.type),
              let replacement = syntaxExtension.replace(token, run.attributes)
            {
              output.append(replacement)
            } else {
              // Append the token content without replacing
              output.append(AttributedString(token.content, attributes: run.attributes))
            }
          }
        }
      }

      return output
    }
  }
}

extension Array where Element == AttributedStringMarkdownParser.SyntaxExtension {
  func firstMatching(_ tokenType: PatternTokenizer.TokenType) -> Element? {
    guard tokenType != .text else {
      return nil
    }
    return first {
      $0.patterns.map(\.tokenType).contains(tokenType)
    }
  }
}

extension AttributedString.Runs.Run {
  fileprivate var isBlockPreformatted: Bool {
    if self.inlinePresentationIntent?.isHTML ?? false {
      return true
    }

    if self.presentationIntent?.isPreformatted ?? false {
      return true
    }

    return false
  }

  fileprivate var isInlineCode: Bool {
    self.inlinePresentationIntent?.contains(.code) ?? false
  }
}

extension InlinePresentationIntent {
  fileprivate var isHTML: Bool {
    contains(.inlineHTML) || contains(.blockHTML)
  }
}

extension PresentationIntent {
  fileprivate var isPreformatted: Bool {
    components.first?.kind.isPreformatted ?? false
  }
}

extension PresentationIntent.Kind {
  fileprivate var isPreformatted: Bool {
    switch self {
    case .codeBlock:
      return true
    default:
      return false
    }
  }
}
