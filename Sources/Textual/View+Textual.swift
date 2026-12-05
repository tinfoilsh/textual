import SwiftUI

extension View {
  /// Provides access to Textual-specific modifiers.
  ///
  /// Use this property to access styling and configuration options for ``InlineText`` and
  /// ``StructuredText``. For example:
  ///
  /// ```swift
  /// StructuredText(markdown: "Hello, **world**!")
  ///   .textual.inlineStyle(.custom)
  ///   .textual.textSelection(.enabled)
  /// ```
  @inlinable public var textual: TextualNamespace<Self> { .init(self) }
}

extension TextualNamespace where Base: View {
  /// Sets the spacing above and below the current block.
  @MainActor public func blockSpacing(_ blockSpacing: StructuredText.BlockSpacing) -> some View {
    base
      .padding(.top, blockSpacing.top ?? 0)
      .padding(.bottom, blockSpacing.bottom ?? 0)
  }

  /// Sets the spacing above and below the current block using a font-relative value.
  @MainActor public func blockSpacing(
    _ blockSpacing: FontScaled<StructuredText.BlockSpacing>
  ) -> some View {
    WithFontScaledValue(blockSpacing) { blockSpacing in
      base
        .padding(.top, blockSpacing.top ?? 0)
        .padding(.bottom, blockSpacing.bottom ?? 0)
    }
  }

  /// Sets line spacing using a font-relative value.
  @MainActor public func lineSpacing(_ lineSpacing: FontScaled<CGFloat>) -> some View {
    WithFontScaledValue(lineSpacing) {
      base.lineSpacing($0)
    }
  }

  /// Adds padding using font-relative insets.
  @MainActor public func padding(_ insets: FontScaled<EdgeInsets>) -> some View {
    WithFontScaledValue(insets) {
      base.padding($0)
    }
  }

  /// Adds padding using a font-relative length.
  @MainActor public func padding(_ length: FontScaled<CGFloat>) -> some View {
    WithFontScaledValue(length) {
      base.padding($0)
    }
  }

  /// Adds padding on the specified edges using a font-relative length.
  @MainActor public func padding(_ edges: Edge.Set, _ length: FontScaled<CGFloat>) -> some View {
    WithFontScaledValue(length) {
      base.padding(edges, $0)
    }
  }

  /// Sets the view’s frame using font-relative dimensions.
  @MainActor public func frame(
    width: FontScaled<CGFloat>? = nil,
    height: FontScaled<CGFloat>? = nil,
    alignment: Alignment = .center
  ) -> some View {
    WithFontScaledValue(
      FontScaled(
        ProposedViewSize(
          width: width?.value,
          height: height?.value
        )
      )
    ) { size in
      base.frame(width: size.width, height: size.height, alignment: alignment)
    }
  }

  /// Sets the view’s minimum width using a font-relative value.
  @MainActor public func frame(
    minWidth: FontScaled<CGFloat>,
    alignment: Alignment = .center
  ) -> some View {
    WithFontScaledValue(minWidth) {
      base.frame(minWidth: $0, alignment: alignment)
    }
  }

  /// Adds a background that can align with table cell bounds.
  ///
  /// Use this modifier when building custom table styles. It reads table cell bounds from
  /// preferences and provides a ``StructuredText/TableLayout`` for precise alignment.
  public func tableBackground(
    @ViewBuilder content: @escaping (_ layout: StructuredText.TableLayout) -> some View
  ) -> some View {
    base.backgroundPreferenceValue(StructuredText.TableCell.BoundsKey.self) { values in
      GeometryReader { geometry in
        content(.init(values, geometry: geometry))
      }
      .allowsHitTesting(false)
    }
  }

