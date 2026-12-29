// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import Combine
import UIKit
import UniformTypeIdentifiers
import QRAlarmCore

// MARK: - Ringtone Configuration Sheet

public struct RingtoneConfigSheet: View {
    @EnvironmentObject private var appEnv: AppEnvironment
    public let availableRingtones: [Alarm.Ringtone]
    public let selectedRingtone: Alarm.Ringtone
    public let selectedVolumePercentage: Int?
    public let playingPreview: Alarm.Ringtone?
    public let hasCustomSound: Bool
    public let onPreviewToggle: (Alarm.Ringtone) -> Void
    public let onPickCustomSound: () -> Void
    public let onSelect: (Alarm.Ringtone, Int?) -> Void
    public let onDismiss: () -> Void

    @State private var chosenRingtone: Alarm.Ringtone
    @State private var useCustomVolume: Bool
    @State private var volumePercentage: Double

    public init(
        availableRingtones: [Alarm.Ringtone],
        selectedRingtone: Alarm.Ringtone,
        selectedVolumePercentage: Int?,
        playingPreview: Alarm.Ringtone?,
        hasCustomSound: Bool,
        onPreviewToggle: @escaping (Alarm.Ringtone) -> Void,
        onPickCustomSound: @escaping () -> Void,
        onSelect: @escaping (Alarm.Ringtone, Int?) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.availableRingtones = availableRingtones
        self.selectedRingtone = selectedRingtone
        self.selectedVolumePercentage = selectedVolumePercentage
        self.playingPreview = playingPreview
        self.hasCustomSound = hasCustomSound
        self.onPreviewToggle = onPreviewToggle
        self.onPickCustomSound = onPickCustomSound
        self.onSelect = onSelect
        self.onDismiss = onDismiss
        self._chosenRingtone = State(initialValue: selectedRingtone)
        self._useCustomVolume = State(initialValue: selectedVolumePercentage != nil)
        self._volumePercentage = State(initialValue: Double(selectedVolumePercentage ?? 80))
    }

    public var body: some View {
        SheetContainerView(title: "Ringtone", onDismiss: onDismiss) {
            ForEach(availableRingtones, id: \.self) { ringtone in
                HStack(spacing: QRAlarmSpace.smallMedium) {
                    Button {
                        chosenRingtone = ringtone
                    } label: {
                        HStack(spacing: QRAlarmSpace.smallMedium) {
                            Image(systemName: ringtone.symbolName)
                                .foregroundColor(QRAlarmColors.gold)
                                .frame(width: 24)
                            Text(ringtone.displayTitle)
                                .font(.system(size: 16, weight: chosenRingtone == ringtone ? .bold : .regular))
                                .foregroundColor(.white)
                            Spacer()
                            Image(systemName: chosenRingtone == ringtone ? "checkmark.circle.fill" : "circle")
                                .foregroundColor(chosenRingtone == ringtone ? QRAlarmColors.gold : QRAlarmColors.nobel)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("ringtone_option_\(ringtone.rawValue)")

                    Button {
                        onPreviewToggle(ringtone)
                    } label: {
                        Image(systemName: playingPreview == ringtone ? "stop.circle.fill" : "play.circle.fill")
                            .font(.system(size: 24))
                            .foregroundColor(QRAlarmColors.azureRadiance)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("ringtone_preview_\(ringtone.rawValue)")
                }
                .padding(.vertical, 10)
                .padding(.horizontal, QRAlarmSpace.small)
            }

            Divider().background(Color.white.opacity(0.15))

            if chosenRingtone == .customSound {
                Button {
                    onPickCustomSound()
                } label: {
                    Label(
                        hasCustomSound ? "Replace custom audio file" : "Choose custom audio file",
                        systemImage: "folder.badge.plus"
                    )
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.12)))
                }
                .accessibilityIdentifier("pick_custom_sound_button")
            }

            ToggleSettingRow(
                title: "Custom alarm volume",
                subtitle: useCustomVolume
                    ? "Alarm volume set to \(Int(volumePercentage))%"
                    : "Using system alarm volume",
                isChecked: useCustomVolume,
                onToggle: { useCustomVolume = $0 }
            )

            if useCustomVolume {
                Slider(value: $volumePercentage, in: 10...100, step: 5)
                    .tint(QRAlarmColors.gold)
                HStack {
                    Text("10%").font(.caption).foregroundColor(QRAlarmColors.nobel)
                    Spacer()
                    Text("\(Int(volumePercentage))%").font(.caption.bold()).foregroundColor(.white)
                    Spacer()
                    Text("100%").font(.caption).foregroundColor(QRAlarmColors.nobel)
                }
            }

            Button("Apply") {
                let volume = useCustomVolume ? Int(volumePercentage) : nil
                onSelect(chosenRingtone, volume)
            }
            .qrAlarmPrimaryButtonStyle()
            .padding(.top, QRAlarmSpace.medium)
            .accessibilityIdentifier("ringtone_sheet_save_button")
        }
    }
}

