// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import Combine
import UIKit
import QRAlarmCore

// MARK: - Add / Edit Alarm Flow Coordinator

public struct AddEditAlarmFlowView: View {
    @EnvironmentObject private var appEnv: AppEnvironment
    public let alarmId: Int64
    public let onDismiss: () -> Void

    @State private var flowViewModel: AddEditAlarmFlowViewModel?
    @State private var editViewModel: AddEditAlarmViewModel?

    public init(alarmId: Int64, onDismiss: @escaping () -> Void) {
        self.alarmId = alarmId
        self.onDismiss = onDismiss
    }

    public var body: some View {
        ZStack {
            QRAlarmGradientBackground(theme: appEnv.theme)
            if let vm = editViewModel, let flow = flowViewModel {
                AddEditAlarmView(
                    viewModel: vm,
                    draftHandle: flow,
                    onDismiss: onDismiss
                )
                .environmentObject(appEnv)
            } else {
                VStack(spacing: QRAlarmSpace.medium) {
                    ProgressView().tint(.white)
                    Text("Loading alarm...")
                        .foregroundColor(QRAlarmColors.nobel)
                }
            }
        }
        .onAppear {
            setupIfNeeded()
        }
    }

    private func setupIfNeeded() {
        guard editViewModel == nil else { return }
        let c = appEnv.container
        let flow = AddEditAlarmFlowViewModel(
            idOfAlarmToEdit: alarmId,
            alarmRingtonePlayer: AVAudioAlarmRingtonePlayer(),
            alarmsRepository: c.alarmsRepository,
            codesRepository: c.codesRepository,
            alarmDraftMapper: c.alarmDraftMapper
        )
        let vm = AddEditAlarmViewModel(
            idOfAlarm: alarmId,
            alarmDraftHandle: flow,
            ringtonePreviewController: c.ringtonePreviewController,
            userDataRepository: c.userDataRepository,
            codesRepository: c.codesRepository,
            alarmScheduler: c.alarmScheduler,
            addOrEditAlarm: c.addOrEditAlarm,
            alarmSaveMarker: c.alarmSaveMarker,
            deleteAlarm: c.deleteAlarm,
            setAlarm: c.setAlarm,
            alarmScheduleCalculator: c.alarmScheduleCalculator,
            alarmDraftMapper: c.alarmDraftMapper,
            requiredPermissionsGate: c.requiredPermissionsGate,
            clock: c.clock
        )
        vm.onBackendEvent = { [weak vm] event in
            switch event {
            case .alarmSaved, .alarmChangesDiscarded, .alarmDeleted:
                vm?.release()
                onDismiss()
            case .alarmRingtonePreviewPlaybackError:
                break
            case .customRingtoneRetrievalFinished, .customCodeAssignmentFinished:
                break
            }
        }
        self.flowViewModel = flow
        self.editViewModel = vm
    }
}

// MARK: - Main Add / Edit Alarm Editor

public struct AddEditAlarmView: View {
    @EnvironmentObject private var appEnv: AppEnvironment
    @ObservedObject private var stateObservable: AddEditAlarmStateObservable
    private let viewModel: AddEditAlarmViewModel
    private let draftHandle: AddEditAlarmFlowViewModel
    public let onDismiss: () -> Void

    @State private var showTimePicker = false
    @State private var showDatePicker = false
    @State private var showRepeatSheet = false
    @State private var showSnoozeSheet = false
    @State private var showRingtoneSheet = false
    @State private var showVibrationSheet = false
    @State private var showAssignCodeSheet = false
    @State private var showEditCodeNameSheet = false
    @State private var showAdvancedSettings = false
    @State private var showSpecialSettings = false
    @State private var showChainSettings = false
    @State private var showDownloadCodeSheet = false
    @State private var showCustomCodeScanner = false
    @State private var showDisableScanner = false
    @State private var showAudioImporter = false
    @State private var showCameraDeniedAlert = false
    @State private var statusBanner: String?

