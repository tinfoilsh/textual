import SwiftUI

/// An action that appears in the menu for selected text.
///
/// ``InlineText`` and ``StructuredText`` offer the system’s Copy and Share actions for a
/// selection. Create `TextSelectionAction` values and pass them to
/// ``TextualNamespace/textSelectionActions(_:)`` to offer your own actions next to them.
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
/// The handler receives the selection as plain text, formatted the same way as the text that the
/// Copy action places on the pasteboard. Textual clears the selection before calling the handler.
public struct TextSelectionAction: Sendable {
  let title: String
  let image: PlatformImage?
  let handler: @MainActor (_ selectedText: String) -> Void

  #if canImport(UIKit)
    /// Creates an action for the text selection menu.
    ///
    /// - Parameters:
    ///   - title: The title that the menu displays for the action.
    ///   - image: An image that the menu displays next to the title, where it shows images.
    ///   - handler: A closure that runs on the main actor when the user chooses the action. It
    ///     receives the selected text as plain text.
    public init(
      _ title: String,
      image: UIImage? = nil,
      handler: @escaping @MainActor (_ selectedText: String) -> Void
    ) {
      self.title = title
      self.image = image
      self.handler = handler
    }
  #elseif canImport(AppKit)
    /// Creates an action for the text selection menu.
    ///
    /// - Parameters:
    ///   - title: The title that the menu displays for the action.
    ///   - image: An image that the menu displays next to the title, where it shows images.
    ///   - handler: A closure that runs on the main actor when the user chooses the action. It
    ///     receives the selected text as plain text.
    public init(
      _ title: String,
      image: NSImage? = nil,
      handler: @escaping @MainActor (_ selectedText: String) -> Void
    ) {
      self.title = title
      self.image = image
      self.handler = handler
    }
  #endif
}
