import SwiftUI
import Testing
import Textual

extension StructuredText {
  @MainActor
  struct CodeBlockProxyTests {
    @Test func codeIsTheTextBetweenTheFences() {
      // given
      let recorder = CodeRecorder()
      let view = StructuredText(
        markdown: """
          The sky above the port was the color of television, tuned to a dead channel.

          ```swift title="Sloth.swift"
          struct Sloth {
          \tvar energyLevel = 10

              func nap() {}
          }
          ```
          """
      )
      .textual.codeBlockStyle(RecordingCodeBlockStyle(recorder: recorder))

      // when
      _ = ImageRenderer(content: view).cgImage

      // then
      #expect(
        recorder.codes == [
          "swift title=\"Sloth.swift\"":
            "struct Sloth {\n\tvar energyLevel = 10\n\n    func nap() {}\n}"
        ]
      )
    }

    @Test func codeLeavesOutTheListOrBlockQuoteThatContainsTheCodeBlock() {
      // given
      let recorder = CodeRecorder()
      let view = StructuredText(
        markdown: """
          1. Take a nap:

             ```python
             def nap():
                 return "zzz"
             ```

          > - Wake up:
          >   ```sh
          >   echo "yawn"
          >   ```
          """
      )
      .textual.codeBlockStyle(RecordingCodeBlockStyle(recorder: recorder))

      // when
      _ = ImageRenderer(content: view).cgImage

      // then
      #expect(
        recorder.codes == [
          "python": "def nap():\n    return \"zzz\"",
          "sh": "echo \"yawn\"",
        ]
      )
    }
  }
}

@MainActor
private final class CodeRecorder {
  private(set) var codes: [String?: String] = [:]

  func record(_ code: String, languageHint: String?) {
    codes[languageHint] = code
  }
}

private struct RecordingCodeBlockStyle: StructuredText.CodeBlockStyle {
  let recorder: CodeRecorder

  func makeBody(configuration: Configuration) -> some View {
    let _ = recorder.record(
      configuration.codeBlock.code,
      languageHint: configuration.languageHint
    )
    configuration.label
  }
}