  /// Adds an overlay that can align with table cell bounds.
  ///
  /// Use this modifier when building custom table styles. It reads table cell bounds from
  /// preferences and provides a ``StructuredText/TableLayout`` for precise alignment.
  public func tableOverlay(
    @ViewBuilder content: @escaping (_ layout: StructuredText.TableLayout) -> some View
  ) -> some View {
    base.overlayPreferenceValue(StructuredText.TableCell.BoundsKey.self) { values in
      GeometryReader { geometry in
        content(.init(values, geometry: geometry))
      }
      .allowsHitTesting(false)
    }
  }

  /// Sets the spacing used between list items in ``StructuredText``.
  public func listItemSpacing(
    _ listItemSpacing: FontScaled<StructuredText.BlockSpacing>
  ) -> some View {
    base.environment(\.listItemSpacing, listItemSpacing)
  }

  /// Sets the custom emoji properties.
  public func emojiProperties(_ emojiProperties: EmojiProperties) -> some View {
    base.environment(\.emojiProperties, emojiProperties)
  }

  /// Sets the math rendering properties.
  public func mathProperties(_ mathProperties: MathProperties) -> some View {
    base.environment(\.mathProperties, mathProperties)
  }

  /// Scales the font used within the view by a constant factor.
  @MainActor public func fontScale(_ scale: CGFloat) -> some View {
    base.modifier(FontScaleModifier(scale))
  }

  /// Sets the attachment loader used to resolve image attachments.
  public func imageAttachmentLoader(_ loader: some AttachmentLoader) -> some View {
    base.environment(\.imageAttachmentLoader, loader)
  }

  /// Sets the attachment loader used to resolve custom emoji attachments.
  public func emojiAttachmentLoader(_ loader: some AttachmentLoader) -> some View {
    base.environment(\.emojiAttachmentLoader, loader)
  }

  /// Enables or disables text selection for ``InlineText`` and ``StructuredText``.
  @available(tvOS, unavailable)
  @available(watchOS, unavailable)
  @inlinable
  public func textSelection(_ selectability: some TextSelectability) -> some View {
    #if TEXTUAL_ENABLE_TEXT_SELECTION
      base.environment(\.textSelection, type(of: selectability))
    #else
      base
    #endif
  }

  /// Adds actions to the menu that ``InlineText`` and ``StructuredText`` show for selected text.
  ///
  /// Use this modifier together with ``textSelection(_:)`` to offer your own actions for a
  /// selection, such as quoting or translating it. Each action’s handler receives the selected
  /// text as plain text, formatted the same way as the text that the Copy action places on the
  /// pasteboard.
  ///
  /// ```swift
  /// StructuredText(markdown: markdown)
  ///   .textual.textSelection(.enabled)
  ///   .textual.textSelectionActions([
  ///     TextSelectionAction("Quote", image: UIImage(systemName: "quote.opening")) { selectedText in
  ///       draft.quote = selectedText
  ///     }
  ///   ])
  /// ```
  ///
  /// The actions appear after the system’s Copy and Share actions: in the selection’s edit menu on
  /// iOS, Mac Catalyst, and visionOS, and in its context menu on macOS. Textual clears the
  /// selection before it calls an action’s handler.
  ///
  /// Passing an empty array leaves the system menu unchanged. Applying the modifier again replaces
  /// the actions set by an enclosing view.
  ///
  /// - Parameter actions: The actions to add, in the order they should appear.
  @available(tvOS, unavailable)
  @available(watchOS, unavailable)
  public func textSelectionActions(_ actions: [TextSelectionAction]) -> some View {
    #if TEXTUAL_ENABLE_TEXT_SELECTION
      base.environment(\.textSelectionActions, actions)
    #else
      base
    #endif
  }

  /// Sets the spacing used between table cells in ``StructuredText``.
  public func tableCellSpacing(
    horizontal: CGFloat? = nil,
    vertical: CGFloat? = nil
  ) -> some View {
    base.preference(
      key: StructuredText.TableCell.SpacingKey.self,
      value: .init(horizontal: horizontal, vertical: vertical)
    )
  }

