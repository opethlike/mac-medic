import SwiftUI
import MacMedicCore

enum MedicButtonTone {
    case primary
    case medicalCrimson
    case subtle
    case destructive
}

struct MedicFocusableButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = MedicTheme.radiusMD
    var isCapsule: Bool = false
    var tactilePress: Bool = false
    var isExternallyFocused: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        MedicFocusableButtonBody(
            configuration: configuration,
            cornerRadius: cornerRadius,
            isCapsule: isCapsule,
            tactilePress: tactilePress,
            isExternallyFocused: isExternallyFocused
        )
    }
}

private struct MedicFocusableButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let cornerRadius: CGFloat
    let isCapsule: Bool
    let tactilePress: Bool
    let isExternallyFocused: Bool

    @FocusState private var isFocused: Bool

    var body: some View {
        let showsFocusRing = isFocused || isExternallyFocused
        configuration.label
            .scaleEffect(tactilePress && configuration.isPressed ? 0.982 : 1.0)
            .brightness(tactilePress && configuration.isPressed ? -0.04 : 0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .focusEffectDisabled()
            .focused($isFocused)
            .medicFocusRing(cornerRadius: cornerRadius, isFocused: showsFocusRing, isCapsule: isCapsule)
    }
}

private struct MedicTactilePressStyle: ButtonStyle {
    var cornerRadius: CGFloat = MedicTheme.radiusMD

    func makeBody(configuration: Configuration) -> some View {
        MedicFocusableButtonBody(
            configuration: configuration,
            cornerRadius: cornerRadius,
            isCapsule: false,
            tactilePress: true,
            isExternallyFocused: false
        )
    }
}

private struct MedicFocusRingOverlayModifier: ViewModifier {
    let cornerRadius: CGFloat
    let isFocused: Bool
    let isCapsule: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    func body(content: Content) -> some View {
        let ringColor = MedicTheme.focusRingColor(for: colorScheme, contrast: colorSchemeContrast)
        let lineWidth = MedicTheme.focusRingLineWidth(for: colorSchemeContrast)

        content.overlay {
            if isFocused {
                if isCapsule {
                    Capsule(style: .continuous)
                        .strokeBorder(ringColor, lineWidth: lineWidth)
                        .shadow(color: ringColor.opacity(0.35), radius: 2)
                        .allowsHitTesting(false)
                } else {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(ringColor, lineWidth: lineWidth)
                        .shadow(color: ringColor.opacity(0.35), radius: 2)
                        .allowsHitTesting(false)
                }
            }
        }
    }
}

private struct MedicSelfFocusRingModifier: ViewModifier {
    let cornerRadius: CGFloat
    let isCapsule: Bool

    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .focusEffectDisabled()
            .focused($isFocused)
            .medicFocusRing(cornerRadius: cornerRadius, isFocused: isFocused, isCapsule: isCapsule)
    }
}

private struct MedicSelectableModifier: ViewModifier {
    let isSelected: Bool

    func body(content: Content) -> some View {
        content
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityRemoveTraits(isSelected ? [] : .isSelected)
    }
}

private struct MedicDisclosureModifier: ViewModifier {
    let isExpanded: Bool

    func body(content: Content) -> some View {
        content
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
    }
}

extension View {
    func medicFocusRing(cornerRadius: CGFloat = MedicTheme.radiusMD, isCapsule: Bool = false) -> some View {
        modifier(MedicSelfFocusRingModifier(cornerRadius: cornerRadius, isCapsule: isCapsule))
    }

    func medicFocusRing(cornerRadius: CGFloat = MedicTheme.radiusMD, isFocused: Bool, isCapsule: Bool = false) -> some View {
        modifier(MedicFocusRingOverlayModifier(cornerRadius: cornerRadius, isFocused: isFocused, isCapsule: isCapsule))
    }

    func medicSelectable(isSelected: Bool) -> some View {
        modifier(MedicSelectableModifier(isSelected: isSelected))
    }

    func medicDisclosure(isExpanded: Bool) -> some View {
        modifier(MedicDisclosureModifier(isExpanded: isExpanded))
    }
}

struct MedicSearchField: View {
    let placeholder: String
    @Binding var text: String
    var fillOpacity: Double = 1.0

    @FocusState private var isFieldFocused: Bool

