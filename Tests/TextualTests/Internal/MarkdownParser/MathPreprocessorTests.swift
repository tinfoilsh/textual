import SwiftUI
import Testing

@testable import Textual

@MainActor
struct MathPreprocessorTests {
  private struct ProbeMathAttachment: Textual.Attachment {
    let latex: String
    let description: String

    var selectionStyle: AttachmentSelectionStyle { .text }

    var body: some View {
      Color.clear
    }

    func sizeThatFits(_ proposal: ProposedViewSize, in _: TextEnvironmentValues) -> CGSize {
      let naturalWidth: CGFloat = 120
      let width = proposal.width.map { min(naturalWidth, $0) } ?? naturalWidth
      return CGSize(width: width, height: 20)
    }

    func baselineOffset(
      fitting proposal: ProposedViewSize,
      in _: TextEnvironmentValues
    ) -> CGFloat {
      let scale = sizeThatFits(proposal, in: .init()).width / 120
      return -4 * scale
    }
  }

  private static var probeInlineParser: AttributedStringMarkdownParser {
    .markdown(
      syntaxExtensions: [
        .colorSwatches,
        .inlineMath(cacheIdentity: "probe") { latex, source in
          guard !latex.contains("\\unknowncommand") else { return nil }
          return ProbeMathAttachment(latex: latex, description: source)
        },
      ]
    )
  }