  /// Controls how content that overflows horizontally behaves in ``Overflow``.
  ///
  /// Use ``OverflowMode/wrap`` to wrap content to the available width, or
  /// ``OverflowMode/scroll`` to allow horizontal scrolling.
  @inlinable
  public func overflowMode(_ overflowMode: OverflowMode) -> some View {
    base.environment(\.overflowMode, overflowMode)
  }

  /// Lets the view handle its own touches when text selection is enabled.
  ///
  /// With ``textSelection(_:)`` enabled, ``StructuredText`` handles the touches on its content to
  /// select text. Use this modifier in a custom style on a control that the user taps, such as a
  /// button that copies a code block, so that touches inside its frame reach it.
  ///
  /// ```swift
  /// struct CopyableCodeBlockStyle: StructuredText.CodeBlockStyle {
  ///   func makeBody(configuration: Configuration) -> some View {
  ///     VStack(alignment: .trailing) {
  ///       Button("Copy") {
  ///         configuration.codeBlock.copyToPasteboard()
  ///       }
  ///       .textual.interactiveRegion()
  ///       Overflow {
  ///         configuration.label
  ///       }
  ///     }
  ///   }
  /// }
  /// ```
  ///
  /// Touches inside the view’s frame do not select text. ``Overflow`` marks its own scrollable
  /// region, so you don’t need this modifier there.
  @MainActor public func interactiveRegion() -> some View {
    base.background(
      GeometryReader { geometry in
        Color.clear
          .preference(
            key: OverflowFrameKey.self,
            value: [geometry.frame(in: .textContainer)]
          )
      }
    )
  }

  /// Sets the inline style used by ``InlineText`` and ``StructuredText``.
  @inlinable
  public func inlineStyle(_ style: InlineStyle) -> some View {
    base.environment(\.inlineStyle, style)
  }

  /// Renders links whose URL is in `urls` as inline citation chips in ``InlineText`` and
  /// ``StructuredText``.
  ///
  /// Each matching link is replaced by a compact pill showing the source domain and an icon,
  /// making citations visually distinct from regular links. Tapping a chip opens its URL just like
  /// a regular link. Passing an empty set leaves all links rendered normally.
  ///
  /// - Parameters:
  ///   - urls: The set of link URL strings to render as citation chips.
  ///   - style: The appearance of the citation chips. Defaults to ``CitationStyle/default``.
  public func citations(_ urls: Set<String>, style: CitationStyle = .default) -> some View {
    base.environment(
      \.citationConfiguration,
      urls.isEmpty ? nil : CitationConfiguration(urls: urls, style: style)
    )
  }

  /// Sets the provider used to load source favicons for citation chips.
  ///
  /// The provider receives a citation's URL and returns the favicon's encoded image bytes, or `nil`
  /// when none is available. Textual performs no favicon networking itself, so without a provider
  /// chips show their fallback icon. Use this to route favicon loading through your own
  /// infrastructure.
  public func citationFaviconProvider(
    _ provider: @escaping CitationFaviconProvider
  ) -> some View {
    base.environment(\.citationFaviconProvider, provider)
  }

  /// Fades in the text that each update adds to a ``StructuredText``, such as a reply that streams
  /// in.
  ///
  /// ```swift
  /// StructuredText(markdown: reply)
  ///   .textual.textReveal(isStreaming ? TextReveal(duration: 0.3, spread: 0.1) : nil)
  /// ```
  ///
  /// The text that shows when the view appears shows at once. After that, each change to the
  /// markup fades in the text from the first character it changed. Text that a change rewrites,
  /// such as the words of an emphasis whose closing marker arrives, fades in again. Code blocks
  /// show at once, and so does all text when the user prefers reduced motion.
  ///
  /// - Parameter reveal: How added text fades in, or `nil` to show it at once.
  public func textReveal(_ reveal: TextReveal?) -> some View {
    base.environment(\.textReveal, reveal)
  }

