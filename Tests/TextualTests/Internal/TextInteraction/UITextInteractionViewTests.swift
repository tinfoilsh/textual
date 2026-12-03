#if TEXTUAL_ENABLE_TEXT_SELECTION && canImport(UIKit)
  import Foundation
  import SwiftUI
  import Testing
  import UIKit

  @testable import Textual

  @MainActor
  struct UITextInteractionViewTests {
    @Test
    func installsSelectionWhenTextIsLaidOutWithoutAViewUpdate() throws {
      // given
      let model = TextSelectionModel()
      let view = UITextInteractionView(
        model: model,
        exclusionRects: [],
        openURL: OpenURLAction { _ in .handled }
      )
      let url = try #require(
        Bundle.module.url(
          forResource: "Fixtures/TextSelectionModel/two-paragraphs-bidi",
          withExtension: "json"
        )
      )
      let layoutCollection = try JSONDecoder().decode(
        CodableTextLayoutCollection.self,
        from: Data(contentsOf: url)
      )
      #expect(!view.interactions.contains { $0 is UITextInteraction })

      // when
      model.setLayoutCollection(layoutCollection)

      // then
      #expect(view.interactions.contains { $0 is UITextInteraction })
    }

    @Test
    func keepsCopyAvailableAfterSelectionGestureEnds() throws {
      let model = try TextSelectionModel(fixtureName: "two-paragraphs-bidi")
      let view = UITextInteractionView(
        model: model,
        exclusionRects: [],
        openURL: OpenURLAction { _ in .handled }
      )
      let interaction = try #require(
        view.interactions.compactMap { $0 as? UITextInteraction }.first
      )
      let selectedRange = TextRange(start: model.startPosition, end: model.endPosition)

      view.interactionWillBegin(interaction)
      model.selectedRange = selectedRange
      view.interactionDidEnd(interaction)

      #expect(model.selectedRange == selectedRange)
      #expect(
        view.canPerformAction(#selector(UIResponderStandardEditActions.copy(_:)), withSender: nil)
      )
    }

    @Test
    func keepsSystemEditMenuWithoutSelectionActions() throws {
      // given
      let model = try TextSelectionModel(fixtureName: "two-paragraphs-bidi")
      let view = UITextInteractionView(
        model: model,
        exclusionRects: [],
        openURL: OpenURLAction { _ in .handled }
      )
      let selectedRange = TextRange(start: model.startPosition, end: model.endPosition)
      model.selectedRange = selectedRange

      // when
      let menu = view.editMenu(for: TextRangeBox(selectedRange), suggestedActions: [])

      // then
      #expect(menu == nil)
    }

    @Test
    func offersNoSelectionActionsWithoutSelectedText() throws {
      // given
      let model = try TextSelectionModel(fixtureName: "two-paragraphs-bidi")
      let view = UITextInteractionView(
        model: model,
        exclusionRects: [],
        openURL: OpenURLAction { _ in .handled }
      )
      view.selectionActions = [TextSelectionAction("Quote") { _ in }]
      let collapsedRange = TextRange(start: model.startPosition, end: model.startPosition)

      // when
      let menuWithoutSelection = view.editMenu(
        for: TextRangeBox(collapsedRange),
        suggestedActions: []
      )
      model.selectedRange = collapsedRange
      let menuForCollapsedSelection = view.editMenu(
        for: TextRangeBox(collapsedRange),
        suggestedActions: []
      )

      // then
      #expect(menuWithoutSelection == nil)
      #expect(menuForCollapsedSelection == nil)
    }

    @Test
    func addsSelectionActionsAfterSuggestedActions() throws {
      // given
      let model = try TextSelectionModel(fixtureName: "two-paragraphs-bidi")
      let view = UITextInteractionView(
        model: model,
        exclusionRects: [],
        openURL: OpenURLAction { _ in .handled }
      )
      let image = UIImage(systemName: "quote.opening")
      view.selectionActions = [
        TextSelectionAction("Quote", image: image) { _ in },
        TextSelectionAction("Translate") { _ in },
      ]
      let selectedRange = TextRange(start: model.startPosition, end: model.endPosition)
      model.selectedRange = selectedRange
      let copy = UICommand(
        title: "Copy",
        action: #selector(UIResponderStandardEditActions.copy(_:))
      )

      // when
      let menu = try #require(
        view.editMenu(for: TextRangeBox(selectedRange), suggestedActions: [copy])
      )

      // then
      #expect(menu.children.map(\.title) == ["Copy", "Quote", "Translate"])
      #expect(menu.children.map(\.image) == [nil, image, nil])
    }

    @Test
    func selectionActionReceivesSelectedPlainTextAndClearsSelection() throws {
      // given
      let model = try TextSelectionModel(fixtureName: "two-paragraphs-bidi")
      let view = UITextInteractionView(
        model: model,
        exclusionRects: [],
        openURL: OpenURLAction { _ in .handled }
      )
      var receivedTexts: [String] = []
      view.selectionActions = [
        TextSelectionAction("Quote") { receivedTexts.append($0) }
      ]
      let selectedRange = TextRange(
        start: TextPosition(
          indexPath: .init(runSlice: 1, run: 2, line: 0, layout: 0),
          affinity: .downstream
        ),
        end: TextPosition(
          indexPath: .init(runSlice: 5, run: 1, line: 0, layout: 1),
          affinity: .upstream
        )
      )
      model.selectedRange = selectedRange
      let menu = try #require(
        view.editMenu(for: TextRangeBox(selectedRange), suggestedActions: [])
      )
      let action = try #require(menu.children.first as? UIAction)

      // when
      action.performWithSender(nil, target: nil)

      // then
      #expect(
        receivedTexts == ["paragraph with a link and \u{2067}مرحبا\u{2069}.\n\nAnother sample"]
      )
      #expect(model.selectedRange == nil)
    }
  }
#endif
