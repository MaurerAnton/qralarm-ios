// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import UIKit
import QRAlarmCore

// MARK: - Color & Spacing Design System (Mirrors core/designsystem/theme)

public enum QRAlarmColors {
    public static let jacarta = Color(hex: 0xFF38285C)
    public static let blueZodiac = Color(hex: 0xFF0C1445)
    public static let butterflyBush = Color(hex: 0xFF5C54A4)
    public static let monza = Color(hex: 0xFFB00020)
    public static let nobel = Color(hex: 0xFFB7B7B7)
    public static let gold = Color(hex: 0xFFFFD700)
    public static let mobster = Color(hex: 0xFF79747E)
    public static let mischka = Color(hex: 0xFFE6E0E9)
    public static let azureRadiance = Color(hex: 0xFF009CFF)
    public static let surfaceDark = Color(hex: 0xFF24193B)
    public static let cardDark = Color(hex: 0xFF302250)
    public static let cardElevated = Color(hex: 0xFF3D2D66)
}

public enum QRAlarmSpace {
    public static let xSmall: CGFloat = 4
    public static let small: CGFloat = 8
    public static let smallMedium: CGFloat = 12
    public static let medium: CGFloat = 16
    public static let mediumLarge: CGFloat = 24
    public static let large: CGFloat = 32
    public static let xLarge: CGFloat = 48
    public static let xxLarge: CGFloat = 64
}

public extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

// MARK: - QRAlarm Background & Theme

public struct QRAlarmGradientBackground: View {
    public let theme: Theme

    public init(theme: Theme) {
        self.theme = theme
    }

    public var body: some View {
        if theme == .default {
            LinearGradient(
                colors: [QRAlarmColors.jacarta, QRAlarmColors.blueZodiac],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        } else {
            Color(uiColor: .systemGroupedBackground)
                .ignoresSafeArea()
        }
    }
}

public struct QRAlarmCardModifier: ViewModifier {
    public let theme: Theme
    public let padding: CGFloat

    public func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(theme == .default ? QRAlarmColors.cardDark : Color(uiColor: .secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(theme == .default ? 0.08 : 0.0), lineWidth: 1)
            )
    }
}

public extension View {
    func qrAlarmCard(theme: Theme, padding: CGFloat = QRAlarmSpace.medium) -> some View {
        modifier(QRAlarmCardModifier(theme: theme, padding: padding))
    }

    func qrAlarmPrimaryButtonStyle() -> some View {
        self.buttonStyle(QRAlarmPrimaryButtonStyle())
    }
}

public struct QRAlarmPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold, design: .rounded))
            .foregroundColor(.white.opacity(isEnabled ? 1.0 : 0.55))
            .padding(.vertical, 14)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(QRAlarmColors.butterflyBush.opacity(configuration.isPressed ? 0.75 : (isEnabled ? 1.0 : 0.45)))
            )
    }
}

public struct QRAlarmSecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold, design: .rounded))
            .foregroundColor(.white.opacity(isEnabled ? 0.95 : 0.45))
            .padding(.vertical, 12)
            .padding(.horizontal, 18)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(configuration.isPressed ? 0.8 : 0.35), lineWidth: 1.5)
            )
    }
}

// MARK: - Reusable UI Components

public struct QRAlarmDialogView: View {
    public let title: String
    public let message: String
    public let positiveButtonText: String
    public let negativeButtonText: String?
    public let onPositiveClick: () -> Void
    public let onNegativeClick: (() -> Void)?

    public init(
        title: String,
        message: String,
        positiveButtonText: String = "OK",
        negativeButtonText: String? = nil,
        onPositiveClick: @escaping () -> Void,
        onNegativeClick: (() -> Void)? = nil
    ) {
        self.title = title
        self.message = message
        self.positiveButtonText = positiveButtonText
        self.negativeButtonText = negativeButtonText
        self.onPositiveClick = onPositiveClick
        self.onNegativeClick = onNegativeClick
    }

    public var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()

            VStack(alignment: .leading, spacing: QRAlarmSpace.medium) {
                Text(title)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(.white)

                Text(message)
                    .font(.system(size: 15, weight: .regular))
                    .foregroundColor(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: QRAlarmSpace.smallMedium) {
                    Spacer()
                    if let negativeButtonText {
                        Button(negativeButtonText) {
                            onNegativeClick?()
                        }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white.opacity(0.8))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .accessibilityIdentifier("dialog_negative_button")
                    }
                    Button(positiveButtonText) {
                        onPositiveClick()
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(QRAlarmColors.butterflyBush)
                    )
                    .accessibilityIdentifier("dialog_positive_button")
                }
            }
            .padding(QRAlarmSpace.mediumLarge)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(hex: 0xFF2A1F47))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.15), lineWidth: 1)
            )
            .padding(.horizontal, 24)
            .accessibilityIdentifier("qralarm_dialog")
        }
        .zIndex(100)
    }
}

public struct TopBarView: View {
    public let title: String
    public let leadingIcon: String
    public let leadingAction: () -> Void
    public let trailingIcon: String?
    public let trailingAction: (() -> Void)?

    public init(
        title: String,
        leadingIcon: String = "chevron.left",
        leadingAction: @escaping () -> Void,
        trailingIcon: String? = nil,
        trailingAction: (() -> Void)? = nil
    ) {
        self.title = title
        self.leadingIcon = leadingIcon
        self.leadingAction = leadingAction
        self.trailingIcon = trailingIcon
        self.trailingAction = trailingAction
    }

