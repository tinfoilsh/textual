import SwiftUI

// MARK: - Overview
//
// `TextRevealAnimation` fades in the characters of a text fragment that `WithTextReveal` marked as
// new. It runs a clock from the time of the fragment's latest mark until its characters have
// finished fading in, and draws the fragment with `TextRevealRenderer` at each tick. The clock
// stops with the fade, so a fragment with nothing to fade in costs nothing per frame.

struct TextRevealAnimation: ViewModifier {
  @Environment(\.textReveal) private var reveal
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  // The time at which the latest characters of the fragment still fading in appeared.
  let latestRevealTime: TimeInterval?

  // A fragment that appears with new characters fades them in from its first frame.
  @State private var appeared = false

  func body(content: Content) -> some View {
    if let reveal, !reduceMotion {
      let start = latestRevealTime ?? 0
      content
        .keyframeAnimator(
          initialValue: start,
          trigger: Trigger(latestRevealTime: latestRevealTime, appeared: appeared)
        ) { content, clock in
          content.textRenderer(TextRevealRenderer(clock: clock, reveal: reveal))
        } keyframes: { _ in
          MoveKeyframe(start)
          LinearKeyframe(start + reveal.length, duration: reveal.length)
        }
        .onAppear {
          appeared = latestRevealTime != nil
        }
    } else {
      content
    }
  }

  private struct Trigger: Equatable {
    var latestRevealTime: TimeInterval?
    var appeared: Bool
  }
}

// Draws the characters of a text that appeared at a time fading in from then, one after another,
// and draws the rest as they are.
struct TextRevealRenderer: TextRenderer {
  // The time to draw the text at.
  var clock: TimeInterval
  var reveal: TextReveal

  func draw(layout: Text.Layout, in context: inout GraphicsContext) {
    // The characters that appeared together spread their starts over the reveal's spread.
    var fadingGlyphCounts: [TimeInterval: Int] = [:]
    for line in layout {
      for run in line {
        if let time = fadingTime(of: run) {
          fadingGlyphCounts[time, default: 0] += run.count
        }
      }
    }

    var drawnGlyphCounts: [TimeInterval: Int] = [:]
    for line in layout {
      for run in line {
        guard let time = fadingTime(of: run), let glyphCount = fadingGlyphCounts[time] else {
          context.draw(run)
          continue
        }
        let interval = reveal.spread / Double(glyphCount)
        var index = drawnGlyphCounts[time, default: 0]
        for glyph in run {
          var glyphContext = context
          glyphContext.opacity *= opacity(startingAt: time + Double(index) * interval)
          glyphContext.draw(glyph)
          index += 1
        }
        drawnGlyphCounts[time] = index
      }
    }
  }

  // The time at which the characters of a run appeared, while they are still fading in.
  private func fadingTime(of run: Text.Layout.Run) -> TimeInterval? {
    guard let time = run[TextRevealAttribute.self]?.time, clock < time + reveal.length else {
      return nil
    }
    return time
  }

  private func opacity(startingAt start: TimeInterval) -> Double {
    guard reveal.duration > 0 else {
      return clock >= start ? 1 : 0
    }
    return min(max((clock - start) / reveal.duration, 0), 1)
  }
}

// Marks the text of a fragment that appeared at a time, for `TextRevealRenderer`.
struct TextRevealAttribute: TextAttribute {
  var time: TimeInterval
}
