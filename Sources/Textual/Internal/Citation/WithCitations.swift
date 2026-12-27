import SwiftUI

// MARK: - Overview
//
// `WithCitations` rewrites link runs whose URL matches a configured citation into inline
// `CitationChipAttachment` attachments, while leaving the `link` attribute in place so tap handling
// is unchanged. It runs after parsing and before inline styling, so every block type and
// `InlineText` share the same treatment.

struct WithCitations<Content: View>: View {
  @Environment(\.citationConfiguration) private var configuration

  private let input: AttributedString
  private let content: (AttributedString) -> Content

  init(
    _ input: AttributedString,
    @ViewBuilder content: @escaping (AttributedString) -> Content
  ) {
    self.input = input
    self.content = content
  }

  var body: some View {
    content(CitationResolver.resolve(input, configuration: configuration))
  }
}

// Rewrites link runs whose URL matches a configured citation into inline citation chip
// attachments. Extracted from the view so the matching logic can be unit tested.
enum CitationResolver {
  static let maxLabelLength = 40

  static func resolve(
    _ input: AttributedString,
    configuration: CitationConfiguration?
  ) -> AttributedString {
    guard
      let configuration,
      !configuration.urls.isEmpty,
      input.containsValues(for: [\.link])
    else {
      return input
    }

    let normalizedURLs = Set(configuration.urls.map(normalize))

    var output = input
    for (link, range) in input.runs[\.link] {
      guard
        let link,
        normalizedURLs.contains(normalize(link.absoluteString))
      else {
        continue
      }

      let rawText = String(input[range].characters)
      guard let chipLabel = chipLabel(forText: rawText, url: link) else {
        continue
      }

      let chip = CitationChipAttachment(
        label: chipLabel,
        urlString: link.absoluteString,
        style: configuration.style
      )
      output[range].inlinePresentationIntent = nil
      output[range].font = nil
      output[range].textual.attachment = AnyAttachment(chip)
    }
    return output
  }

  // Normalizes a URL string so citations match despite trivial differences (scheme, trailing
  // slash, or a leading `www.`).
  static func normalize(_ urlString: String) -> String {
    var value = urlString.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    for scheme in ["https://", "http://"] where value.hasPrefix(scheme) {
      value.removeFirst(scheme.count)
      break
    }
    if value.hasPrefix("www.") {
      value.removeFirst(4)
    }
    while value.hasSuffix("/") {
      value.removeLast()
    }
    return value
  }

  // Chooses the chip label for a citation link, or returns nil when long prose text should stay a
  // normal wrapping link. Bare URLs and numeric citation markers fall back to the source domain.
  static func chipLabel(forText rawText: String, url: URL) -> String? {
    let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty || isNumericCitation(trimmed) || isRawURL(trimmed, matching: url) {
      return label(for: url)
    }
    if trimmed.count > maxLabelLength {
      return nil
    }
    return trimmed
  }

  private static func isNumericCitation(_ text: String) -> Bool {
    var slice = text[...]
    if slice.first == "[" && slice.last == "]" && slice.count > 2 {
      slice = slice.dropFirst().dropLast()
    }
    return !slice.isEmpty && slice.allSatisfy(\.isASCII) && slice.allSatisfy(\.isNumber)
  }

  private static func isRawURL(_ text: String, matching url: URL) -> Bool {
    if normalize(text) == normalize(url.absoluteString) {
      return true
    }
    guard !text.contains(where: \.isWhitespace) else {
      return false
    }
    let lowered = text.lowercased()
    return lowered.hasPrefix("http://") || lowered.hasPrefix("https://") || lowered.hasPrefix("www.")
  }

  // Display text for a citation chip: the source host without a leading `www.`.
  static func label(for url: URL) -> String {
    guard let host = url.host, !host.isEmpty else {
      return url.absoluteString
    }
    return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
  }
}