    init(
        _ placeholder: String,
        text: Binding<String>,
        fillOpacity: Double = 1.0
    ) {
        self.placeholder = placeholder
        self._text = text
        self.fillOpacity = fillOpacity
    }

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(MedicTheme.textSecondary)
                .accessibilityHidden(true)

            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .focusEffectDisabled()
                .focused($isFieldFocused)
                .font(.system(size: 12.5))
                .foregroundStyle(MedicTheme.textPrimary)

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(MedicTheme.textSecondary)
                        .padding(2)
                        .contentShape(Circle())
                }
                .buttonStyle(MedicFocusableButtonStyle(isCapsule: true))
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                .fill(MedicTheme.surfaceBG.opacity(fillOpacity))
        )
        .overlay(
            RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                .strokeBorder(MedicTheme.hairline, lineWidth: 1)
        )
        .medicFocusRing(cornerRadius: MedicTheme.radiusMD, isFocused: isFieldFocused)
    }
}

final class MedicHoverState: ObservableObject {
    @Published var isHovered: Bool = false
}

struct MedicActionButton: View {
    let title: String
    let icon: String?
    let tone: MedicButtonTone
    let isCompact: Bool
    let isDisabled: Bool
    let action: () -> Void

    @StateObject private var hover = MedicHoverState()
    @Environment(\.colorScheme) private var colorScheme

    private var isHovered: Bool { hover.isHovered }

    init(
        _ title: String,
        icon: String? = nil,
        tone: MedicButtonTone = .subtle,
        isCompact: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.icon = icon
        self.tone = tone
        self.isCompact = isCompact
        self.isDisabled = isDisabled
        self.action = action
    }