// MARK: - Vibration Intensity Sheet

public struct VibrationConfigSheet: View {
    public let currentIntensity: Int
    public let onPreview: (Int) -> Void
    public let onSelect: (Int) -> Void
    public let onDismiss: () -> Void

    @State private var intensity: Double

    public init(
        currentIntensity: Int,
        onPreview: @escaping (Int) -> Void,
        onSelect: @escaping (Int) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.currentIntensity = currentIntensity
        self.onPreview = onPreview
        self.onSelect = onSelect
        self.onDismiss = onDismiss
        let effective = max(10, currentIntensity)
        self._intensity = State(initialValue: Double(effective))
    }

    public var body: some View {
        SheetContainerView(title: "Vibrations", onDismiss: onDismiss) {
            Text("Intensity: \(Int(intensity))%")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, QRAlarmSpace.small)

            Slider(value: $intensity, in: 10...100, step: 10)
                .tint(QRAlarmColors.gold)
                .accessibilityIdentifier("vibration_intensity_slider")

            HStack(spacing: QRAlarmSpace.smallMedium) {
                ForEach([25, 50, 75, 100], id: \.self) { preset in
                    Button("\(preset)%") {
                        intensity = Double(preset)
                        onPreview(preset)
                    }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Int(intensity) == preset ? .black : .white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Int(intensity) == preset ? QRAlarmColors.gold : Color.white.opacity(0.14)))
                }
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, QRAlarmSpace.small)

            Button("Test vibration") {
                onPreview(Int(intensity))
            }
            .qrAlarmSecondaryButtonStyle()

            Button("Apply") {
                onSelect(Int(intensity))
            }
            .qrAlarmPrimaryButtonStyle()
            .padding(.top, QRAlarmSpace.small)
            .accessibilityIdentifier("vibration_sheet_save_button")
        }
    }
}

// MARK: - Assign Code Sheet

public struct AssignCodeSheet: View {
    @EnvironmentObject private var appEnv: AppEnvironment
    public let currentCode: Code?
    public let previouslySavedCodes: [Code]
    public let onScanOwnCode: () -> Void
    public let onPickDefaultQR: () -> Void
    public let onPickExisting: (Code) -> Void
    public let onClear: () -> Void
    public let onEditName: () -> Void
    public let onDismiss: () -> Void

    @State private var pastedCodeValue: String = ""

