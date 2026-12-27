import SwiftUI

// MARK: - Overview
//
// Builds a SwiftUI.Text from attributed content, converting attachment runs into
// placeholder images sized by each attachment's `sizeThatFits(_:in:)` result.
// Placeholders are tagged with `AttachmentAttribute` so overlays can identify and
// render the actual attachment views at the resolved layout positions.

extension Text {
  private static let lineSeparator = "\u{2028}"
  // TextKit re-evaluates remaining inline attachments at every potential wrap point in a
  // line chain; bounding unbroken attachment chains keeps dense paragraphs linear.
  private static let maxAttachmentsBetweenBreaks = 96

  /// Creates a Text from attributed content without attachment sizing.
  init(attributedString: some AttributedStringProtocol, in environment: TextEnvironmentValues) {
    self.init(attributedString: attributedString, attachmentMetrics: [:], in: environment)
  }

  /// Creates a Text reserving inline space for attachments that opt into width reservation.
  init(
    attributedString: some AttributedStringProtocol,
    proposal: ProposedViewSize = .unspecified,
    reservingWidthIn environment: TextEnvironmentValues
  ) {
    self.init(
      attributedString: attributedString,
      attachmentMetrics: attributedString.attachmentMetrics(for: proposal, in: environment),
      in: environment
    )
  }

  init(
    attributedString: some AttributedStringProtocol,
    attachmentMetrics: [AttachmentKey: AttachmentMetrics],
    in environment: TextEnvironmentValues
  ) {
    guard !attachmentMetrics.isEmpty else {
      let textValues = attributedString.runs.map { run in
        Self.styledRunText(
          Text(AttributedString(attributedString[run.range])),
          for: run
        )
      }
      self = Self.combined(textValues[...])
      return
    }

    var textValues: [Text] = []
    textValues.reserveCapacity(attributedString.runs.count)
    var attachmentsSinceBreak = 0

    for run in attributedString.runs {
      var runEnvironment = environment
      runEnvironment.font = run.font ?? environment.font

      let key = run.textual.attachment.map {
        AttachmentKey(attachment: $0, font: runEnvironment.font)
      }

      if let key, let metrics = attachmentMetrics[key] {
        let placeholder = Self.styledRunText(
          Text(placeholderSize: metrics.size)
            .baselineOffset(metrics.baselineOffset)
            .customAttribute(
              AttachmentAttribute(
                key.attachment,
                presentationIntent: run.presentationIntent
              )
            ),
          for: run
        )

        // Adjacent identical `\u{FFFC}` attachments coalesce into a single AttributedString run;
        // resolved link or shortcode runs keep their multi-character label for a single attachment.
        let scalars = attributedString[run.range].unicodeScalars
        let count = scalars.allSatisfy({ $0 == "\u{FFFC}" }) ? max(1, scalars.count) : 1
        for _ in 0..<count {
          if attachmentsSinceBreak >= Self.maxAttachmentsBetweenBreaks {
            textValues.append(Self.lineSeparatorText(attributes: run.attributes, for: run))
            attachmentsSinceBreak = 0
          }
          textValues.append(placeholder)
          attachmentsSinceBreak += 1
        }
        continue
      }

      let slice = attributedString[run.range]

      // Replacing `\n` in intra-paragraph hard breaks with U+2028 keeps visual line breaks
      // while avoiding multi-fragment TextKit attachment lookup slowdowns.
      if run.inlinePresentationIntent?.contains(.lineBreak) == true {
        let converted = String(slice.characters[...])
          .replacingOccurrences(of: "\n", with: Self.lineSeparator)
        textValues.append(
          Self.styledRunText(
            Text(AttributedString(converted, attributes: run.attributes)),
            for: run
          )
        )
        attachmentsSinceBreak = 0
        continue
      }

      if attachmentsSinceBreak >= Self.maxAttachmentsBetweenBreaks,
        let spaceIndex = slice.characters.firstIndex(of: " ")
      {
        let beforeSpace = slice[..<spaceIndex]
        if !beforeSpace.characters.isEmpty {
          textValues.append(Self.styledRunText(Text(AttributedString(beforeSpace)), for: run))
        }
        var breakAttributes = run.attributes
        breakAttributes.inlinePresentationIntent = (breakAttributes.inlinePresentationIntent ?? [])
          .union(.lineBreak)
        textValues.append(
          Self.styledRunText(
            Text(AttributedString(Self.lineSeparator, attributes: breakAttributes)),
            for: run
          )
        )
        let afterSpace = slice[slice.characters.index(after: spaceIndex)...]
        if !afterSpace.characters.isEmpty {
          textValues.append(Self.styledRunText(Text(AttributedString(afterSpace)), for: run))
        }
        attachmentsSinceBreak = 0
        continue
      }

      if slice.characters.contains(where: { $0 == "\n" || $0 == "\u{2028}" }) {
        attachmentsSinceBreak = 0
      }

      textValues.append(Self.styledRunText(Text(AttributedString(slice)), for: run))
    }

    self = Self.combined(textValues[...])
  }

  private init(placeholderSize size: CGSize) {
    self.init(SwiftUI.Image(size: size) { _ in })
  }

  private static func styledRunText(_ text: Text, for run: AttributedString.Runs.Run) -> Text {
    var result = text
    if let link = run.link {
      result = result.customAttribute(LinkAttribute(link))
    }
    if let revealTime = run[TextRevealTimeKey.self] {
      result = result.customAttribute(TextRevealAttribute(time: revealTime))
    }
    return result
  }

  private static func lineSeparatorText(
    attributes: AttributeContainer,
    for run: AttributedString.Runs.Run
  ) -> Text {
    var breakAttributes = attributes
    breakAttributes.textual.attachment = nil
    return styledRunText(
      Text(AttributedString(lineSeparator, attributes: breakAttributes)),
      for: run
    )
  }

  private static func combined(_ textValues: ArraySlice<Text>) -> Text {
    switch textValues.count {
    case 0:
      return Text(verbatim: "")
    case 1:
      return textValues[textValues.startIndex]
    default:
      let midpoint = textValues.index(
        textValues.startIndex,
        offsetBy: textValues.count / 2
      )
      return combined(textValues[..<midpoint]) + combined(textValues[midpoint...])
    }
  }
}

extension AttributedStringProtocol {
  func attachmentMetrics(
    for proposal: ProposedViewSize,
    in environment: TextEnvironmentValues
  ) -> [AttachmentKey: AttachmentMetrics] {
    var metrics: [AttachmentKey: AttachmentMetrics] = [:]
    for run in self.runs {
      guard
        let attachment = run.textual.attachment,
        attachment.reservesPlaceholderWidth
      else {
        continue
      }
      var runEnvironment = environment
      runEnvironment.font = run.font ?? environment.font
      let key = AttachmentKey(attachment: attachment, font: runEnvironment.font)
      guard metrics[key] == nil else { continue }
      metrics[key] = AttachmentMetrics(
        size: attachment.sizeThatFits(proposal, in: runEnvironment),
        baselineOffset: attachment.baselineOffset(fitting: proposal, in: runEnvironment)
      )
    }
    return metrics
  }
}

struct AttachmentKey: Hashable {
  let attachment: AnyAttachment
  let font: Font?
}

struct AttachmentMetrics: Equatable {
  let size: CGSize
  let baselineOffset: CGFloat
}
