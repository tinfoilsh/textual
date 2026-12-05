import SwiftUI

/// Describes how text added to a ``StructuredText`` fades in.
///
/// Use a text reveal for content that grows while it shows, such as a reply that streams in. Apply
/// it with ``TextualNamespace/textReveal(_:)``.
///
/// Each update that adds text fades its characters in one after another: the first starts at once,
/// the last after ``spread``, and each takes ``duration`` to become opaque. Set ``spread`` to about
/// how often the content updates, so that text arriving in bursts reads as a steady stream.
public struct TextReveal: Hashable, Sendable {
  /// How long each character takes to fade in.
  public var duration: TimeInterval

  /// How long after the first character of an update the last one starts to fade in.
  public var spread: TimeInterval

  /// Creates a text reveal.
  ///
  /// - Parameters:
  ///   - duration: How long each character takes to fade in.
  ///   - spread: How long after the first character of an update the last one starts to fade in.
  public init(duration: TimeInterval, spread: TimeInterval) {
    self.duration = duration
    self.spread = spread
  }

  /// How long the characters of one update take to fade in, from the first starting to the last
  /// becoming opaque.
  var length: TimeInterval {
    spread + duration
  }
}

extension EnvironmentValues {
  @Entry var textReveal: TextReveal? = nil
}