    public init(
        viewModel: AddEditAlarmViewModel,
        draftHandle: AddEditAlarmFlowViewModel,
        onDismiss: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.draftHandle = draftHandle
        self.onDismiss = onDismiss
        self.stateObservable = AddEditAlarmStateObservable(viewModel: viewModel)
    }

    public var body: some View {
        let state = stateObservable.state
        let draft = state.draft
        let ui = state.ui

        ZStack {
            QRAlarmGradientBackground(theme: appEnv.theme)

            VStack(spacing: 0) {
                TopBarView(
                    title: ui.isEditingExistingAlarm
                        ? (draft.alarmLabel ?? "Edit alarm")
                        : "Add alarm",
                    leadingIcon: "xmark",
                    leadingAction: {
                        viewModel.onEvent(.onCancelClicked)
                    },
                    trailingIcon: "checkmark",
                    trailingAction: {
                        viewModel.onEvent(.trySaveAlarm(
                            cameraPermissionStatus: appEnv.isCameraPermissionGranted,
                            notificationsPermissionStatus: appEnv.isNotificationsPermissionGranted
                        ))
                    }
                )

                ScrollView {
                    VStack(spacing: QRAlarmSpace.medium) {
                        // Time Header Card
                        timeHeaderCard(draft: draft, ui: ui)

                        // Label Card
                        labelCard(draft: draft)

                        // Basic Settings Card
                        basicSettingsCard(draft: draft, state: state)

                        // QR Code Card
                        codeCard(draft: draft)

                        // Advanced & Special & Chain Navigation Buttons
                        VStack(spacing: 0) {
                            NavigationSettingRow(
                                title: "Advanced settings",
                                subtitle: "Gentle wake-up, temporary mute, cancellation lock, emergency task",
                                symbolName: "slider.horizontal.3",
                                identifier: "nav_advanced_settings",
                                action: { showAdvancedSettings = true }
                            )
                            Divider().background(Color.white.opacity(0.12))
                            NavigationSettingRow(
                                title: "Special settings",
                                subtitle: "Non-stop mode, block volume down, keep ringer on",
                                symbolName: "gearshape.2",
                                identifier: "nav_special_settings",
                                action: { showSpecialSettings = true }
                            )
                            Divider().background(Color.white.opacity(0.12))
                            NavigationSettingRow(
                                title: "Alarms chain",
                                subtitle: "Link alarms together across rooms",
                                symbolName: "link",
                                identifier: "nav_chain_settings",
                                action: { showChainSettings = true }
                            )
                        }
                        .qrAlarmCard(theme: appEnv.theme, padding: QRAlarmSpace.small)

                        if ui.isEditingExistingAlarm {
                            Button {
                                viewModel.onEvent(.deleteAlarmDialogVisible(isVisible: true))
                            } label: {
                                Label("Delete alarm", systemImage: "trash")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(RoundedRectangle(cornerRadius: 14).fill(QRAlarmColors.monza))
                            }
                            .accessibilityIdentifier("edit_delete_alarm_button")
                        }

                        Spacer().frame(height: 24)
                    }
                    .padding(.horizontal, QRAlarmSpace.medium)
                    .padding(.top, QRAlarmSpace.medium)
                }
            }

            if let statusBanner {
                VStack {
                    Spacer()
                    Text(statusBanner)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Color.black.opacity(0.82)))
                        .padding(.bottom, 36)
                }
            }

            // Time Picker Dialog
            if showTimePicker {
                DialerTimePickerSheet(
                    initialHour: draft.alarmHourOfDay ?? 7,
                    initialMinute: draft.alarmMinute ?? 0,
                    onConfirm: { hour, minute in
                        showTimePicker = false
                        viewModel.onEvent(.alarmTimeChanged(newAlarmHourOfDay: hour, newAlarmMinute: minute, source: .dialer))
                    },
                    onDismiss: { showTimePicker = false }
                )
            }

            // Date Picker Dialog
            if showDatePicker {
                AlarmDatePickerSheet(
                    initialDateMillis: draft.onlyOnceAlarmDateInMillis,
                    onConfirm: { millis in
                        showDatePicker = false
                        viewModel.onEvent(.alarmDateSelected(selectedDateInMillis: millis))
                    },
                    onDismiss: { showDatePicker = false }
                )
            }

