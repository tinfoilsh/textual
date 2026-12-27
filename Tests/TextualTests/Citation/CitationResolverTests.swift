import Foundation
import Testing

@testable import Textual

@MainActor
struct CitationResolverTests {
  private func parse(_ markdown: String) throws -> AttributedString {
    try AttributedStringMarkdownParser.markdown().attributedString(for: markdown)
  }

  private func attachmentCount(_ attributedString: AttributedString) -> Int {
    attributedString.runs.reduce(into: 0) { count, run in
      if run.textual.attachment != nil { count += 1 }
    }
  }

  private func attachmentDescriptions(_ attributedString: AttributedString) -> [String] {
    attributedString.runs.compactMap { $0.textual.attachment?.description }
  }

  @Test func rewritesExactMatchUsingLinkTitle() throws {
    let input = try parse("See [GlobalMeteo](https://globalmeteo.com).")
    let config = CitationConfiguration(urls: ["https://globalmeteo.com"], style: .default)
    let output = CitationResolver.resolve(input, configuration: config)
    #expect(attachmentDescriptions(output) == ["[GlobalMeteo](https://globalmeteo.com)"])
  }

  @Test func differentiatesDistinctTitlesOnSameDomain() throws {
    let input = try parse(
      "[truehdd](https://github.com/org/truehdd) and [Cavern](https://github.com/org/cavern)."
    )
    let config = CitationConfiguration(
      urls: ["https://github.com/org/truehdd", "https://github.com/org/cavern"],
      style: .default
    )
    let output = CitationResolver.resolve(input, configuration: config)
    #expect(
      attachmentDescriptions(output) == [
        "[truehdd](https://github.com/org/truehdd)",
        "[Cavern](https://github.com/org/cavern)",
      ]
    )
  }

  @Test func fallsBackToDomainForBareURLsAndNumericMarkers() throws {
    let input = try parse(
      "Bare [https://www.github.com/org/truehdd](https://github.com/org/truehdd) and [1](https://example.com/a) and [[2]](https://example.com/b)."
    )
    let config = CitationConfiguration(
      urls: [
        "https://github.com/org/truehdd",
        "https://example.com/a",
        "https://example.com/b",
      ],
      style: .default
    )
    let output = CitationResolver.resolve(input, configuration: config)
    #expect(
      attachmentDescriptions(output) == [
        "[github.com](https://github.com/org/truehdd)",
        "[example.com](https://example.com/a)",
        "[example.com](https://example.com/b)",
      ]
    )
  }

  @Test func leavesLongProseLinksAsRegularHyperlinks() throws {
    let longTitle = "A very long descriptive article title that wraps cleanly across lines"
    let input = try parse("Read [\(longTitle)](https://example.com/article).")
    let config = CitationConfiguration(urls: ["https://example.com/article"], style: .default)
    let output = CitationResolver.resolve(input, configuration: config)
    #expect(attachmentCount(output) == 0)
  }

  @Test func leavesLongURLPrefixedProseAsRegularHyperlink() throws {
    let prose = "https://github.com/org/truehdd is an experimental Dolby TrueHD Atmos decoder"
    let input = try parse("Read [\(prose)](https://github.com/org/truehdd).")
    let config = CitationConfiguration(urls: ["https://github.com/org/truehdd"], style: .default)
    let output = CitationResolver.resolve(input, configuration: config)
    #expect(attachmentCount(output) == 0)
  }

  @Test func coalescesStyledRunsWithinSingleCitationLink() throws {
    let input = try parse("See [**truehdd** decoder](https://github.com/org/truehdd).")
    let config = CitationConfiguration(urls: ["https://github.com/org/truehdd"], style: .default)
    let output = CitationResolver.resolve(input, configuration: config)
    #expect(attachmentDescriptions(output) == ["[truehdd decoder](https://github.com/org/truehdd)"])
  }

  @Test func rewritesDespiteTrailingSlashAndWWW() throws {
    let input = try parse("See [NBC](https://www.nbcboston.com/weather).")
    let config = CitationConfiguration(urls: ["https://nbcboston.com/weather/"], style: .default)
    let output = CitationResolver.resolve(input, configuration: config)
    #expect(attachmentDescriptions(output) == ["[NBC](https://www.nbcboston.com/weather)"])
  }

  @Test func leavesNonCitationLinks() throws {
    let input = try parse("See [Other](https://example.com).")
    let config = CitationConfiguration(urls: ["https://globalmeteo.com"], style: .default)
    let output = CitationResolver.resolve(input, configuration: config)
    #expect(attachmentCount(output) == 0)
  }

  @Test func reportsParsedLinkValue() throws {
    let input = try parse("See [NBC](https://www.nbcboston.com/weather).")
    let link = input.runs.compactMap(\.link).first
    #expect(link?.absoluteString == "https://www.nbcboston.com/weather")
  }
}
