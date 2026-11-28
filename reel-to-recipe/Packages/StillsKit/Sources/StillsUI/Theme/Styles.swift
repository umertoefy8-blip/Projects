#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// Full-width paprika capsule button (52 pt).
public struct PrimaryButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        PrimaryButtonBody(configuration: configuration)
    }

    private struct PrimaryButtonBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.headline.weight(.bold))
                .foregroundStyle(Color.white)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 52)
                .padding(.horizontal, 16)
                .background(Capsule().fill(StillsColor.accent))
                .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.45)
                .contentShape(Capsule())
        }
    }
}

/// Full-width neutral capsule button (52 pt).
public struct SecondaryButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.semibold))
            .foregroundStyle(StillsColor.ink)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal, 16)
            .background(Capsule().fill(StillsColor.chip))
            .opacity(configuration.isPressed ? 0.85 : 1)
            .contentShape(Capsule())
    }
}

/// Small pill button used inside rows ("Watch 0:14", "Edit amount").
public struct PillButtonStyle: ButtonStyle {
    public var filled: Bool

    public init(filled: Bool = false) {
        self.filled = filled
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.footnote.weight(.semibold))
            .foregroundStyle(filled ? Color.white : StillsColor.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(
                Capsule().fill(filled ? StillsColor.ink : StillsColor.surface)
            )
            .overlay(Capsule().stroke(filled ? Color.clear : StillsColor.border, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.85 : 1)
            .contentShape(Capsule())
    }
}

/// 44 pt round icon button on a tinted background.
public struct RoundIconButtonStyle: ButtonStyle {
    public var background: Color
    public var foreground: Color

    public init(background: Color = StillsColor.chip, foreground: Color = StillsColor.ink) {
        self.background = background
        self.foreground = foreground
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(foreground)
            .frame(width: 44, height: 44)
            .background(Circle().fill(background))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(Circle())
    }
}

public extension ButtonStyle where Self == PrimaryButtonStyle {
    static var stillsPrimary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

public extension ButtonStyle where Self == SecondaryButtonStyle {
    static var stillsSecondary: SecondaryButtonStyle { SecondaryButtonStyle() }
}

/// White card with a hairline border.
struct CardBackground: ViewModifier {
    var radius: CGFloat = 16
    var fill: Color = StillsColor.surface
    var stroke: Color = StillsColor.border

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(stroke, lineWidth: 1))
    }
}

extension View {
    func stillsCard(radius: CGFloat = 16, fill: Color = StillsColor.surface, stroke: Color = StillsColor.border) -> some View {
        modifier(CardBackground(radius: radius, fill: fill, stroke: stroke))
    }
}
#endif
