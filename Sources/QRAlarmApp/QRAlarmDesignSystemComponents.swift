// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import QRAlarmCore

// MARK: - Adaptive Layout Primitives (Mirrors core/ui/adaptive/*)

public struct AdaptiveContentWidthModifier: ViewModifier {
    public let maxWidth: CGFloat

    public func body(content: Content) -> some View {
        content
            .frame(maxWidth: maxWidth)
            .frame(maxWidth: .infinity)
    }
}

public extension View {
    func adaptiveContentWidth(_ maxWidth: CGFloat = 640) -> some View {
        modifier(AdaptiveContentWidthModifier(maxWidth: maxWidth))
    }
}

public struct AdaptiveScreenLayout<SinglePane: View, TwoPane: View>: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    private let singlePane: () -> SinglePane
    private let twoPane: () -> TwoPane

    public init(
        @ViewBuilder singlePane: @escaping () -> SinglePane,
        @ViewBuilder twoPane: @escaping () -> TwoPane
    ) {
        self.singlePane = singlePane
        self.twoPane = twoPane
    }

    public var body: some View {
        if horizontalSizeClass == .regular {
            twoPane()
        } else {
            singlePane()
        }
    }
}

public struct TwoPaneRowView<Start: View, End: View>: View {
    private let start: () -> Start
    private let end: () -> End
    private let spacing: CGFloat

    public init(
        spacing: CGFloat = QRAlarmSpace.mediumLarge,
        @ViewBuilder start: @escaping () -> Start,
        @ViewBuilder end: @escaping () -> End
    ) {
        self.spacing = spacing
        self.start = start
        self.end = end
    }