    public var body: some View {
        SheetContainerView(title: "Assign specific code", onDismiss: onDismiss) {
            Text("The alarm can be disabled with any code, or you can assign your own QR/Bar code or text code below:")
                .font(.system(size: 14))
                .foregroundColor(QRAlarmColors.nobel)

            if let currentCode {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(currentCode.displayName)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                        Text(currentCode.value)
                            .font(.system(size: 12))
                            .foregroundColor(QRAlarmColors.nobel)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button("Edit name") { onEditName() }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(QRAlarmColors.gold)
                }
                .padding(QRAlarmSpace.smallMedium)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.08)))
            }

            Button {
                onScanOwnCode()
            } label: {
                Label("Scan code", systemImage: "camera.viewfinder")
            }
            .qrAlarmPrimaryButtonStyle()
            .accessibilityIdentifier("assign_scan_code_button")

            Button {
                onPickDefaultQR()
            } label: {
                Label("Use default QR code (\(QRCodeGenerator.defaultCodeValue))", systemImage: "qrcode")
            }
            .qrAlarmSecondaryButtonStyle()
            .accessibilityIdentifier("assign_default_qr_button")

            // Manual text / pasted code assignment
            HStack(spacing: QRAlarmSpace.small) {
                TextField("", text: $pastedCodeValue, prompt: Text("Or enter/paste custom text code...").foregroundColor(QRAlarmColors.nobel.opacity(0.6)))
                    .font(.system(size: 14))
                    .foregroundColor(.white)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.1)))
                    .accessibilityIdentifier("assign_code_textfield")
                Button("Paste") {
                    if let str = UIPasteboard.general.string {
                        pastedCodeValue = str
                    }
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 10).fill(QRAlarmColors.butterflyBush))
                Button("Use") {
                    let trimmed = pastedCodeValue.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        onPickExisting(Code(codeId: 0, value: trimmed, name: nil))
                    }
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 10).fill(QRAlarmColors.gold.opacity(0.85)))
                .accessibilityIdentifier("assign_code_use_button")
            }

            if !previouslySavedCodes.isEmpty {
                Text("Or use already used code")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(QRAlarmColors.gold)
                    .padding(.top, QRAlarmSpace.small)

                ForEach(previouslySavedCodes, id: \.codeId) { code in
                    SelectionOptionRow(
                        title: code.displayName,
                        isSelected: currentCode?.value == code.value,
                        symbolName: "qrcode"
                    ) {
                        onPickExisting(code)
                    }
                }
            }

            if currentCode != nil {
                Button("Clear assigned code") {
                    onClear()
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(QRAlarmColors.monza)
                .frame(maxWidth: .infinity)
                .padding(.top, QRAlarmSpace.small)
                .accessibilityIdentifier("clear_assigned_code_button")
            }
        }
    }
}

// MARK: - Edit Code Name Sheet

public struct EditCodeNameSheet: View {
    public let initialName: String
    public let onConfirm: (String) -> Void
    public let onDismiss: () -> Void

    @State private var nameText: String

    public init(
        initialName: String,
        onConfirm: @escaping (String) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.initialName = initialName
        self.onConfirm = onConfirm
        self.onDismiss = onDismiss
        self._nameText = State(initialValue: initialName)
    }

    public var body: some View {
        SheetContainerView(title: "Edit code name", onDismiss: onDismiss) {
            Text("Give this code an easy-to-remember name so you can tell codes apart at a glance across your alarms.")
                .font(.system(size: 14))
                .foregroundColor(QRAlarmColors.nobel)

            TextField("", text: $nameText, prompt: Text("Enter code name...").foregroundColor(QRAlarmColors.nobel.opacity(0.6)))
                .font(.system(size: 16))
                .foregroundColor(.white)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.1)))
                .accessibilityIdentifier("edit_code_name_textfield")

            Button("Save") {
                onConfirm(nameText)
            }
            .qrAlarmPrimaryButtonStyle()
            .padding(.top, QRAlarmSpace.medium)
            .accessibilityIdentifier("edit_code_name_save_button")
        }
    }
}

// MARK: - Download QR Code Sheet (CoreImage CIQRCodeGenerator + Share / Save)

public struct DownloadQRCodeSheet: View {
    @EnvironmentObject private var appEnv: AppEnvironment
    public let codeValue: String
    public let onDismiss: () -> Void

    @State private var qrImage: UIImage?
    @State private var statusMessage: String?

    public init(codeValue: String, onDismiss: @escaping () -> Void) {
        self.codeValue = codeValue
        self.onDismiss = onDismiss
    }

