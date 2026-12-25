import SwiftUI

#if canImport(UIKit)
  import UIKit
#elseif canImport(AppKit)
  import AppKit
#endif

// An inline decorative swatch placed before a 6- or 8-digit hex color literal.
// Its empty `description` keeps copied text clean (only the hex literal is copied).
struct ColorSwatchAttachment: Attachment {
  let red: Double
  let green: Double
  let blue: Double
  let alpha: Double

  private static let swatchSizeScale: CGFloat = 0.75
  private static let trailingGapScale: CGFloat = 0.3
  private static let cornerRadiusRatio: CGFloat = 0.24
  private static let borderOpacity: Double = 0.2
  private static let borderWidth: CGFloat = 1

  var description: String {
    ""
  }

  var selectionStyle: AttachmentSelectionStyle {
    .text
  }

  var reservesPlaceholderWidth: Bool {
    true
  }

  var body: some View {
    GeometryReader { proxy in
      let side = proxy.size.height
      let radius = side * Self.cornerRadiusRatio
      RoundedRectangle(cornerRadius: radius, style: .continuous)
        .fill(Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha))
        .overlay {
          RoundedRectangle(cornerRadius: radius, style: .continuous)
            .strokeBorder(Color.primary.opacity(Self.borderOpacity), lineWidth: Self.borderWidth)
        }
        .frame(width: side, height: side)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
    .accessibilityHidden(true)
  }

  func sizeThatFits(_: ProposedViewSize, in environment: TextEnvironmentValues) -> CGSize {
    let pointSize = FontDescriptor.preferredFontDescriptor(
      withTextStyle: .body,
      in: environment
    ).pointSize
    let side = max(1, (pointSize * Self.swatchSizeScale).rounded())
    let trailingGap = max(1, (pointSize * Self.trailingGapScale).rounded())
    return CGSize(width: side + trailingGap, height: side)
  }

  func baselineOffset(in environment: TextEnvironmentValues) -> CGFloat {
    let pointSize = FontDescriptor.preferredFontDescriptor(
      withTextStyle: .body,
      in: environment
    ).pointSize
    let bodyFont = PlatformFont.systemFont(ofSize: pointSize)
    let side = max(1, (pointSize * Self.swatchSizeScale).rounded())
    return -((side - bodyFont.capHeight) / 2)
  }

  static func parseHex(_ hex: String) -> ColorSwatchAttachment? {
    guard hex.first == "#" else {
      return nil
    }
    let digits = hex.dropFirst()
    guard digits.count == 6 || digits.count == 8, let value = UInt64(digits, radix: 16) else {
      return nil
    }

    if digits.count == 6 {
      let r = Double((value >> 16) & 0xFF) / 255.0
      let g = Double((value >> 8) & 0xFF) / 255.0
      let b = Double(value & 0xFF) / 255.0
      return ColorSwatchAttachment(red: r, green: g, blue: b, alpha: 1.0)
    }

    let r = Double((value >> 24) & 0xFF) / 255.0
    let g = Double((value >> 16) & 0xFF) / 255.0
    let b = Double((value >> 8) & 0xFF) / 255.0
    let a = Double(value & 0xFF) / 255.0
    return ColorSwatchAttachment(red: r, green: g, blue: b, alpha: a)
  }
}