    public var body: some View {
        ZStack {
            Text(title)
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .foregroundColor(.white)
                .lineLimit(1)

            HStack {
                Button(action: leadingAction) {
                    Image(systemName: leadingIcon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("nav_back_button")

                Spacer()

                if let trailingIcon, let trailingAction {
                    Button(action: trailingAction) {
                        Image(systemName: trailingIcon)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("nav_trailing_button")
                } else {
                    Spacer().frame(width: 44, height: 44)
                }
            }
        }
        .padding(.horizontal, QRAlarmSpace.xSmall)
        .frame(height: 52)
        .background(Color.black.opacity(0.15))
    }
}

public struct ToggleSettingRow: View {
    public let title: String
    public let subtitle: String?
    public let isChecked: Bool
    public let onToggle: (Bool) -> Void

    public init(
        title: String,
        subtitle: String? = nil,
        isChecked: Bool,
        onToggle: @escaping (Bool) -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isChecked = isChecked
        self.onToggle = onToggle
    }

    public var body: some View {
        Toggle(isOn: Binding(
            get: { isChecked },
            set: { onToggle($0) }
        )) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundColor(QRAlarmColors.nobel)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(QRAlarmColors.butterflyBush)
        .padding(.vertical, 6)
    }
}

public struct ChoiceSettingRow: View {
    public let title: String
    public let valueText: String
    public let subtitle: String?
    public let action: () -> Void

    public init(
        title: String,
        valueText: String,
        subtitle: String? = nil,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.valueText = valueText
        self.subtitle = subtitle
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.white)
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 12))
                            .foregroundColor(QRAlarmColors.nobel)
                    }
                }
                Spacer()
                Text(valueText)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(QRAlarmColors.gold)
                    .multilineTextAlignment(.trailing)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(QRAlarmColors.nobel)
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

public struct NavigationSettingRow: View {
    public let title: String
    public let subtitle: String?
    public let symbolName: String
    public let identifier: String?
    public let action: () -> Void

    public init(
        title: String,
        subtitle: String? = nil,
        symbolName: String = "chevron.left.forwardslash.chevron.right",
        identifier: String? = nil,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.symbolName = symbolName
        self.identifier = identifier
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: QRAlarmSpace.smallMedium) {
                Image(systemName: symbolName)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(QRAlarmColors.gold)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 13))
                            .foregroundColor(QRAlarmColors.nobel)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(QRAlarmColors.nobel)
            }
            .padding(.vertical, 12)
            .padding(.horizontal, QRAlarmSpace.small)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityIdentifier(identifier ?? "nav_row_\(title)")
    }
}

public struct CodeNameChipView: View {
    public let codeName: String

    public init(codeName: String) {
        self.codeName = codeName
    }

    public var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "qrcode")
                .font(.system(size: 13, weight: .semibold))
            Text(codeName)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundColor(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(QRAlarmColors.butterflyBush.opacity(0.85))
        )
    }
}

public struct SelectionOptionRow: View {
    public let title: String
    public let isSelected: Bool
    public let symbolName: String?
    public let identifier: String?
    public let onTap: () -> Void

    public init(
        title: String,
        isSelected: Bool,
        symbolName: String? = nil,
        identifier: String? = nil,
        onTap: @escaping () -> Void
    ) {
        self.title = title
        self.isSelected = isSelected
        self.symbolName = symbolName
        self.identifier = identifier
        self.onTap = onTap
    }

    public var body: some View {
        Button(action: onTap) {
            HStack(spacing: QRAlarmSpace.smallMedium) {
                if let symbolName {
                    Image(systemName: symbolName)
                        .foregroundColor(QRAlarmColors.gold)
                        .frame(width: 24)
                }
                Text(title)
                    .font(.system(size: 16, weight: isSelected ? .bold : .regular))
                    .foregroundColor(.white)
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(isSelected ? QRAlarmColors.gold : QRAlarmColors.nobel)
            }
            .padding(.vertical, 12)
            .padding(.horizontal, QRAlarmSpace.medium)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityIdentifier(identifier ?? "selection_row_\(title)")
    }
}

public struct SheetContainerView<Content: View>: View {
    public let title: String
    public let onDismiss: () -> Void
    @ViewBuilder public let content: () -> Content

    public init(title: String, onDismiss: @escaping () -> Void, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.onDismiss = onDismiss
        self.content = content
    }

    public var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Text(title)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Spacer()
                    Button {
                        onDismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 24))
                            .foregroundColor(QRAlarmColors.nobel)
                    }
                    .accessibilityIdentifier("sheet_close_button")
                }
                .padding(.horizontal, QRAlarmSpace.medium)
                .padding(.top, QRAlarmSpace.medium)
                .padding(.bottom, QRAlarmSpace.small)

                Divider().background(Color.white.opacity(0.15))

                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        content()
                    }
                    .padding(QRAlarmSpace.medium)
                }
            }
            .frame(maxHeight: UIScreen.main.bounds.height * 0.72)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color(hex: 0xFF281C45))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
            )
            .padding(.horizontal, 12)
            .padding(.bottom, 20)
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .zIndex(90)
    }
}