    public var body: some View {
        SheetContainerView(title: "Download your QR code", onDismiss: onDismiss) {
            Text("If you don't have your own QR code to scan, you can save or print this code and place it in a place remote from your bed.")
                .font(.system(size: 14))
                .foregroundColor(QRAlarmColors.nobel)

            VStack(spacing: QRAlarmSpace.smallMedium) {
                if let qrImage {
                    Image(uiImage: qrImage)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 220, height: 220)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
                        .padding(8)
                        .accessibilityIdentifier("default_qr_image_preview")
                } else {
                    ProgressView().tint(.white).frame(width: 220, height: 220)
                }

                Text("Code value: \(codeValue)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(QRAlarmColors.nobel)
                    .multilineTextAlignment(.center)

                if let statusMessage {
                    Text(statusMessage)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(QRAlarmColors.gold)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, QRAlarmSpace.small)

            Button {
                saveQRCode()
            } label: {
                Label("Download code", systemImage: "square.and.arrow.down")
            }
            .qrAlarmPrimaryButtonStyle()
            .accessibilityIdentifier("download_qr_save_button")

            if let qrImage {
                ShareLink(
                    item: Image(uiImage: qrImage),
                    preview: SharePreview("QRAlarm Code", image: Image(uiImage: qrImage))
                ) {
                    Label("Share / Print QR code", systemImage: "printer")
                }
                .qrAlarmSecondaryButtonStyle()
                .accessibilityIdentifier("download_qr_share_button")
            }
        }
        .onAppear {
            if qrImage == nil {
                qrImage = try? appEnv.container.qrCodeGenerator.generateQRCode(from: codeValue)
            }
        }
    }

    private func saveQRCode() {
        do {
            _ = try appEnv.container.qrCodeGenerator.saveDefaultQRCode(value: codeValue)
            statusMessage = "Saved QR code!"
        } catch {
            statusMessage = "Could not save QR code."
        }
    }
}

// MARK: - Document Audio Picker (Custom Ringtone Import)

public struct DocumentAudioPicker: UIViewControllerRepresentable {
    public let onPicked: (URL) -> Void
    public let onCancelled: () -> Void

    public init(onPicked: @escaping (URL) -> Void, onCancelled: @escaping () -> Void) {
        self.onPicked = onPicked
        self.onCancelled = onCancelled
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    public func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let types: [UTType] = [.audio, .mp3, .wav, .mpeg4Audio]
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false
        return picker
    }

    public func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    public final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let parent: DocumentAudioPicker

        init(_ parent: DocumentAudioPicker) {
            self.parent = parent
        }

        public func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let url = urls.first {
                parent.onPicked(url)
            } else {
                parent.onCancelled()
            }
        }

        public func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            parent.onCancelled()
        }
    }
}

// MARK: - Advanced Alarm Settings Screen

public final class AdvancedAlarmSettingsObservable: ObservableObject {
    public let viewModel: AdvancedAlarmSettingsViewModel
    @Published public var state: AdvancedAlarmSettingsState
    private var cancellables = Set<AnyCancellable>()

    public init(viewModel: AdvancedAlarmSettingsViewModel) {
        self.viewModel = viewModel
        self.state = viewModel.state
        viewModel.uiStateBox.publisher
            .sink { [weak self] _ in
                self?.state = viewModel.state
            }
            .store(in: &cancellables)
    }
}

public struct AdvancedAlarmSettingsView: View {
    private let draftHandle: AlarmDraftHandle
    private let theme: Theme
    public let onBack: () -> Void

    @StateObject private var observable: AdvancedAlarmSettingsObservable

    public init(draftHandle: AlarmDraftHandle, theme: Theme, onBack: @escaping () -> Void) {
        self.draftHandle = draftHandle
        self.theme = theme
        self.onBack = onBack
        let vm = AdvancedAlarmSettingsViewModel(alarmDraftHandle: draftHandle)
        self._observable = StateObject(wrappedValue: AdvancedAlarmSettingsObservable(viewModel: vm))
    }