            // Discard changes dialog
            if ui.isDiscardAlarmChangesDialogVisible {
                QRAlarmDialogView(
                    title: "Discard changes?",
                    message: "Any changes made to this alarm will be discarded and not saved. Are you sure you want to discard?",
                    positiveButtonText: "Discard",
                    negativeButtonText: "Cancel",
                    onPositiveClick: {
                        viewModel.onEvent(.confirmDiscardAlarmChanges)
                    },
                    onNegativeClick: {
                        viewModel.onEvent(.discardAlarmChangesDialogVisible(isVisible: false))
                    }
                )
            }

            // Delete alarm dialog
            if ui.isDeleteAlarmDialogVisible {
                QRAlarmDialogView(
                    title: "Delete this alarm?",
                    message: "This alarm will be permanently removed.",
                    positiveButtonText: "Delete",
                    negativeButtonText: "Cancel",
                    onPositiveClick: {
                        viewModel.onEvent(.deleteAlarm)
                    },
                    onNegativeClick: {
                        viewModel.onEvent(.deleteAlarmDialogVisible(isVisible: false))
                    }
                )
            }
        }
        .sheet(isPresented: $showRepeatSheet) {
            RepeatScheduleSheet(
                current: draft.alarmRepeatingScheduleWrapper,
                onSelect: { wrapper in
                    showRepeatSheet = false
                    viewModel.onEvent(.alarmRepeatingScheduleSelected(newAlarmRepeatingScheduleWrapper: wrapper))
                },
                onDismiss: { showRepeatSheet = false }
            )
        }
        .sheet(isPresented: $showSnoozeSheet) {
            SnoozeConfigSheet(
                current: draft.snoozeNumberToDurationPair,
                onSelect: { pair in
                    showSnoozeSheet = false
                    viewModel.onEvent(.alarmSnoozeConfigurationSelected(newSnoozeNumberToDurationPair: pair))
                },
                onDismiss: { showSnoozeSheet = false }
            )
        }
        .sheet(isPresented: $showRingtoneSheet) {
            RingtoneConfigSheet(
                availableRingtones: ui.availableRingtones,
                selectedRingtone: draft.ringtone,
                selectedVolumePercentage: draft.alarmVolumePercentage,
                playingPreview: state.playingRingtonePreview,
                hasCustomSound: (draft.temporaryCustomAlarmRingtoneUri ?? draft.currentCustomAlarmRingtoneUri) != nil,
                onPreviewToggle: { ringtone in
                    viewModel.onEvent(.toggleAlarmRingtonePlayback(ringtone: ringtone))
                },
                onPickCustomSound: {
                    showRingtoneSheet = false
                    showAudioImporter = true
                },
                onSelect: { ringtone, volume in
                    showRingtoneSheet = false
                    viewModel.onEvent(.alarmRingtoneConfigSelected(
                        newRingtone: ringtone,
                        newAlarmVolumePercentage: volume
                    ))
                },
                onDismiss: {
                    appEnv.container.ringtonePreviewController.stop()
                    showRingtoneSheet = false
                }
            )
        }
        .sheet(isPresented: $showVibrationSheet) {
            VibrationConfigSheet(
                currentIntensity: draft.vibrationIntensityPercentage,
                onPreview: { intensity in
                    viewModel.onEvent(.previewVibration(vibrationIntensityPercentage: intensity))
                },
                onSelect: { intensity in
                    showVibrationSheet = false
                    viewModel.onEvent(.vibrationIntensitySelected(newVibrationIntensityPercentage: intensity))
                },
                onDismiss: { showVibrationSheet = false }
            )
        }
        .sheet(isPresented: $showAssignCodeSheet) {
            AssignCodeSheet(
                currentCode: draft.temporaryAssignedCode ?? draft.currentlyAssignedCode,
                previouslySavedCodes: state.previouslySavedCodes,
                onScanOwnCode: {
                    showAssignCodeSheet = false
                    appEnv.container.userDataRepository.setTemporaryScannedCode(code: nil)
                    showCustomCodeScanner = true
                },
                onPickDefaultQR: {
                    showAssignCodeSheet = false
                    appEnv.container.userDataRepository.setTemporaryScannedCode(code: QRCodeGenerator.defaultCodeValue)
                },
                onPickExisting: { code in
                    showAssignCodeSheet = false
                    viewModel.onEvent(.codeChosenFromList(code: code))
                },
                onClear: {
                    showAssignCodeSheet = false
                    viewModel.onEvent(.clearAssignedCode)
                },
                onEditName: {
                    showAssignCodeSheet = false
                    showEditCodeNameSheet = true
                },
                onDismiss: { showAssignCodeSheet = false }
            )
        }
        .sheet(isPresented: $showEditCodeNameSheet) {
            EditCodeNameSheet(
                initialName: (draft.temporaryAssignedCode ?? draft.currentlyAssignedCode)?.name ?? "",
                onConfirm: { newName in
                    showEditCodeNameSheet = false
                    let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                    viewModel.onEvent(.codeNameEdited(newName: trimmed.isEmpty ? nil : trimmed))
                },
                onDismiss: { showEditCodeNameSheet = false }
            )
        }
        .sheet(isPresented: $showDownloadCodeSheet) {
            DownloadQRCodeSheet(
                codeValue: QRCodeGenerator.defaultCodeValue,
                onDismiss: { showDownloadCodeSheet = false }
            )
            .environmentObject(appEnv)
        }
        .fullScreenCover(isPresented: $showAdvancedSettings) {
            AdvancedAlarmSettingsView(
                draftHandle: draftHandle,
                theme: appEnv.theme,
                onBack: { showAdvancedSettings = false }
            )
        }
        .fullScreenCover(isPresented: $showSpecialSettings) {
            SpecialAlarmSettingsView(
                theme: appEnv.theme,
                onBack: { showSpecialSettings = false }
            )
        }
        .fullScreenCover(isPresented: $showChainSettings) {
            AlarmsChainSettingsView(
                currentAlarmId: draftHandle.draft.alarmLabel,
                theme: appEnv.theme,
                onAddNextAlarm: {
                    showChainSettings = false
                    onDismiss()
                },
                onBack: { showChainSettings = false }
            )
        }
        .fullScreenCover(isPresented: $showCustomCodeScanner) {
            CustomCodeScannerView(
                shouldScanForDefaultCode: false,
                onScanned: { scannedValue in
                    showCustomCodeScanner = false
                    appEnv.container.userDataRepository.setTemporaryScannedCode(code: scannedValue)
                    showStatusBanner("Code assigned!")
                },
                onDismiss: { showCustomCodeScanner = false }
            )
            .environmentObject(appEnv)
        }
        .fullScreenCover(isPresented: $showDisableScanner) {
            DisableAlarmScannerView(
                idOfAlarm: draftHandle.draft.alarmHourOfDay.map { Int64($0) } ?? 0,
                isDisablingBeforeAlarmFired: true,
                onDismiss: { showDisableScanner = false }
            )
            .environmentObject(appEnv)
        }
        .sheet(isPresented: $showAudioImporter) {
            DocumentAudioPicker(
                onPicked: { url in
                    showAudioImporter = false
                    viewModel.onEvent(.customRingtoneUriRetrieved(customRingtoneUri: url.absoluteString))
                    showStatusBanner("Your custom ringtone has been successfully uploaded!")
                },
                onCancelled: {
                    showAudioImporter = false
                    viewModel.onEvent(.customRingtoneUriRetrieved(customRingtoneUri: nil))
                }
            )
        }
        .onChange(of: ui.isCameraPermissionDeniedDialogVisible) { visible in
            showCameraDeniedAlert = visible
        }
    }

    private func showStatusBanner(_ text: String) {
        withAnimation {
            statusBanner = text
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            withAnimation { statusBanner = nil }
        }
    }

    // MARK: - Time Header

    private func timeHeaderCard(draft: AlarmDraft, ui: AddEditAlarmUiState) -> some View {
        let hour = draft.alarmHourOfDay ?? 7
        let minute = draft.alarmMinute ?? 0
        let isOnlyOnce = draft.alarmRepeatingScheduleWrapper.alarmRepeatingMode == .onlyOnce

        return VStack(spacing: QRAlarmSpace.smallMedium) {
            Button {
                showTimePicker = true
            } label: {
                Text(TimeFormatting.getTimeString(hourOfDay: hour, minute: minute, is24HourFormat: true))
                    .font(.system(size: 62, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
            }
            .accessibilityIdentifier("alarm_time_button")

            if let countdown = ui.daysHoursAndMinutesUntilAlarm {
                Text("Alarm in: \(TimeFormatting.formatCountdown(days: countdown.days, hours: countdown.hours, minutes: countdown.minutes))")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(QRAlarmColors.gold)
                    .accessibilityIdentifier("alarm_countdown_label")
            }

            if isOnlyOnce {
                Button {
                    showDatePicker = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "calendar")
                        Text(TimeFormatting.dateStringFromMillis(draft.onlyOnceAlarmDateInMillis))
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.white.opacity(0.12)))
                }
                .accessibilityIdentifier("alarm_date_button")
            }
        }
        .frame(maxWidth: .infinity)
        .qrAlarmCard(theme: appEnv.theme, padding: QRAlarmSpace.mediumLarge)
    }

    // MARK: - Label Card

    private func labelCard(draft: AlarmDraft) -> some View {
        VStack(alignment: .leading, spacing: QRAlarmSpace.small) {
            Text("Alarm label")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(QRAlarmColors.nobel)
            TextField("", text: Binding(
                get: { draft.alarmLabel ?? "" },
                set: { viewModel.onEvent(.alarmLabelChanged(newAlarmLabel: $0)) }
            ), prompt: Text("Enter your alarm label...").foregroundColor(QRAlarmColors.nobel.opacity(0.6)))
            .font(.system(size: 16, weight: .medium))
            .foregroundColor(.white)
            .accessibilityIdentifier("alarm_label_textfield")
        }
        .qrAlarmCard(theme: appEnv.theme)
    }

    // MARK: - Basic Settings Card

    private func basicSettingsCard(draft: AlarmDraft, state: AddEditAlarmState) -> some View {
        let vibrEnabled = areVibrationsEnabled(intensityPercentage: draft.vibrationIntensityPercentage)

        return VStack(spacing: 0) {
            ChoiceSettingRow(
                title: "Repeating",
                valueText: draft.alarmRepeatingScheduleWrapper.shortDescription,
                action: { showRepeatSheet = true }
            )
            .accessibilityIdentifier("setting_repeating")

            Divider().background(Color.white.opacity(0.12))

            ChoiceSettingRow(
                title: "Snooze",
                valueText: draft.snoozeNumberToDurationPair.numberOfSnoozes == 0
                    ? "No snoozes"
                    : "\(draft.snoozeNumberToDurationPair.numberOfSnoozes) × \(draft.snoozeNumberToDurationPair.durationInMinutes) min",
                action: { showSnoozeSheet = true }
            )
            .accessibilityIdentifier("setting_snooze")

            Divider().background(Color.white.opacity(0.12))

            ChoiceSettingRow(
                title: "Ringtone",
                valueText: ringtoneSummaryText(draft: draft, playing: state.playingRingtonePreview),
                action: { showRingtoneSheet = true }
            )
            .accessibilityIdentifier("setting_ringtone")

            Divider().background(Color.white.opacity(0.12))

            ToggleSettingRow(
                title: "Vibrations",
                subtitle: vibrEnabled ? "Intensity: \(draft.vibrationIntensityPercentage)%" : "Disabled",
                isChecked: vibrEnabled,
                onToggle: { enabled in
                    viewModel.onEvent(.vibrationsEnabledChanged(areEnabled: enabled))
                }
            )
            .accessibilityIdentifier("setting_vibrations_toggle")

            if vibrEnabled {
                Button {
                    showVibrationSheet = true
                } label: {
                    HStack {
                        Text("Pattern intensity")
                            .font(.system(size: 14))
                            .foregroundColor(QRAlarmColors.nobel)
                        Spacer()
                        Text("\(draft.vibrationIntensityPercentage)%")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(QRAlarmColors.gold)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(QRAlarmColors.nobel)
                    }
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("setting_vibration_intensity")
            }
        }
        .qrAlarmCard(theme: appEnv.theme)
    }

    private func ringtoneSummaryText(draft: AlarmDraft, playing: Alarm.Ringtone?) -> String {
        let base = draft.ringtone.displayTitle
        if playing == draft.ringtone {
            return "\(base) (playing)"
        }
        if let vol = draft.alarmVolumePercentage {
            return "\(base) · \(vol)%"
        }
        return base
    }

    // MARK: - Code Assignment Card

    private func codeCard(draft: AlarmDraft) -> some View {
        let activeCode = draft.temporaryAssignedCode ?? draft.currentlyAssignedCode

        return VStack(alignment: .leading, spacing: QRAlarmSpace.smallMedium) {
            ToggleSettingRow(
                title: "Use QR/Bar code",
                subtitle: "Alarm can only be disabled by scanning a code",
                isChecked: draft.isCodeEnabled,
                onToggle: { enabled in
                    viewModel.onEvent(.codeEnabledChanged(isEnabled: enabled))
                }
            )
            .accessibilityIdentifier("setting_use_code_toggle")

            if draft.isCodeEnabled {
                Divider().background(Color.white.opacity(0.12))

                HStack(spacing: QRAlarmSpace.smallMedium) {
                    Image(systemName: "qrcode")
                        .font(.system(size: 22))
                        .foregroundColor(QRAlarmColors.gold)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(activeCode?.displayName ?? "Any code")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        if let code = activeCode, let name = code.name, !name.isEmpty {
                            Text(code.value)
                                .font(.system(size: 12))
                                .foregroundColor(QRAlarmColors.nobel)
                                .lineLimit(1)
                        } else {
                            Text("Scan any QR or barcode to disable")
                                .font(.system(size: 12))
                                .foregroundColor(QRAlarmColors.nobel)
                        }
                    }
                    Spacer()
                    Button("Change") {
                        showAssignCodeSheet = true
                    }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(QRAlarmColors.butterflyBush))
                    .accessibilityIdentifier("assign_code_button")
                }

                Button {
                    showDownloadCodeSheet = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "qrcode.viewfinder")
                        Text("Don't have a code? Download your QR code")
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(QRAlarmColors.azureRadiance)
                }
                .accessibilityIdentifier("download_qr_code_link")
            }
        }
        .qrAlarmCard(theme: appEnv.theme)
    }
}

