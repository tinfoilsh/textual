#if TEXTUAL_ENABLE_TEXT_SELECTION && canImport(AppKit) && !targetEnvironment(macCatalyst)
  import AppKit
  import SwiftUI
  import Testing

  @testable import Textual

  @MainActor
  struct NSTextInteractionViewTests {
    @Test
    func contextMenuWithoutSelectionActions() throws {
      // given
      let model = try TextSelectionModel(fixtureName: "two-paragraphs-bidi")
      let view = NSTextInteractionView(
        model: model,
        exclusionRects: [],
        openURL: OpenURLAction { _ in .handled }
      )
      model.selectedRange = TextRange(start: model.startPosition, end: model.endPosition)

      // when
      let menu = try #require(view.menu(for: rightMouseDown()))

      // then
      #expect(menu.items.map(\.isSeparatorItem) == [false, true, false])
    }

    @Test
    func addsSelectionActionsToContextMenu() throws {
      // given
      let model = try TextSelectionModel(fixtureName: "two-paragraphs-bidi")
      let view = NSTextInteractionView(
        model: model,
        exclusionRects: [],
        openURL: OpenURLAction { _ in .handled }
      )
      let image = NSImage(systemSymbolName: "quote.opening", accessibilityDescription: nil)
      view.selectionActions = [
        TextSelectionAction("Quote", image: image) { _ in },
        TextSelectionAction("Translate") { _ in },
      ]
      model.selectedRange = TextRange(start: model.startPosition, end: model.endPosition)

      // when
      let menu = try #require(view.menu(for: rightMouseDown()))

      // then
      #expect(menu.items.suffix(2).map(\.title) == ["Quote", "Translate"])
      #expect(menu.items.suffix(2).map(\.image) == [image, nil])
      #expect(menu.items.map(\.isSeparatorItem) == [false, true, false, true, false, false])
    }

    @Test
    func selectionActionReceivesSelectedPlainTextAndClearsSelection() throws {
      // given
      let model = try TextSelectionModel(fixtureName: "two-paragraphs-bidi")
      let view = NSTextInteractionView(
        model: model,
        exclusionRects: [],
        openURL: OpenURLAction { _ in .handled }
      )
      var receivedTexts: [String] = []
      view.selectionActions = [
        TextSelectionAction("Quote") { receivedTexts.append($0) }
      ]
      model.selectedRange = TextRange(start: model.startPosition, end: model.endPosition)
      let menu = try #require(view.menu(for: rightMouseDown()))
      let item = try #require(menu.items.last)

      // when
      view.perform(item.action, with: item)

      // then
      #expect(
        receivedTexts == [
          """
          This is a sample paragraph with a link and \u{2067}مرحبا\u{2069}.

          Another sample paragraph with code and \u{2067}كيف حالك؟\u{2069}.
          """
        ]
      )
      #expect(model.selectedRange == nil)
    }

    private func rightMouseDown() throws -> NSEvent {
      try #require(
        NSEvent.mouseEvent(
          with: .rightMouseDown,
          location: .zero,
          modifierFlags: [],
          timestamp: 0,
          windowNumber: 0,
          context: nil,
          eventNumber: 0,
          clickCount: 1,
          pressure: 1
        )
      )
    }
  }
#endif
