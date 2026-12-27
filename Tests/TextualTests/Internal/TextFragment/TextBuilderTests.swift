import SwiftUI
import Testing

@testable import Textual

@MainActor
struct TextBuilderTests {
  private struct WideBoxAttachment: Textual.Attachment {
    let naturalSize: CGSize
    var description: String { "box" }

    var body: some View {
      Color.primary
    }

    func sizeThatFits(_ proposal: ProposedViewSize, in _: TextEnvironmentValues) -> CGSize {
      guard let maxWidth = proposal.width, maxWidth > 0, maxWidth < naturalSize.width else {
        return naturalSize
      }
      let scale = maxWidth / naturalSize.width
      return CGSize(width: maxWidth, height: naturalSize.height * scale)
    }
  }

  #if os(macOS)
    @Test func renderingManyAttributedRunsDoesNotOverflowStack() {
      let renderer = ImageRenderer(
        content: TextFragment(Self.attributedStringWithManyRuns(count: 2_500))
          .frame(width: 320)
          .fixedSize(horizontal: false, vertical: true)
          .coordinateSpace(.textContainer)
      )
      renderer.proposedSize = .init(width: 320, height: 4_000)

      #expect(renderer.nsImage != nil)
    }
  #endif

  @Test func adjacentIdenticalAttachmentsReserveWidthForEveryOccurrence() throws {
    let parser = AttributedStringMarkdownParser.markdown(syntaxExtensions: [.math])
    let single = try parser.attributedString(for: #"\(n\)"#)
    let double = try parser.attributedString(for: #"\(n\)\(n\)"#)
    #expect(double.runs.count == 1)

    let singleRenderer = ImageRenderer(content: TextFragment(single).fixedSize())
    let doubleRenderer = ImageRenderer(content: TextFragment(double).fixedSize())
    let singleWidth = try #require(singleRenderer.cgImage?.width)
    let doubleWidth = try #require(doubleRenderer.cgImage?.width)
    #expect(doubleWidth > singleWidth)

    // A multi-character run carrying a single attachment (such as a citation chip or shortcode)
    // must still emit exactly one placeholder rather than one per character.
    let box = WideBoxAttachment(naturalSize: CGSize(width: 40, height: 20))
    let labeledRun = AttributedString(
      "example.com",
      attributes: AttributeContainer().attachment(AnyAttachment(box))
    )
    let labeledImage = try #require(
      ImageRenderer(content: TextFragment(labeledRun).fixedSize()).cgImage)
    let oneCharRun = AttributedString(
      "\u{FFFC}",
      attributes: AttributeContainer().attachment(AnyAttachment(box))
    )
    let oneCharImage = try #require(
      ImageRenderer(content: TextFragment(oneCharRun).fixedSize()).cgImage)
    #expect(labeledImage.width == oneCharImage.width)
  }

  @Test func attachmentPreservesIntrinsicWidthAndFitsConstrainedContainer() throws {
    let narrowAttachment = WideBoxAttachment(naturalSize: CGSize(width: 60, height: 20))
    let wideAttachment = WideBoxAttachment(naturalSize: CGSize(width: 400, height: 80))

    let narrowContent = AttributedString(
      "\u{FFFC}",
      attributes: AttributeContainer().attachment(AnyAttachment(narrowAttachment))
    )
    let wideContent = AttributedString(
      "\u{FFFC}",
      attributes: AttributeContainer().attachment(AnyAttachment(wideAttachment))
    )

    let intrinsicNarrow = try #require(
      ImageRenderer(content: TextFragment(narrowContent).fixedSize()).cgImage
    )
    #expect(intrinsicNarrow.width == 60)

    #if canImport(UIKit)
      let host = UIHostingController(
        rootView: TextFragment(wideContent)
          .frame(width: 200, alignment: .leading)
          .fixedSize(horizontal: false, vertical: true)
      )
      host.safeAreaRegions = []
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
      window.rootViewController = host
      window.isHidden = false
      defer { window.isHidden = true }
      host.view.layoutIfNeeded()
      let fittedSize = host.sizeThatFits(in: CGSize(width: 200, height: 1_000))
      #expect(fittedSize.width == 200)
      #expect(fittedSize.height < 60)
    #else
      let constrainedWide = ImageRenderer(
        content: TextFragment(wideContent)
          .frame(width: 200, alignment: .leading)
          .fixedSize(horizontal: false, vertical: true)
      )
      let fittedImage = try #require(constrainedWide.cgImage)
      #expect(fittedImage.width == 200)
      #expect(fittedImage.height < 60)
    #endif
  }

  private static func attributedStringWithManyRuns(count: Int) -> AttributedString {
    (0..<count).reduce(into: AttributedString()) { result, index in
      var fragment = AttributedString(index.isMultiple(of: 40) ? "\n" : "x")
      fragment.font = index.isMultiple(of: 2) ? .body.bold() : .body
      result += fragment
    }
  }
}