    public var body: some View {
        let vm = observable.viewModel
        let currentDraft = observable.state.draft

        ZStack {
            QRAlarmGradientBackground(theme: theme)
            VStack(spacing: 0) {
                TopBarView(title: "Advanced settings", leadingAction: onBack)

                ScrollView {
                    VStack(spacing: QRAlarmSpace.medium) {
                        VStack(spacing: 0) {
                            ChoiceSettingRow(
                                title: "Gentle wake up",
                                valueText: TimeFormatting.secondsAbbreviated(currentDraft.gentleWakeupDurationInSeconds),
                                subtitle: "Alarm volume will increase for the specified time.",
                                action: { vm.onEvent(.chooseGentleWakeUpDurationDialogVisible(isVisible: true)) }
                            )
                            .accessibilityIdentifier("advanced_gentle_wakeup_row")

                            Divider().background(Color.white.opacity(0.12))

                            ChoiceSettingRow(
                                title: "Temporary mute",
                                valueText: TimeFormatting.secondsAbbreviated(currentDraft.temporaryMuteDurationInSeconds),
                                subtitle: "Alarm will be muted for the specified time after clicking STOP when using QR/Bar code.",
                                action: { vm.onEvent(.chooseTemporaryMuteDurationDialogVisible(isVisible: true)) }
                            )
                            .accessibilityIdentifier("advanced_temp_mute_row")

                            Divider().background(Color.white.opacity(0.12))

                            ChoiceSettingRow(
                                title: "Cancellation lock",
                                valueText: TimeFormatting.minutesAbbreviated(currentDraft.cancelLockDurationInMinutes),
                                subtitle: "The alarm can't be canceled or edited without scanning the code within the selected time before it rings.",
                                action: { vm.onEvent(.chooseCancelLockDurationDialogVisible(isVisible: true)) }
                            )
                            .accessibilityIdentifier("advanced_cancel_lock_row")
                        }
                        .qrAlarmCard(theme: theme)

                        VStack(spacing: 0) {
                            ToggleSettingRow(
                                title: "Open code link",
                                subtitle: "If the code contains a valid URL the app will open it automatically upon scanning.",
                                isChecked: currentDraft.isOpenCodeLinkEnabled,
                                onToggle: { vm.onEvent(.openCodeLinkEnabledChanged(isEnabled: $0)) }
                            )
                            .accessibilityIdentifier("advanced_open_link_toggle")

                            Divider().background(Color.white.opacity(0.12))

                            ToggleSettingRow(
                                title: "Emergency task",
                                subtitle: "Emergency task for situations where you can't scan the code.",
                                isChecked: currentDraft.isEmergencyTaskEnabled,
                                onToggle: { vm.onEvent(.emergencyTaskEnabledChanged(isEnabled: $0)) }
                            )
                            .accessibilityIdentifier("advanced_emergency_toggle")
                        }
                        .qrAlarmCard(theme: theme)

                        Spacer().frame(height: 24)
                    }
                    .padding(.horizontal, QRAlarmSpace.medium)
                    .padding(.top, QRAlarmSpace.medium)
                }
            }

            if vm.state.isChooseGentleWakeUpDurationDialogVisible {
                DurationPickerOverlay(
                    title: "Gentle wake up",
                    options: AlarmConstants.availableGentleWakeUpDurationsInSeconds.map {
                        ($0, TimeFormatting.secondsAbbreviated($0))
                    },
                    onSelect: { vm.onEvent(.gentleWakeUpDurationSelected(newGentleWakeUpDurationInSeconds: $0)) },
                    onDismiss: { vm.onEvent(.chooseGentleWakeUpDurationDialogVisible(isVisible: false)) }
                )
            }

            if vm.state.isChooseTemporaryMuteDurationDialogVisible {
                DurationPickerOverlay(
                    title: "Temporary mute",
                    options: AlarmConstants.availableTemporaryMuteDurationsInSeconds.map {
                        ($0, TimeFormatting.secondsAbbreviated($0))
                    },
                    onSelect: { vm.onEvent(.temporaryMuteDurationSelected(newTemporaryMuteDurationInSeconds: $0)) },
                    onDismiss: { vm.onEvent(.chooseTemporaryMuteDurationDialogVisible(isVisible: false)) }
                )
            }

            if vm.state.isChooseCancelLockDurationDialogVisible {
                DurationPickerOverlay(
                    title: "Cancellation lock",
                    options: AlarmConstants.availableCancelLockDurationsInMinutes.map {
                        ($0, TimeFormatting.minutesAbbreviated($0))
                    },
                    onSelect: { vm.onEvent(.cancelLockDurationSelected(newCancelLockDurationInMinutes: $0)) },
                    onDismiss: { vm.onEvent(.chooseCancelLockDurationDialogVisible(isVisible: false)) }
                )
            }
        }
    }
}

public struct DurationPickerOverlay: View {
    public let title: String
    public let options: [(Int, String)]
    public let onSelect: (Int) -> Void
    public let onDismiss: () -> Void

    public var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(alignment: .leading, spacing: QRAlarmSpace.small) {
                Text(title)
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .padding(.bottom, QRAlarmSpace.xSmall)

                ForEach(options, id: \.0) { option in
                    Button {
                        onSelect(option.0)
                    } label: {
                        HStack {
                            Text(option.1)
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.white)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundColor(QRAlarmColors.nobel)
                        }
                        .padding(.vertical, 12)
                        .padding(.horizontal, QRAlarmSpace.smallMedium)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                }

                Button("Cancel", action: onDismiss)
                    .qrAlarmSecondaryButtonStyle()
                    .padding(.top, QRAlarmSpace.small)
            }
            .padding(QRAlarmSpace.mediumLarge)
            .background(RoundedRectangle(cornerRadius: 20).fill(Color(hex: 0xFF281C45)))
            .padding(.horizontal, 24)
        }
    }
}

