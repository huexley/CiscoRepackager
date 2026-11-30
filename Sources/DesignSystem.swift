import SwiftUI

// MARK: - Colour tokens

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red:   Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue:  Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

enum Theme {
    static let canvasTop    = Color(hex: 0x14181A)
    static let canvasBottom = Color(hex: 0x0A0C0D)

    static let surface      = Color.white.opacity(0.045)
    static let surfaceHover = Color.white.opacity(0.075)
    static let inset        = Color.black.opacity(0.28)

    static let strokeTop    = Color.white.opacity(0.13)
    static let strokeBottom = Color.white.opacity(0.04)
    static let hairline     = Color.white.opacity(0.07)

    static let accent       = Color(hex: 0x34C759)
    static let accentBright = Color(hex: 0x5FE39A)
    static let accentDim    = Color(hex: 0x34C759, alpha: 0.16)
    static let danger       = Color(hex: 0xFF6B6B)

    static let text         = Color.white.opacity(0.94)
    static let textSecond   = Color.white.opacity(0.56)
    static let textTertiary = Color.white.opacity(0.36)

    static var canvas: LinearGradient {
        LinearGradient(colors: [canvasTop, canvasBottom],
                       startPoint: .top, endPoint: .bottom)
    }

    static var cardStroke: LinearGradient {
        LinearGradient(colors: [strokeTop, strokeBottom],
                       startPoint: .top, endPoint: .bottom)
    }

    static var accentFill: LinearGradient {
        LinearGradient(colors: [accentBright, accent],
                       startPoint: .top, endPoint: .bottom)
    }
}

// MARK: - Card

struct Card<Content: View>: View {
    private let content: Content
    private let padding: CGFloat

    init(padding: CGFloat = 20, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.cardStroke, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
    }
}

// MARK: - Step header

enum StepState {
    case pending, active, done

    var tint: Color {
        switch self {
        case .pending: return Theme.textTertiary
        case .active:  return Theme.accent
        case .done:    return Theme.accent
        }
    }
}

struct StepHeader: View {
    let number: Int
    let title: String
    var detail: String? = nil
    var state: StepState = .pending

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(state == .done ? Theme.accent : Theme.surface)
                    .overlay(Circle().strokeBorder(
                        state == .pending ? Theme.hairline : Theme.accent.opacity(0.6),
                        lineWidth: 1))
                if state == .done {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.black.opacity(0.8))
                } else {
                    Text("\(number)")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(state.tint)
                }
            }
            .frame(width: 24, height: 24)

            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.text)

            Spacer()

            if let detail {
                Text(detail)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textSecond)
            }
        }
    }
}

// MARK: - Buttons

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PrimaryButtonBody(configuration: configuration)
    }
}

/// Separate view so that @Environment and @State actually track updates.
/// (It must not be called `Body`, which would collide with ButtonStyle's
/// associated type.)
struct PrimaryButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    var body: some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(isEnabled ? Color.black.opacity(0.86) : Theme.textTertiary)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isEnabled ? AnyShapeStyle(Theme.accentFill)
                                    : AnyShapeStyle(Theme.surface))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Color.white.opacity(isEnabled ? 0.22 : 0.06), lineWidth: 1)
            )
            .shadow(color: Theme.accent.opacity(isEnabled && hovering ? 0.45 : 0.0),
                    radius: 10, y: 3)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.15), value: hovering)
            .animation(.easeOut(duration: 0.10), value: configuration.isPressed)
    }
}

struct GhostButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        GhostButtonBody(configuration: configuration)
    }
}

struct GhostButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    var body: some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(isEnabled ? Theme.text : Theme.textTertiary)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(hovering && isEnabled ? Theme.surfaceHover : Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.7 : 1)
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.12), value: hovering)
    }
}

struct LinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Theme.accent)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(Rectangle())
    }
}

// MARK: - Small parts

struct Pill: View {
    let text: String
    var tint: Color = Theme.textSecond
    var filled: Bool = false

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundStyle(filled ? tint : Theme.textSecond)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                Capsule().fill(filled ? tint.opacity(0.16) : Theme.surface)
            )
            .overlay(Capsule().strokeBorder(filled ? tint.opacity(0.35) : Theme.hairline, lineWidth: 1))
    }
}

struct MonoTag: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
            .foregroundStyle(Theme.textTertiary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .background(Theme.inset, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
    }
}

struct IconTile: View {
    let symbol: String
    var active: Bool = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(active ? Theme.accentDim : Theme.surface)
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(active ? Theme.accent.opacity(0.35) : Theme.hairline, lineWidth: 1)
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(active ? Theme.accentBright : Theme.textSecond)
        }
        .frame(width: 34, height: 34)
        .animation(.easeOut(duration: 0.18), value: active)
    }
}

// MARK: - Drop zone

struct DropZone<Content: View>: View {
    private let isTargeted: Bool
    private let isFilled: Bool
    private let content: Content

    init(isTargeted: Bool, isFilled: Bool, @ViewBuilder content: () -> Content) {
        self.isTargeted = isTargeted
        self.isFilled = isFilled
        self.content = content()
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isTargeted ? Theme.accent.opacity(0.10)
                                     : (isFilled ? Theme.accent.opacity(0.05) : Theme.inset))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.5,
                                                     dash: isFilled ? [] : [7, 6]))
                    .foregroundStyle(isTargeted ? Theme.accent
                                                : (isFilled ? Theme.accent.opacity(0.45)
                                                            : Color.white.opacity(0.16)))
            )
            .animation(.easeOut(duration: 0.15), value: isTargeted)
            .animation(.easeOut(duration: 0.2), value: isFilled)
    }
}
