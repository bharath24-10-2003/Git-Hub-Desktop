import SwiftUI

enum PullRequestAppearance {
    static let detailInset: CGFloat = 20
}

extension View {
    @ViewBuilder
    func pullRequestNavigationPickerStyle() -> some View {
        if #available(macOS 27.0, *) {
            pickerStyle(.tabs)
        } else {
            pickerStyle(.segmented)
        }
    }
}

struct PullRequestPanel<Content: View>: View {
    @Environment(\.colorSchemeContrast) private var contrast
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.035), in: shape)
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(Color.primary.opacity(contrast == .increased ? 0.58 : 0.24))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}

struct PullRequestSectionRule: View {
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(contrast == .increased ? 0.58 : 0.24))
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

enum PullRequestTone {
    case neutral, positive, caution, negative, merged

    func color(in scheme: ColorScheme) -> Color {
        let colors: (light: UInt32, dark: UInt32)
        switch self {
        case .neutral: return .secondary
        case .positive: colors = (0x196742, 0x88DEAD)
        case .caution: colors = (0x80500F, 0xF8CE82)
        case .negative: colors = (0xA12E3B, 0xFFA8AF)
        case .merged: colors = (0x6636A3, 0xD0B0FF)
        }

        let rgb = scheme == .dark ? colors.dark : colors.light
        return Color(
            .sRGB,
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255
        )
    }
}

struct PullRequestStatus {
    let title: String
    let icon: String
    let tone: PullRequestTone

    static func lifecycle(_ title: String) -> Self {
        switch title {
        case "Open": Self(title: title, icon: "arrow.triangle.branch", tone: .positive)
        case "Draft": Self(title: title, icon: "circle.dashed", tone: .neutral)
        case "Merged": Self(title: title, icon: "arrow.triangle.merge", tone: .merged)
        case "Closed": Self(title: title, icon: "xmark.circle", tone: .negative)
        default: Self(title: title, icon: "questionmark.circle", tone: .neutral)
        }
    }
}

struct PullRequestStatusBadge: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    let status: PullRequestStatus

    var body: some View {
        let color = status.tone.color(in: scheme)
        Label(status.title, systemImage: status.icon)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(contrast == .increased ? Color.primary : color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.11), in: Capsule())
            .overlay {
                if contrast == .increased {
                    Capsule().strokeBorder(Color.primary.opacity(0.65))
                }
            }
    }
}

struct PullRequestChangeCounts: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    let additions: Int
    let deletions: Int
    var selected = false

    var body: some View {
        let usesSystemForeground = selected || contrast == .increased
        HStack(spacing: 7) {
            Text("+\(additions)")
                .foregroundStyle(usesSystemForeground ? Color.primary : PullRequestTone.positive.color(in: scheme))
            Text("−\(deletions)")
                .foregroundStyle(usesSystemForeground ? Color.primary : PullRequestTone.negative.color(in: scheme))
        }
        .font(.system(.subheadline, design: .monospaced).weight(.medium))
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(additions) additions, \(deletions) deletions")
    }
}