  /// Sets the paragraph style used by ``StructuredText``.
  @inlinable
  public func paragraphStyle(_ paragraphStyle: some StructuredText.ParagraphStyle) -> some View {
    base.environment(\.paragraphStyle, paragraphStyle)
  }

  /// Sets the heading style used by ``StructuredText``.
  @inlinable
  public func headingStyle(_ headingStyle: some StructuredText.HeadingStyle) -> some View {
    base.environment(\.headingStyle, headingStyle)
  }

  /// Sets the block quote style used by ``StructuredText``.
  @inlinable
  public func blockQuoteStyle(_ blockQuoteStyle: some StructuredText.BlockQuoteStyle) -> some View {
    base.environment(\.blockQuoteStyle, blockQuoteStyle)
  }

  /// Sets the list item style used by ``StructuredText``.
  @inlinable
  public func listItemStyle(
    _ listItemStyle: some StructuredText.ListItemStyle
  ) -> some View {
    base.environment(\.listItemStyle, listItemStyle)
  }

  /// Sets the ordered list marker used by ``StructuredText``.
  @inlinable
  public func orderedListMarker(
    _ orderedListMarker: some StructuredText.OrderedListMarker
  ) -> some View {
    base.environment(\.orderedListMarker, orderedListMarker)
  }

  /// Sets the unordered list marker used by ``StructuredText``.
  @inlinable
  public func unorderedListMarker(
    _ unorderedListMarker: some StructuredText.UnorderedListMarker
  ) -> some View {
    base.environment(\.unorderedListMarker, unorderedListMarker)
  }

  /// Sets the thematic break style used by ``StructuredText``.
  @inlinable
  public func thematicBreakStyle(
    _ thematicBreakStyle: some StructuredText.ThematicBreakStyle
  ) -> some View {
    base.environment(\.thematicBreakStyle, thematicBreakStyle)
  }

  /// Sets the syntax highlighting theme used by code blocks in ``StructuredText``.
  @inlinable
  public func highlighterTheme(_ highlighterTheme: StructuredText.HighlighterTheme) -> some View {
    base.environment(\.highlighterTheme, highlighterTheme)
  }

  /// Sets the code block style used by ``StructuredText``.
  @inlinable
  public func codeBlockStyle(
    _ codeBlockStyle: some StructuredText.CodeBlockStyle
  ) -> some View {
    base.environment(\.codeBlockStyle, codeBlockStyle)
  }

  /// Sets the table cell style used by ``StructuredText``.
  @inlinable
  public func tableCellStyle(
    _ tableCellStyle: some StructuredText.TableCellStyle
  ) -> some View {
    base.environment(\.tableCellStyle, tableCellStyle)
  }

  /// Sets the table style used by ``StructuredText``.
  @inlinable
  public func tableStyle(
    _ tableStyle: some StructuredText.TableStyle
  ) -> some View {
    base.environment(\.tableStyle, tableStyle)
  }

  /// Sets all the styles used by ``StructuredText``.
  ///
  /// Use this modifier when you want to apply a consistent look to structured text in one place.
  /// It sets the inline style, block styles, list markers, and code highlighting theme from a
  /// single ``StructuredText/Style`` value.
  @inlinable
  public func structuredTextStyle(_ style: some StructuredText.Style) -> some View {
    base
      .environment(\.inlineStyle, style.inlineStyle)
      .environment(\.headingStyle, style.headingStyle)
      .environment(\.paragraphStyle, style.paragraphStyle)
      .environment(\.blockQuoteStyle, style.blockQuoteStyle)
      .environment(\.codeBlockStyle, style.codeBlockStyle)
      .environment(\.listItemStyle, style.listItemStyle)
      .environment(\.unorderedListMarker, style.unorderedListMarker)
      .environment(\.orderedListMarker, style.orderedListMarker)
      .environment(\.tableStyle, style.tableStyle)
      .environment(\.tableCellStyle, style.tableCellStyle)
      .environment(\.thematicBreakStyle, style.thematicBreakStyle)
  }
}