    var body: some View {
        let radius: CGFloat = isCompact ? 8 : 10
        let minHeight: CGFloat = isCompact ? 29 : 36
        let hPad: CGFloat = isCompact ? 11 : 15
        let fontSize: CGFloat = isCompact ? 12 : 13

        Button(action: action) {
            HStack(spacing: isCompact ? 5.5 : 7) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: isCompact ? 11 : 12.5, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: fontSize, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, hPad)
            .frame(minHeight: minHeight)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(backgroundGradient)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(borderGradient, lineWidth: 1)
            )
            .shadow(color: dropShadowColor, radius: isCompact ? 5 : 10, y: isCompact ? 2 : 4)
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
        .buttonStyle(MedicTactilePressStyle(cornerRadius: radius))
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.44 : 1.0)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                hover.isHovered = hovering
            }
        }
    }

    private var foregroundColor: Color {
        switch tone {
        case .primary:
            return .white
        case .medicalCrimson:
            return .white
        case .destructive:
            return colorScheme == .dark
                ? Color(red: 1.0, green: 0.62, blue: 0.65)
                : Color(red: 0.78, green: 0.14, blue: 0.20)
        case .subtle:
            return MedicTheme.textPrimary
        }
    }

    private var backgroundGradient: LinearGradient {
        let lift = isHovered ? 0.06 : 0.0
        switch tone {
        case .primary:
            return LinearGradient(
                colors: [
                    Color(red: 0.165 + lift, green: 0.780 + lift * 0.5, blue: 0.620 + lift * 0.5),
                    Color(red: 0.105 + lift * 0.6, green: 0.605 + lift * 0.5, blue: 0.475 + lift * 0.5)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        case .medicalCrimson:
            return LinearGradient(
                colors: [
                    Color(red: 0.945 + lift * 0.5, green: 0.255 + lift, blue: 0.335 + lift),
                    Color(red: 0.745 + lift * 0.6, green: 0.125 + lift * 0.5, blue: 0.215 + lift * 0.5)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        case .destructive:
            return LinearGradient(
                colors: [
                    MedicTheme.coral.opacity(isHovered ? 0.28 : 0.18),
                    MedicTheme.coral.opacity(isHovered ? 0.18 : 0.11)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        case .subtle:
            if colorScheme == .dark {
                return LinearGradient(
                    colors: [
                        Color(red: 0.165 + lift, green: 0.205 + lift, blue: 0.275 + lift),
                        Color(red: 0.115 + lift * 0.7, green: 0.148 + lift * 0.7, blue: 0.208 + lift * 0.7)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            } else {
                return LinearGradient(
                    colors: [
                        Color.white,
                        Color(red: 0.945 - lift * 0.3, green: 0.942 - lift * 0.3, blue: 0.935 - lift * 0.3)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
    }

    private var borderGradient: LinearGradient {
        switch tone {
        case .primary:
            return LinearGradient(
                colors: [Color.white.opacity(0.36), Color.white.opacity(0.08)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .medicalCrimson:
            return LinearGradient(
                colors: [Color.white.opacity(0.38), Color.black.opacity(0.18)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .destructive:
            return LinearGradient(
                colors: [MedicTheme.coral.opacity(0.55), MedicTheme.coral.opacity(0.24)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .subtle:
            return LinearGradient(
                colors: colorScheme == .dark
                    ? [Color.white.opacity(isHovered ? 0.24 : 0.16), Color.white.opacity(0.05)]
                    : [Color.black.opacity(0.09), Color.black.opacity(0.14)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    private var dropShadowColor: Color {
        switch tone {
        case .primary:
            return MedicTheme.emerald.opacity(isHovered ? 0.38 : 0.24)
        case .medicalCrimson:
            return MedicTheme.medicalRed.opacity(isHovered ? 0.44 : 0.28)
        case .destructive:
            return MedicTheme.coral.opacity(0.14)
        case .subtle:
            return Color.black.opacity(colorScheme == .dark ? 0.24 : 0.05)
        }
    }
}

struct MedicCheckButton: View {
    let isChecked: Bool
    let action: () -> Void

    @StateObject private var hover = MedicHoverState()

    private var isHovered: Bool { hover.isHovered }

    init(isChecked: Bool, action: @escaping () -> Void) {
        self.isChecked = isChecked
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(
                        isChecked
                            ? LinearGradient(
                                colors: [MedicTheme.emerald, Color(red: 0.115, green: 0.635, blue: 0.500)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            : LinearGradient(
                                colors: [
                                    MedicTheme.surfaceBG.opacity(isHovered ? 1.0 : 0.85),
                                    MedicTheme.panelBottomBG
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                            .strokeBorder(
                                isChecked
                                    ? Color.white.opacity(0.32)
                                    : (isHovered ? MedicTheme.emerald.opacity(0.55) : MedicTheme.specularTop),
                                lineWidth: 1
                            )
                    )
                    .shadow(color: isChecked ? MedicTheme.emerald.opacity(0.32) : .clear, radius: 4, y: 1.5)

                if isChecked {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 18, height: 18)
            .contentShape(Rectangle())
        }
        .buttonStyle(MedicTactilePressStyle(cornerRadius: 5.5))
        .medicSelectable(isSelected: isChecked)
        .accessibilityValue(isChecked ? "Checked" : "Unchecked")
        .onHover { hover.isHovered = $0 }
    }
}

/// Sculpted anodized Swiss Medical Crimson shield with bold dimensional pure-white Medical Cross (+),
/// subtle engraved ECG pulse trace, specular bevel, and optional live outer health score ring.
struct MedicalCrossEmblem: View {
    let size: CGFloat
    let healthScore: Int?
    let severity: SeverityLevel

    @Environment(\.colorScheme) private var colorScheme

    init(size: CGFloat = 104, healthScore: Int? = nil, severity: SeverityLevel = .healthy) {
        self.size = size
        self.healthScore = healthScore
        self.severity = severity
    }

    var body: some View {
        let hasRing = healthScore != nil
        let ringWidth = max(3.0, size * 0.056)
        let shieldSize = hasRing ? size * 0.74 : size
        let shieldRadius = shieldSize * 0.255
        let accent = MedicTheme.color(for: severity)
        let progress = Double(max(0, min(100, healthScore ?? 100))) / 100.0

        ZStack {
            // Optional live outer diagnostic health ring
            if hasRing {
                Circle()
                    .stroke(
                        colorScheme == .dark ? Color.white.opacity(0.085) : Color.black.opacity(0.09),
                        lineWidth: ringWidth
                    )
                    .frame(width: size - ringWidth, height: size - ringWidth)

                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        AngularGradient(
                            gradient: Gradient(colors: [accent.opacity(0.65), accent]),
                            center: .center,
                            startAngle: .degrees(0),
                            endAngle: .degrees(360 * max(0.06, progress))
                        ),
                        style: StrokeStyle(lineWidth: ringWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: size - ringWidth, height: size - ringWidth)
                    .shadow(color: accent.opacity(0.45), radius: size * 0.06)
            }

            // Sculpted Swiss Medical Crimson Squircle Shield
            ZStack {
                let squircle = RoundedRectangle(cornerRadius: shieldRadius, style: .continuous)

                // Base anodized crimson metal body
                squircle
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.945, green: 0.265, blue: 0.340),
                                Color(red: 0.855, green: 0.165, blue: 0.250),
                                Color(red: 0.605, green: 0.082, blue: 0.155)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                // Top studio specular highlight bloom
                RadialGradient(
                    colors: [
                        Color.white.opacity(0.28),
                        Color.white.opacity(0.06),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.32, y: 0.12),
                    startRadius: 1,
                    endRadius: shieldSize * 0.62
                )
                .clipShape(squircle)

                // Subtle engraved ECG pulse waveform etched into the crimson enamel
                EngravedECGShape()
                    .stroke(
                        Color.white.opacity(size >= 64 ? 0.24 : 0.18),
                        style: StrokeStyle(lineWidth: max(1.0, shieldSize * 0.024), lineCap: .round, lineJoin: .round)
                    )
                    .frame(width: shieldSize * 0.86, height: shieldSize * 0.32)
                    .offset(y: shieldSize * 0.02)

                // Bold dimensional pure-white Medical Cross (+)
                medicalCrossView(shieldSize: shieldSize)

                // Precision specular outer bevel rim
                squircle
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.46),
                                Color.white.opacity(0.14),
                                Color.black.opacity(0.22)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: max(1.0, shieldSize * 0.022)
                    )
            }
            .frame(width: shieldSize, height: shieldSize)
            .shadow(color: MedicTheme.medicalRed.opacity(0.40), radius: size * 0.11, y: size * 0.04)
            .shadow(color: Color.black.opacity(0.35), radius: size * 0.06, y: size * 0.03)

            // Crisp floating live score badge on large hero emblems
            if let score = healthScore, size >= 84 {
                HStack(spacing: 3) {
                    Text("\(score)")
                        .font(.system(size: max(11, size * 0.125), weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    Text("/100")
                        .font(.system(size: max(8.5, size * 0.088), weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Color.white.opacity(0.68))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule()
                        .fill(Color(red: 0.068, green: 0.088, blue: 0.130))
                )
                .overlay(
                    Capsule()
                        .strokeBorder(accent.opacity(0.55), lineWidth: 1.2)
                )
                .shadow(color: Color.black.opacity(0.45), radius: 5, y: 2)
                .offset(y: (size * 0.5) - 4)
            }
        }
        .frame(width: size, height: size)
    }

    private func medicalCrossView(shieldSize: CGFloat) -> some View {
        let armLength = shieldSize * 0.56
        let armThickness = shieldSize * 0.195
        let corner = armThickness * 0.22

        return ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .frame(width: armLength, height: armThickness)
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .frame(width: armThickness, height: armLength)
        }
        .foregroundStyle(
            LinearGradient(
                colors: [Color.white, Color(red: 0.935, green: 0.955, blue: 0.975)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .shadow(color: Color(red: 0.36, green: 0.03, blue: 0.08).opacity(0.55), radius: shieldSize * 0.045, y: shieldSize * 0.025)
    }
}

private struct EngravedECGShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let midY = rect.midY
        let w = rect.width
        let h = rect.height

        path.move(to: CGPoint(x: 0, y: midY))
        path.addLine(to: CGPoint(x: w * 0.18, y: midY))
        path.addLine(to: CGPoint(x: w * 0.25, y: midY - h * 0.18))
        path.addLine(to: CGPoint(x: w * 0.31, y: midY))
        path.addLine(to: CGPoint(x: w * 0.38, y: midY))
        path.addLine(to: CGPoint(x: w * 0.44, y: midY + h * 0.32))
        path.addLine(to: CGPoint(x: w * 0.50, y: midY - h * 0.48))
        path.addLine(to: CGPoint(x: w * 0.56, y: midY + h * 0.36))
        path.addLine(to: CGPoint(x: w * 0.62, y: midY))
        path.addLine(to: CGPoint(x: w * 0.72, y: midY))
        path.addLine(to: CGPoint(x: w * 0.78, y: midY - h * 0.20))
        path.addLine(to: CGPoint(x: w * 0.84, y: midY))
        path.addLine(to: CGPoint(x: w, y: midY))
        return path
    }
}