public final class AddEditAlarmStateObservable: ObservableObject {
    public let viewModel: AddEditAlarmViewModel
    @Published public var state: AddEditAlarmState
    private var cancellable: AnyCancellable?

    public init(viewModel: AddEditAlarmViewModel) {
        self.viewModel = viewModel
        self.state = viewModel.state
        self.cancellable = viewModel.stateBox.publisher.sink { [weak self] newState in
            self?.state = newState
        }
    }
}

// MARK: - Dialer Time Picker Sheet

public struct DialerTimePickerSheet: View {
    public let initialHour: Int
    public let initialMinute: Int
    public let onConfirm: (Int, Int) -> Void
    public let onDismiss: () -> Void

    @State private var hour: Int
    @State private var minute: Int

    public init(
        initialHour: Int,
        initialMinute: Int,
        onConfirm: @escaping (Int, Int) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.initialHour = initialHour
        self.initialMinute = initialMinute
        self.onConfirm = onConfirm
        self.onDismiss = onDismiss
        self._hour = State(initialValue: initialHour)
        self._minute = State(initialValue: initialMinute)
    }

    public var body: some View {
        ZStack {
            Color.black.opacity(0.65).ignoresSafeArea()
            VStack(spacing: QRAlarmSpace.medium) {
                Text("Select time")
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundColor(.white)

                HStack(spacing: 0) {
                    Picker("Hour", selection: $hour) {
                        ForEach(0..<24, id: \.self) { h in
                            Text(String(format: "%02d", h)).tag(h)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(width: 80, height: 160)
                    .clipped()

                    Text(":")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundColor(.white)

                    Picker("Minute", selection: $minute) {
                        ForEach(0..<60, id: \.self) { m in
                            Text(String(format: "%02d", m)).tag(m)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(width: 80, height: 160)
                    .clipped()
                }
                .colorScheme(.dark)
                .accessibilityIdentifier("alarm_time_picker_wheels")

                HStack(spacing: QRAlarmSpace.smallMedium) {
                    Button("Cancel", action: onDismiss)
                        .qrAlarmSecondaryButtonStyle()
                    Button("OK") {
                        onConfirm(hour, minute)
                    }
                    .qrAlarmPrimaryButtonStyle()
                    .accessibilityIdentifier("time_picker_ok_button")
                }
            }
            .padding(QRAlarmSpace.mediumLarge)
            .background(RoundedRectangle(cornerRadius: 22).fill(Color(hex: 0xFF281C45)))
            .padding(.horizontal, 20)
        }
    }
}

// MARK: - Alarm Date Picker Sheet

public struct AlarmDatePickerSheet: View {
    public let initialDateMillis: Int64
    public let onConfirm: (Int64) -> Void
    public let onDismiss: () -> Void

    @State private var selectedDate: Date

    public init(
        initialDateMillis: Int64,
        onConfirm: @escaping (Int64) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.initialDateMillis = initialDateMillis
        self.onConfirm = onConfirm
        self.onDismiss = onDismiss
        let base = initialDateMillis > 0 ? Date(epochMillis: initialDateMillis) : Date()
        self._selectedDate = State(initialValue: base)
    }

    public var body: some View {
        ZStack {
            Color.black.opacity(0.65).ignoresSafeArea()
            VStack(spacing: QRAlarmSpace.medium) {
                Text("Alarm date")
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundColor(.white)

                DatePicker("", selection: $selectedDate, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .colorScheme(.dark)
                    .tint(QRAlarmColors.gold)

                HStack(spacing: QRAlarmSpace.smallMedium) {
                    Button("Cancel", action: onDismiss)
                        .qrAlarmSecondaryButtonStyle()
                    Button("OK") {
                        onConfirm(selectedDate.epochMillis)
                    }
                    .qrAlarmPrimaryButtonStyle()
                    .accessibilityIdentifier("date_picker_ok_button")
                }
            }
            .padding(QRAlarmSpace.mediumLarge)
            .background(RoundedRectangle(cornerRadius: 22).fill(Color(hex: 0xFF281C45)))
            .padding(.horizontal, 20)
        }
    }
}

// MARK: - Repeat Schedule Sheet

public struct RepeatScheduleSheet: View {
    public let current: AlarmRepeatingScheduleWrapper
    public let onSelect: (AlarmRepeatingScheduleWrapper) -> Void
    public let onDismiss: () -> Void

    @State private var selectedMode: AlarmRepeatingScheduleWrapper.AlarmRepeatingMode
    @State private var selectedDays: Set<DayOfWeek>

    public init(
        current: AlarmRepeatingScheduleWrapper,
        onSelect: @escaping (AlarmRepeatingScheduleWrapper) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.current = current
        self.onSelect = onSelect
        self.onDismiss = onDismiss
        self._selectedMode = State(initialValue: current.alarmRepeatingMode)
        self._selectedDays = State(initialValue: Set(current.alarmDaysOfWeek))
    }

    public var body: some View {
        SheetContainerView(title: "Repeating", onDismiss: onDismiss) {
            SelectionOptionRow(title: "Only once", isSelected: selectedMode == .onlyOnce, symbolName: "1.circle", identifier: "repeat_option_only_once") {
                selectedMode = .onlyOnce
            }
            SelectionOptionRow(title: "Mon - Fri", isSelected: selectedMode == .monFri, symbolName: "briefcase", identifier: "repeat_option_mon_fri") {
                selectedMode = .monFri
            }
            SelectionOptionRow(title: "Sat, Sun", isSelected: selectedMode == .satSun, symbolName: "sun.max", identifier: "repeat_option_sat_sun") {
                selectedMode = .satSun
            }
            SelectionOptionRow(title: "Everyday", isSelected: selectedMode == .everyday, symbolName: "calendar", identifier: "repeat_option_everyday") {
                selectedMode = .everyday
            }
            SelectionOptionRow(title: "Custom", isSelected: selectedMode == .custom, symbolName: "slider.horizontal.3", identifier: "repeat_option_custom") {
                selectedMode = .custom
            }

            if selectedMode == .custom {
                VStack(alignment: .leading, spacing: QRAlarmSpace.small) {
                    Text("Select days")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(QRAlarmColors.nobel)
                    HStack(spacing: 6) {
                        ForEach(DayOfWeek.allCases, id: \.self) { day in
                            let active = selectedDays.contains(day)
                            Button {
                                if active { selectedDays.remove(day) } else { selectedDays.insert(day) }
                            } label: {
                                Text(day.singleLetter)
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundColor(active ? .black : .white)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 38)
                                    .background(
                                        Circle().fill(active ? QRAlarmColors.gold : Color.white.opacity(0.12))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, QRAlarmSpace.small)
                .padding(.top, QRAlarmSpace.small)
            }

            Button("Save") {
                let orderedDays = DayOfWeek.allCases.filter { selectedDays.contains($0) }
                let effectiveMode: AlarmRepeatingScheduleWrapper.AlarmRepeatingMode =
                    (selectedMode == .custom && orderedDays.isEmpty) ? .onlyOnce : selectedMode
                onSelect(AlarmRepeatingScheduleWrapper(
                    alarmRepeatingMode: effectiveMode,
                    alarmDaysOfWeek: orderedDays
                ))
            }
            .qrAlarmPrimaryButtonStyle()
            .padding(.top, QRAlarmSpace.medium)
            .accessibilityIdentifier("repeat_sheet_save_button")
        }
    }
}

// MARK: - Snooze Configuration Sheet

public struct SnoozeConfigSheet: View {
    public let current: AlarmDraft.SnoozePair
    public let onSelect: (AlarmDraft.SnoozePair) -> Void
    public let onDismiss: () -> Void

    @State private var numberOfSnoozes: Int
    @State private var durationMinutes: Int

    public init(
        current: AlarmDraft.SnoozePair,
        onSelect: @escaping (AlarmDraft.SnoozePair) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.current = current
        self.onSelect = onSelect
        self.onDismiss = onDismiss
        self._numberOfSnoozes = State(initialValue: current.numberOfSnoozes)
        self._durationMinutes = State(initialValue: current.durationInMinutes)
    }

    public var body: some View {
        SheetContainerView(title: "Snooze", onDismiss: onDismiss) {
            Text("Number of snoozes:")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(QRAlarmColors.gold)

            HStack(spacing: QRAlarmSpace.small) {
                ForEach(AlarmConstants.availableSnoozeNumbers, id: \.self) { count in
                    let selected = numberOfSnoozes == count
                    Button {
                        numberOfSnoozes = count
                    } label: {
                        Text(count == 0 ? "None" : "\(count)")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(selected ? .black : .white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(selected ? QRAlarmColors.gold : Color.white.opacity(0.12))
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("snooze_count_option_\(count)")
                }
            }

            if numberOfSnoozes > 0 {
                Text("Snooze duration:")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(QRAlarmColors.gold)
                    .padding(.top, QRAlarmSpace.small)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(AlarmConstants.availableSnoozeDurationsInMinutes, id: \.self) { mins in
                        let selected = durationMinutes == mins
                        Button {
                            durationMinutes = mins
                        } label: {
                            Text("\(mins) min")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(selected ? .black : .white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(selected ? QRAlarmColors.gold : Color.white.opacity(0.12))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Button("Save") {
                onSelect(AlarmDraft.SnoozePair(
                    numberOfSnoozes: numberOfSnoozes,
                    durationInMinutes: durationMinutes
                ))
            }
            .qrAlarmPrimaryButtonStyle()
            .padding(.top, QRAlarmSpace.medium)
            .accessibilityIdentifier("snooze_sheet_save_button")
        }
    }
}