// MARK: - Special Alarm Settings Screen

public struct SpecialAlarmSettingsView: View {
    private let theme: Theme
    public let onBack: () -> Void

    @State private var nonStopMode: Bool = true
    @State private var blockVolumeDown: Bool = true
    @State private var keepRingerOn: Bool = true
    @State private var powerOffGuard: Bool = true

    public init(theme: Theme, onBack: @escaping () -> Void) {
        self.theme = theme
        self.onBack = onBack
    }

    public var body: some View {
        ZStack {
            QRAlarmGradientBackground(theme: theme)
            VStack(spacing: 0) {
                TopBarView(title: "Special settings", leadingAction: onBack)

                ScrollView {
                    VStack(spacing: QRAlarmSpace.medium) {
                        VStack(spacing: 0) {
                            ToggleSettingRow(
                                title: "Non-stop mode",
                                subtitle: "Keep alarm screen up during snooze and between chained alarms, so that special settings keep working while you wait.",
                                isChecked: nonStopMode,
                                onToggle: { nonStopMode = $0 }
                            )
                            Divider().background(Color.white.opacity(0.12))
                            ToggleSettingRow(
                                title: "Keep ringer on",
                                subtitle: "Don't allow silent/vibration ringer modes which could disrupt the alarm sound.",
                                isChecked: keepRingerOn,
                                onToggle: { keepRingerOn = $0 }
                            )
                            Divider().background(Color.white.opacity(0.12))
                            ToggleSettingRow(
                                title: "Block volume down",
                                subtitle: "Do not let the volume of the alarm ringtone be decreased.",
                                isChecked: blockVolumeDown,
                                onToggle: { blockVolumeDown = $0 }
                            )
                            Divider().background(Color.white.opacity(0.12))
                            ToggleSettingRow(
                                title: "Power-off guard",
                                subtitle: "Prevent the power-off menu from stopping your alarm.",
                                isChecked: powerOffGuard,
                                onToggle: { powerOffGuard = $0 }
                            )
                        }
                        .qrAlarmCard(theme: theme)

                        Spacer().frame(height: 24)
                    }
                    .padding(.horizontal, QRAlarmSpace.medium)
                    .padding(.top, QRAlarmSpace.medium)
                }
            }
        }
    }
}

// MARK: - Alarms Chain Settings Screen

public struct AlarmsChainSettingsView: View {
    public let currentAlarmId: String?
    public let theme: Theme
    public let onAddNextAlarm: () -> Void
    public let onBack: () -> Void

    @State private var earlyChainDismissalEnabled: Bool = false

    public var body: some View {
        ZStack {
            QRAlarmGradientBackground(theme: theme)
            VStack(spacing: 0) {
                TopBarView(title: "Alarms chain", leadingAction: onBack)

                ScrollView {
                    VStack(alignment: .leading, spacing: QRAlarmSpace.medium) {
                        Text("Link alarms together to stay awake and active - disable each one by scanning codes in different places.")
                            .font(.system(size: 15))
                            .foregroundColor(QRAlarmColors.nobel)

                        VStack(alignment: .leading, spacing: QRAlarmSpace.xSmall) {
                            Text("This alarm")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(QRAlarmColors.gold)
                            Text(currentAlarmId ?? "Current alarm")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(.white)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .qrAlarmCard(theme: theme)

                        Button {
                            onAddNextAlarm()
                        } label: {
                            Label("+ Add next alarm in chain", systemImage: "plus.circle.fill")
                        }
                        .qrAlarmPrimaryButtonStyle()
                        .accessibilityIdentifier("chain_add_next_alarm_button")

                        VStack(spacing: 0) {
                            ToggleSettingRow(
                                title: "Early dismissal",
                                subtitle: "Allow scanning the code of the next alarm in chain before it rings. When this is off, only the emergency task can end the chain early.",
                                isChecked: earlyChainDismissalEnabled,
                                onToggle: { earlyChainDismissalEnabled = $0 }
                            )
                        }
                        .qrAlarmCard(theme: theme)

                        Spacer()
                    }
                    .padding(QRAlarmSpace.medium)
                }
            }
        }
    }
}