    public var body: some View {
        HStack(alignment: .center, spacing: spacing) {
            start()
                .frame(maxWidth: .infinity)
            end()
                .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Design System Controls (Mirrors core/designsystem/component/*)

public struct QRAlarmCheckbox: View {
    public let label: String
    public let isChecked: Bool
    public let onCheckedChange: (Bool) -> Void

    public init(label: String, isChecked: Bool, onCheckedChange: @escaping (Bool) -> Void) {
        self.label = label
        self.isChecked = isChecked
        self.onCheckedChange = onCheckedChange
    }

    public var body: some View {
        Button {
            onCheckedChange(!isChecked)
        } label: {
            HStack(spacing: QRAlarmSpace.smallMedium) {
                Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(isChecked ? QRAlarmColors.gold : QRAlarmColors.nobel)
                Text(label)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white)
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

public struct QRAlarmRadioButton: View {
    public let label: String
    public let subtitle: String?
    public let isSelected: Bool
    public let onSelect: () -> Void

    public init(
        label: String,
        subtitle: String? = nil,
        isSelected: Bool,
        onSelect: @escaping () -> Void
    ) {
        self.label = label
        self.subtitle = subtitle
        self.isSelected = isSelected
        self.onSelect = onSelect
    }

    public var body: some View {
        Button(action: onSelect) {
            HStack(alignment: .top, spacing: QRAlarmSpace.smallMedium) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(isSelected ? QRAlarmColors.gold : QRAlarmColors.nobel)
                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .font(.system(size: 15, weight: isSelected ? .bold : .medium))
                        .foregroundColor(.white)
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 13))
                            .foregroundColor(QRAlarmColors.nobel)
                    }
                }
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

public struct QRAlarmComboBoxOption<Value: Hashable>: Identifiable {
    public let id: Value
    public let title: String
    public let subtitle: String?

    public init(id: Value, title: String, subtitle: String? = nil) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
    }
}

public struct QRAlarmComboBox<Value: Hashable>: View {
    public let title: String
    public let options: [QRAlarmComboBoxOption<Value>]
    public let selected: Value
    public let onSelect: (Value) -> Void

    @State private var isExpanded: Bool = false

    public init(
        title: String,
        options: [QRAlarmComboBoxOption<Value>],
        selected: Value,
        onSelect: @escaping (Value) -> Void
    ) {
        self.title = title
        self.options = options
        self.selected = selected
        self.onSelect = onSelect
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: QRAlarmSpace.small) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack {
                    Text(options.first { $0.id == selected }?.title ?? title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer()
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .foregroundColor(QRAlarmColors.gold)
                }
                .padding(.horizontal, QRAlarmSpace.smallMedium)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.1)))
            }
            .buttonStyle(.plain)

            if isExpanded {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(options) { option in
                        QRAlarmRadioButton(
                            label: option.title,
                            subtitle: option.subtitle,
                            isSelected: option.id == selected
                        ) {
                            onSelect(option.id)
                            withAnimation {
                                isExpanded = false
                            }
                        }
                    }
                }
                .padding(QRAlarmSpace.small)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.25)))
            }
        }
    }
}

public struct QRAlarmSliderControl: View {
    public let title: String
    public let valueText: String
    public let range: ClosedRange<Double>
    public let step: Double
    @Binding public var value: Double

    public init(
        title: String,
        valueText: String,
        range: ClosedRange<Double>,
        step: Double,
        value: Binding<Double>
    ) {
        self.title = title
        self.valueText = valueText
        self.range = range
        self.step = step
        self._value = value
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: QRAlarmSpace.small) {
            HStack {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                Spacer()
                Text(valueText)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(QRAlarmColors.gold)
            }
            Slider(value: $value, in: range, step: step)
                .tint(QRAlarmColors.gold)
        }
        .padding(QRAlarmSpace.smallMedium)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.08)))
    }
}

public struct QRAlarmSwitchControl: View {
    public let title: String
    public let subtitle: String?
    public let isOn: Bool
    public let onToggle: (Bool) -> Void

    public init(
        title: String,
        subtitle: String? = nil,
        isOn: Bool,
        onToggle: @escaping (Bool) -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isOn = isOn
        self.onToggle = onToggle
    }

    public var body: some View {
        Toggle(isOn: Binding(get: { isOn }, set: onToggle)) {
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
        }
        .tint(QRAlarmColors.butterflyBush)
    }
}

// MARK: - Named Code Picker & Missing Permissions Bottom Sheet

public struct NamedCodePickerView: View {
    public let codes: [Code]
    public let selectedCode: Code?
    public let onPick: (Code) -> Void
    public let onDismiss: () -> Void

    public var body: some View {
        SheetContainerView(title: "Pick default code", onDismiss: onDismiss) {
            if codes.isEmpty {
                Text("No saved codes yet.")
                    .font(.system(size: 15))
                    .foregroundColor(QRAlarmColors.nobel)
                    .padding(.vertical, QRAlarmSpace.medium)
            } else {
                ForEach(codes, id: \.codeId) { code in
                    SelectionOptionRow(
                        title: code.displayName,
                        isSelected: selectedCode?.codeId == code.codeId,
                        symbolName: "qrcode"
                    ) {
                        onPick(code)
                    }
                }
            }
        }
    }
}

public struct MissingPermissionsBottomSheet: View {
    public let dialogState: PermissionsDialogState
    public let onGrantCamera: () -> Void
    public let onGrantNotifications: () -> Void
    public let onDismiss: () -> Void

    public var body: some View {
        SheetContainerView(title: "Permissions required!", onDismiss: onDismiss) {
            Text("QRAlarm needs the following permissions to work reliably:")
                .font(.system(size: 14))
                .foregroundColor(QRAlarmColors.nobel)

            if dialogState.cameraPermissionState == false {
                HStack(spacing: QRAlarmSpace.smallMedium) {
                    Image(systemName: "camera.fill").foregroundColor(QRAlarmColors.gold)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Camera")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                        Text("Used for scanning the QR/Bar codes.")
                            .font(.system(size: 12))
                            .foregroundColor(QRAlarmColors.nobel)
                    }
                    Spacer()
                    Button("Grant") { onGrantCamera() }
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 8).fill(QRAlarmColors.butterflyBush))
                }
                .qrAlarmCard(theme: .default, padding: QRAlarmSpace.smallMedium)
            }

            if dialogState.notificationsPermissionState == false {
                HStack(spacing: QRAlarmSpace.smallMedium) {
                    Image(systemName: "bell.badge.fill").foregroundColor(QRAlarmColors.gold)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Notifications")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                        Text("Used to accompany the alarm with a visible notification.")
                            .font(.system(size: 12))
                            .foregroundColor(QRAlarmColors.nobel)
                    }
                    Spacer()
                    Button("Grant") { onGrantNotifications() }
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 8).fill(QRAlarmColors.butterflyBush))
                }
                .qrAlarmCard(theme: .default, padding: QRAlarmSpace.smallMedium)
            }
        }
    }
}

// MARK: - Upcoming Alarm Widget Preview View (Mirrors features/widget/QRAlarmWidget.kt)

public struct QRAlarmWidgetCardView: View {
    public let snapshot: UpcomingAlarmWidgetSnapshot
    public let onTap: () -> Void

    public init(snapshot: UpcomingAlarmWidgetSnapshot, onTap: @escaping () -> Void = {}) {
        self.snapshot = snapshot
        self.onTap = onTap
    }

    public var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: "alarm.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(QRAlarmColors.gold)
                    Text(snapshot.title)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(QRAlarmColors.gold)
                    Spacer()
                    Text(snapshot.dayBadgeText)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white.opacity(0.85))
                }

                Text(snapshot.timeText)
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)

                if let label = snapshot.labelText, !label.isEmpty {
                    Text(label)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(QRAlarmColors.nobel)
                        .lineLimit(1)
                }
            }
            .padding(QRAlarmSpace.medium)
            .frame(maxWidth: 170, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [QRAlarmColors.jacarta, QRAlarmColors.blueZodiac],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.15), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("upcoming_alarm_widget_card")
    }
}
