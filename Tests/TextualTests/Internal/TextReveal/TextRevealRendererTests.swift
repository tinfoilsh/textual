import SwiftUI
import Testing

@testable import Textual

@MainActor
struct TextRevealRendererTests {
  private let reveal = TextReveal(duration: 0.3, spread: 0.1)
  private let appeared: TimeInterval = 10
  private let size = CGSize(width: 240, height: 40)

  // How much of text whose second half appeared at `appeared` shows at `clock`: its first half,
  // and the two halves of its second.
  private func coverage(at clock: TimeInterval) throws -> (shown: Double, added: [Double]) {
    let columns = try alphaByColumn(at: clock)
    let textWidth = try #require(try alphaByColumn(at: .infinity).lastIndex { $0 > 0 }) + 1
    let half = textWidth / 2
    let quarter = half / 2
    return (
      shown: columns[..<half].reduce(0, +),
      added: [
        columns[half..<(half + quarter)].reduce(0, +),
        columns[(half + quarter)..<textWidth].reduce(0, +),
      ]
    )
  }

  private func alphaByColumn(at clock: TimeInterval) throws -> [Double] {
    var shown = AttributedString("MMMM")
    var added = AttributedString("MMMM")
    added[TextRevealTimeKey.self] = appeared
    shown.append(added)

    let renderer = ImageRenderer(
      content: Text(attributedString: shown, in: TextEnvironmentValues())
        .font(.system(size: 20, weight: .black, design: .monospaced))
        .textRenderer(TextRevealRenderer(clock: clock, reveal: reveal))
        .fixedSize()
        .frame(width: size.width, height: size.height, alignment: .leading)
    )
    return try alphaByColumn(of: try #require(renderer.cgImage))
  }

  private func alphaByColumn(of image: CGImage) throws -> [Double] {
    let width = image.width
    let height = image.height
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    let context = try #require(
      CGContext(
        data: &pixels,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
      )
    )
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    return (0..<width).map { column in
      (0..<height).reduce(0) { total, row in
        total + Double(pixels[(row * width + column) * 4 + 3]) / 255
      }
    }
  }

  @Test func hidesAddedTextAsItAppearsAndShowsItOnceItHasFadedIn() throws {
    let start = try coverage(at: appeared)
    #expect(start.shown > 0)
    #expect(start.added == [0, 0])

    let end = try coverage(at: appeared + reveal.length)
    #expect(end.added[0] + end.added[1] > start.shown * 0.9)
  }

  @Test func structuredTextShowsItsFirstTextAtOnceAndHidesTheTextAnUpdateAddsAsItAppears() throws {
    func reply(_ markdown: String) -> some View {
      StructuredText(markdown: markdown)
        .font(.system(size: 20, weight: .black, design: .monospaced))
        .textual.textReveal(reveal)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
    let renderer = ImageRenderer(content: reply("MMMM"))
    let first = try alphaByColumn(of: try #require(renderer.cgImage))
    let firstWidth = try #require(first.lastIndex { $0 > 0 }) + 1

    renderer.content = reply("MMMMMMMM")
    let updated = try alphaByColumn(of: try #require(renderer.cgImage))

    #expect(first[..<firstWidth].reduce(0, +) > 0)
    #expect(updated[..<firstWidth] == first[..<firstWidth])
    #expect(updated[firstWidth...].reduce(0, +) == 0)
  }

  @Test func fadesInTheCharactersOfAnUpdateOneAfterAnother() throws {
    let midway = try coverage(at: appeared + reveal.duration / 2 + reveal.spread / 2)

    #expect(midway.added[0] > midway.added[1])
    #expect(midway.added[1] > 0)
    #expect(midway.added[0] < midway.shown / 2)
  }
}
