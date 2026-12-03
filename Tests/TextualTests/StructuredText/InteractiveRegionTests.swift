#if TEXTUAL_ENABLE_TEXT_SELECTION && canImport(UIKit)
  import SwiftUI
  import Testing
  import UIKit

  @testable import Textual

  extension StructuredText {
    @MainActor
    struct InteractiveRegionTests {
      @Test func textSelectionLeavesTouchesInAnInteractiveRegionToIt() throws {
        // given
        let view = StructuredText(
          markdown: """
            ```swift
            let sloth = Sloth()
            ```
            """
        )
        .textual.codeBlockStyle(ButtonCodeBlockStyle())
        .textual.textSelection(.enabled)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

        // when
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = UIHostingController(rootView: view)
        window.isHidden = false
        window.layoutIfNeeded()

        // then
        let interactionView = try #require(window.firstSubview(of: UITextInteractionView.self))
        let button = ButtonCodeBlockStyle.buttonFrame
        #expect(interactionView.exclusionRects == [button])
        #expect(
          !interactionView.point(inside: CGPoint(x: button.midX, y: button.midY), with: nil)
        )
        #expect(
          interactionView.point(inside: CGPoint(x: button.midX, y: button.minY - 1), with: nil)
        )
      }
    }
  }

  private struct ButtonCodeBlockStyle: StructuredText.CodeBlockStyle {
    static let buttonFrame = CGRect(x: 16, y: 8, width: 44, height: 44)

    func makeBody(configuration: Configuration) -> some View {
      VStack(alignment: .leading, spacing: 0) {
        Button("Copy") {}
          .frame(width: Self.buttonFrame.width, height: Self.buttonFrame.height)
          .textual.interactiveRegion()
          .padding(.leading, Self.buttonFrame.minX)
          .padding(.top, Self.buttonFrame.minY)
        configuration.label
      }
    }
  }

  extension UIView {
    fileprivate func firstSubview<View: UIView>(of type: View.Type) -> View? {
      for subview in subviews {
        if let match = subview as? View ?? subview.firstSubview(of: type) {
          return match
        }
      }
      return nil
    }
  }
#endif