  @Test func preservesEmphasisAndTeXOperatorsAcrossInlineMath() throws {
    let source =
      #"**2. Sample variance with denominator \(n\) — biased.** Let \(S_n^2 = \frac{1}{n} \sum (X_i - \bar X)^2\) and $x_i * x_j = \{1\}$. If $x<p$ and $y>0$, matrix $\begin{pmatrix}1\\2\end{pmatrix}$."#
    let output = try Self.probeInlineParser.attributedString(for: source)

    let boldText = output.runs
      .filter { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true }
      .map { String(output[$0.range].characters) }
      .joined()
    #expect(boldText == "2. Sample variance with denominator \u{FFFC} — biased.")

    let equations = output.runs.compactMap {
      ($0.textual.attachment?.base as? ProbeMathAttachment)?.latex
    }
    #expect(
      equations == [
        "n",
        #"S_n^2 = \frac{1}{n} \sum (X_i - \bar X)^2"#,
        #"x_i * x_j = \{1\}"#,
        "x<p",
        "y>0",
        #"\begin{pmatrix}1\\2\end{pmatrix}"#,
      ]
    )
  }

  @Test func leavesCodeLinksAutolinksAndEscapedDelimitersUntouched() throws {
    let source = #"""
      See [\(n\)](https://example.com/proof\(1\)/$x$), <a href="https://example.com/$z$">link $y$</a>, <https://example.com/$a$/$b$>, `\(code\)`, `` `$dollar$` ``, <code>\(html\)</code>, \\(literal\\), and \$100.

      ```latex
      \(fenced\) and $fenced$
      ```

      ~~~tex
      \(tilde\)
      ~~~

          \(indented\)
      """#
    let output = try Self.probeInlineParser.attributedString(for: source)

    let attachments = output.runs.compactMap { $0.textual.attachment?.base as? ProbeMathAttachment }
    #expect(attachments.map(\.latex) == ["n", "y"])
    let linkedRuns = output.runs.filter { $0.textual.attachment != nil }
    #expect(
      linkedRuns.compactMap { $0.link?.absoluteString } == [
        "https://example.com/proof(1)/$x$",
        "https://example.com/$z$",
      ])
    let plain = String(output.characters)
    #expect(plain.contains(#"\(code\)"#))
    #expect(plain.contains("$dollar$"))
    #expect(plain.contains(#"\(html\)"#))
    #expect(plain.contains(#"\(literal\)"#))
    #expect(plain.contains("$100"))
    #expect(plain.contains(#"\(fenced\)"#))
    #expect(plain.contains(#"\(tilde\)"#))
    #expect(plain.contains(#"\(indented\)"#))
  }

  @Test func distinguishesCurrencyAndEnvironmentVariablesFromSingleDollarMath() throws {
    let source =
      #"Prices range from $10 to $50 ($10,000 cap, $10/$20 tiers, $100/$USD, $PATH/$HOME, $ 100, 500$, Price: $10 ($w$)), yet $10$ and $\$10,000$ and the $n$th term after $10 and $x = 5$ render."#
    let output = try Self.probeInlineParser.attributedString(for: source)

    let equations = output.runs.compactMap {
      ($0.textual.attachment?.base as? ProbeMathAttachment)?.latex
    }
    #expect(equations == ["w", "10", #"\$10,000"#, "n", "x = 5"])
  }

  @Test func normalizesNestedTextCommandsAndRecoversFromStrayOpenersOrRejectedMath() throws {
    let source =
      #"Keep \(\unknowncommand{a*b}\) visible. Stray \( before \(x\) and \(\text{for \(n > 0\) only}\)."#
    let output = try Self.probeInlineParser.attributedString(for: source)

    let plain = String(output.characters)
    #expect(
      plain == #"Keep \(\unknowncommand{a*b}\) visible. Stray ( before "# + "\u{FFFC} and \u{FFFC}."
    )
    let equations = output.runs.compactMap {
      ($0.textual.attachment?.base as? ProbeMathAttachment)?.latex
    }
    #expect(equations == ["x", #"\text{for }n > 0\text{ only}"#])
  }

  @Test func inlineOnlyModeSkipsDisplayMathAndComposesWithSwatchesAndExistingPUA() throws {
    let source = "\u{F0000} #004444 \\[A = B\\] $$C = D$$ \\(x\\)"
    let output = try Self.probeInlineParser.attributedString(for: source)

    #expect(String(output.characters).hasPrefix("\u{F0000} \u{FFFC}#004444"))
    let descriptions = output.runs.compactMap { $0.textual.attachment?.description }
    #expect(descriptions == ["", #"\(x\)"#])
  }

  @Test func builtInMathExtensionSupportsLaTeXDelimitersAndSkipsInvalidCommands() throws {
    let parser = AttributedStringMarkdownParser.markdown(syntaxExtensions: [.math])
    let source =
      "Before\n\\[A = s^2 \\sin\\theta\\]\nAt \\(\\theta = 90^\\circ\\) and \\(\\unknowncommand\\)."
    let output = try parser.attributedString(for: source)

    let math = output.runs.compactMap { $0.textual.attachment?.base as? MathAttachment }
    #expect(math.count == 2)
    #expect(math[0].displayStyle == .block)
    #expect(math[0].latex == #"A = s^2 \sin\theta"#)
    #expect(math[1].displayStyle == .inline)
    #expect(math[1].latex == #"\theta = 90^\circ"#)
    #expect(String(output.characters).contains(#"\(\unknowncommand\)"#))
  }

  @Test func customInlineMathComposesWithBuiltInBlockMath() throws {
    let parser = AttributedStringMarkdownParser.markdown(
      syntaxExtensions: [
        .math,
        .inlineMath(cacheIdentity: "probe-composed") { latex, source in
          ProbeMathAttachment(latex: latex, description: source)
        },
      ]
    )
    let output = try parser.attributedString(for: "Inline \\(x\\)\n\n\\[A = B\\]")

    let customInline = output.runs.compactMap {
      $0.textual.attachment?.base as? ProbeMathAttachment
    }
    let builtInBlock = output.runs.compactMap { $0.textual.attachment?.base as? MathAttachment }
    #expect(customInline.map(\.latex) == ["x"])
    #expect(builtInBlock.map(\.latex) == ["A = B"])
    #expect(builtInBlock.map(\.displayStyle) == [.block])
  }
}
