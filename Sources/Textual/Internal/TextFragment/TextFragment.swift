import SwiftUI

// MARK: - Overview
//
// TextFragment renders attributed content as SwiftUI.Text with support for inline
// attachments, links, and selection. It uses a TextBuilder to construct and cache
// Text values, minimizing rebuilds during resize by keying on attachment sizes.
//
// Attachments are represented as placeholder images tagged with AttachmentAttribute. The
// actual attachment views are rendered in an overlay using the resolved Text.Layout
// geometry. Three modifiers are applied at the fragment level:
//
// - TextSelectionBackground renders selection highlights on macOS
// - AttachmentOverlay draws attachments at their run locations with selection-aware dimming
// - TextLinkInteraction handles tap gestures on links
//
// These overlays use backgroundPreferenceValue and overlayPreferenceValue to access
// Text.Layout and render in fragment-local coordinates. Fragment-level overlays enable
// coordinate space isolation and keep scrollable regions interactive.
//
// An ancestor view must define a named coordinate space (.textContainer) for the text
// container. TextFragment uses onGeometryChange to observe the container size and rebuild
// Text when attachment sizes need to change.
//
// TextFragment is used by InlineText and StructuredText (via BlockContent) to render
// attributed content with inline attachments, links, and selection.

struct TextFragment: View {
  @Environment(\.textEnvironment) private var textEnvironment
  #if TEXTUAL_ENABLE_TEXT_SELECTION
    @Environment(\.textSelection) private var textSelection
  #endif

  private let content: AttributedString

  init(_ content: AttributedString) {
    self.content = content
  }

  var body: some View {
    CachedTextFragment(
      content: content,
      attachments: content.attachments(),
      hasLinks: installsLinkInteraction,
      environment: textEnvironment
    )
  }

  private var installsLinkInteraction: Bool {
    guard content.containsValues(for: [\.link]) else {
      return false
    }

    #if TEXTUAL_ENABLE_TEXT_SELECTION && canImport(UIKit)
      if textSelection.allowsSelection {
        return false
      }
    #endif

    return true
  }
}

// Holds the rendered `Text` in a @State-backed store so SwiftUI re-uses the
// same `Text` value across view updates. `Text(attributedString:)` maintains
// an internal metrics cache that is dropped when the instance is recreated;
// keeping the same instance avoids repeated CoreText shaping during layout
// passes.
private struct CachedTextFragment: View {
  let content: AttributedString
  let attachments: Set<AnyAttachment>
  let hasLinks: Bool
  let environment: TextEnvironmentValues

  @State private var store = TextStore()
  @State private var proposedWidth: CGFloat?

  var body: some View {
    if attachments.isEmpty {
      fragmentText(proposal: .unspecified)
    } else {
      ProposedWidthLayout {
        fragmentText(proposal: ProposedViewSize(width: proposedWidth, height: nil))
        Color.clear
          .accessibilityHidden(true)
          .onGeometryChange(for: CGFloat?.self) { proxy in
            let width = proxy.size.width
            return width > 0 && width.isFinite ? (width * 2).rounded(.down) / 2 : nil
          } action: { newWidth in
            proposedWidth = newWidth
          }
      }
    }
  }

  private func fragmentText(proposal: ProposedViewSize) -> some View {
    store.text(for: content, proposal: proposal, environment: environment)
      .customAttribute(TextFragmentAttribute())
      .modifier(TextRevealAnimation(latestRevealTime: content.latestRevealTime))
      .modifier(TextSelectionBackground())
      .modifier(AttachmentOverlay(attachments: attachments))
      .modifier(TextLinkInteraction(hasLinks: hasLinks))
  }
}

// Reports the parent's proposed horizontal width on a zero-height probe subview while
// delegating `sizeThatFits` directly to the primary text subview so intrinsic width
// measurements (tables, fixedSize) remain untouched.
private struct ProposedWidthLayout: Layout {
  func sizeThatFits(
    proposal: ProposedViewSize,
    subviews: Subviews,
    cache _: inout ()
  ) -> CGSize {
    subviews.first?.sizeThatFits(proposal) ?? .zero
  }

  func placeSubviews(
    in bounds: CGRect,
    proposal: ProposedViewSize,
    subviews: Subviews,
    cache _: inout ()
  ) {
    guard let content = subviews.first else { return }
    content.place(at: bounds.origin, proposal: proposal)
    if subviews.count > 1 {
      let width = proposal.width.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? 0
      subviews[1].place(
        at: bounds.origin,
        proposal: ProposedViewSize(width: width, height: 0)
      )
    }
  }
}

@MainActor
private final class TextStore {
  private var cachedText: Text?
  private var cachedContent: AttributedString?
  private var cachedEnvironment: TextEnvironmentValues?
  private var cachedProposal: ProposedViewSize?
  private var cachedMetrics: [AttachmentKey: AttachmentMetrics]?

  func text(
    for content: AttributedString,
    proposal: ProposedViewSize = .unspecified,
    environment: TextEnvironmentValues
  ) -> Text {
    if let cachedText,
      cachedContent == content,
      cachedEnvironment == environment,
      cachedProposal == proposal
    {
      return cachedText
    }

    let metrics = content.attachmentMetrics(for: proposal, in: environment)

    if let cachedText,
      cachedContent == content,
      cachedEnvironment == environment,
      cachedMetrics == metrics
    {
      cachedProposal = proposal
      return cachedText
    }

    let text = Text(
      attributedString: content,
      attachmentMetrics: metrics,
      in: environment
    )
    cachedText = text
    cachedContent = content
    cachedEnvironment = environment
    cachedProposal = proposal
    cachedMetrics = metrics
    return text
  }
}

struct TextFragmentAttribute: TextAttribute {
}

extension Text.Layout {
  var isTextFragment: Bool {
    first?.first?[TextFragmentAttribute.self] != nil
  }
}

extension CoordinateSpaceProtocol where Self == NamedCoordinateSpace {
  static var textContainer: NamedCoordinateSpace {
    .named("textContainer")
  }
}
