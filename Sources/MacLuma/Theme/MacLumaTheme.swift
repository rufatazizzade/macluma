import SwiftUI
import AppKit

// MARK: - Adaptive color tokens

private func dynamicColor(light: UInt32, dark: UInt32) -> Color {
    Color(nsColor: NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let hex = isDark ? dark : light
        return NSColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    })
}

enum ML {
    static let canvas = dynamicColor(light: 0xF7F8FA, dark: 0x111317)
    static let surface = dynamicColor(light: 0xFFFFFF, dark: 0x16181D)
    static let elevated = dynamicColor(light: 0xF1F3F5, dark: 0x1E2128)
    static let hairline = dynamicColor(light: 0xE5E7EB, dark: 0x2A2E37)

    static let ink = dynamicColor(light: 0x111827, dark: 0xF3F4F6)
    static let inkInverse = dynamicColor(light: 0xF9FAFB, dark: 0x111317)
    static let inkSecondary = dynamicColor(light: 0x6B7280, dark: 0x9CA3AF)
    static let inkMuted = dynamicColor(light: 0x9CA3AF, dark: 0x6B7280)

    static let accent = dynamicColor(light: 0x2563EB, dark: 0x3B82F6)
    static let active = dynamicColor(light: 0x10B981, dark: 0x34D399)
    static let paused = dynamicColor(light: 0xD97706, dark: 0xF59E0B)
    static let danger = dynamicColor(light: 0xDC2626, dark: 0xF87171)

    static let cardRadius: CGFloat = 14
    static let artRadius: CGFloat = 12
}

// MARK: - Card / section helpers

struct MLCard: ViewModifier {
    var padding: CGFloat = 16
    var radius: CGFloat = ML.cardRadius

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(ML.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(ML.hairline, lineWidth: 1)
            )
    }
}

extension View {
    func mlCard(padding: CGFloat = 16, radius: CGFloat = ML.cardRadius) -> some View {
        modifier(MLCard(padding: padding, radius: radius))
    }

    /// Standard page canvas behind a screen.
    func mlCanvas() -> some View {
        background(ML.canvas.ignoresSafeArea())
    }
}

struct MLPageHeader<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(ML.ink)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundStyle(ML.inkSecondary)
                }
            }
            Spacer(minLength: 12)
            trailing()
        }
    }
}

extension MLPageHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = { EmptyView() }
    }
}

/// A scrolling page with canvas background, padded content and a header.
struct MLPage<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                content()
            }
            .padding(.horizontal, 28)
            .padding(.top, 28)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .mlCanvas()
    }
}

/// Grouped, Apple-Settings-style card. Children are separated by hairlines.
struct MLSectionCard<Content: View>: View {
    var title: String? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(ML.inkSecondary)
                    .padding(.leading, 4)
            }
            VStack(alignment: .leading, spacing: 0) {
                _VariadicView.Tree(MLDividedLayout()) { content() }
            }
            .background(ML.surface, in: RoundedRectangle(cornerRadius: ML.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: ML.cardRadius, style: .continuous)
                    .strokeBorder(ML.hairline, lineWidth: 1)
            )
        }
    }
}

private struct MLDividedLayout: _VariadicView_UnaryViewRoot {
    func body(children: _VariadicView.Children) -> some View {
        let last = children.last?.id
        VStack(alignment: .leading, spacing: 0) {
            ForEach(children) { child in
                child
                if child.id != last {
                    Rectangle().fill(ML.hairline).frame(height: 1).padding(.leading, 16)
                }
            }
        }
    }
}

// MARK: - Rows

struct MLRow<Trailing: View>: View {
    let title: String
    var detail: String? = nil
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(ML.ink)
                if let detail {
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundStyle(ML.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            trailing()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct MLToggleRow: View {
    let title: String
    var detail: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        MLRow(title: title, detail: detail) {
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(ML.accent)
        }
    }
}

// MARK: - Buttons & chips

struct MLPrimaryButtonStyle: ButtonStyle {
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 12 : 13, weight: .semibold))
            .foregroundStyle(ML.inkInverse)
            .padding(.horizontal, compact ? 14 : 18)
            .padding(.vertical, compact ? 5 : 8)
            .background(ML.ink, in: Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct MLSecondaryPillStyle: ButtonStyle {
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 12 : 13, weight: .medium))
            .foregroundStyle(ML.ink)
            .padding(.horizontal, compact ? 14 : 18)
            .padding(.vertical, compact ? 5 : 8)
            .background(ML.elevated, in: Capsule())
            .overlay(Capsule().strokeBorder(ML.hairline, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// White pill used on top of gradient banners.
struct MLLightPillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Color(red: 0.07, green: 0.09, blue: 0.15))
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .background(Color.white, in: Capsule())
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

extension ButtonStyle where Self == MLPrimaryButtonStyle {
    static var mlPrimary: MLPrimaryButtonStyle { MLPrimaryButtonStyle() }
    static var mlPrimaryCompact: MLPrimaryButtonStyle { MLPrimaryButtonStyle(compact: true) }
}

extension ButtonStyle where Self == MLSecondaryPillStyle {
    static var mlSecondary: MLSecondaryPillStyle { MLSecondaryPillStyle() }
    static var mlSecondaryCompact: MLSecondaryPillStyle { MLSecondaryPillStyle(compact: true) }
}

extension ButtonStyle where Self == MLLightPillStyle {
    static var mlLightPill: MLLightPillStyle { MLLightPillStyle() }
}

/// Category pill / tag. Selected = ink fill.
struct MLChip: View {
    let title: String
    var isSelected = false
    var action: (() -> Void)? = nil

    var body: some View {
        if let action {
            Button(action: action) { label }.buttonStyle(.plain)
        } else {
            label
        }
    }

    private var label: some View {
        Text(title)
            .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
            .foregroundStyle(isSelected ? ML.inkInverse : ML.inkSecondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(isSelected ? ML.ink : ML.elevated, in: Capsule())
            .overlay(Capsule().strokeBorder(isSelected ? Color.clear : ML.hairline, lineWidth: 1))
    }
}

/// Small status badge with a dot (e.g. green "Playing").
struct MLStatusDot: View {
    let text: String
    let color: Color
    var font: Font = .system(size: 11, weight: .medium)

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text).font(font).foregroundStyle(color)
        }
    }
}

/// Rounded search pill.
struct MLSearchField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundStyle(ML.inkMuted)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(ML.inkMuted)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(ML.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(ML.hairline, lineWidth: 1))
    }
}

/// Inline warning banner (import / catalog errors).
struct MLNotice: View {
    let message: String
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(ML.paused)
            Text(message).font(.system(size: 12)).foregroundStyle(ML.ink)
            Spacer()
            Button("Dismiss", action: onDismiss)
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(ML.accent)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 9)
        .background(ML.paused.opacity(0.12))
    }
}

/// Quiet artwork placeholder.
struct MLArtPlaceholder: View {
    var body: some View {
        LinearGradient(
            colors: [ML.elevated, ML.hairline],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .overlay {
            Image(systemName: "photo")
                .font(.system(size: 20))
                .foregroundStyle(ML.inkMuted)
        }
    }
}

/// Badge overlaid on artwork.
struct MLArtBadge: View {
    let text: String
    var systemImage: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage { Image(systemName: systemImage).font(.system(size: 9, weight: .bold)) }
            Text(text).font(.system(size: 10, weight: .semibold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Color.black.opacity(0.5), in: Capsule())
    }
}
