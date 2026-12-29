// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import Combine
import AVFoundation
import UserNotifications
import QRAlarmCore

// MARK: - Home Screen

public struct HomeView: View {
    @EnvironmentObject private var appEnv: AppEnvironment

    @State private var viewModel: HomeViewModel?
    @State private var state = HomeScreenState()
    @State private var showMenu = false
    @State private var showAddEditAlarm = false
    @State private var editingAlarmId: Int64?
    @State private var showOptimizationGuide = false
    @State private var activeScannerAlarmId: Int64?
    @State private var activeEmergencyAlarmId: Int64?
    @State private var snackbarText: String?
    @State private var snackbarEventHash: Int?
    @State private var showSnackbarCancel = false
    @State private var cancellables = Set<AnyCancellable>()

    public init() {}

    public var body: some View {
        ZStack {
            QRAlarmGradientBackground(theme: appEnv.theme)

            VStack(spacing: 0) {
                TopBarView(
                    title: "Home",
                    leadingIcon: "line.3.horizontal",
                    leadingAction: {
                        showMenu = true
                    }
                )
                .accessibilityIdentifier("home_top_bar")

                if state.isLoading {
                    Spacer()
                    ProgressView()
                        .scaleEffect(1.5)
                        .tint(.white)
                    Spacer()
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: QRAlarmSpace.medium) {
                            // Header
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Alarms")
                                        .font(.system(size: 22, weight: .bold, design: .rounded))
                                        .foregroundColor(.white)
                                    let activeCount = state.activeAlarmWrappers.count
                                    Text(TimeFormatting.alarmsActiveLabel(activeCount))
                                        .font(.system(size: 13))
                                        .foregroundColor(QRAlarmColors.nobel)
                                }
                                Spacer()
                                Button {
                                    openNewAlarm()
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "plus")
                                        Text("Add")
                                    }
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(Capsule().fill(QRAlarmColors.butterflyBush))
                                }
                                .accessibilityIdentifier("home_add_alarm_button")
                            }
                            .padding(.top, QRAlarmSpace.small)

                            if state.activeAlarmWrappers.isEmpty && state.nonActiveAlarmWrappers.isEmpty {
                                VStack(spacing: QRAlarmSpace.smallMedium) {
                                    Image(systemName: "alarm")
                                        .font(.system(size: 40))
                                        .foregroundColor(QRAlarmColors.gold)
                                    Text("No alarms")
                                        .font(.system(size: 20, weight: .bold, design: .rounded))
                                        .foregroundColor(.white)
                                    Text("Create one using the + button above or below.")
                                        .font(.system(size: 14))
                                        .foregroundColor(QRAlarmColors.nobel)
                                        .multilineTextAlignment(.center)
                                }
                                .frame(maxWidth: .infinity)
                                .qrAlarmCard(theme: appEnv.theme, padding: QRAlarmSpace.mediumLarge)
                                .accessibilityIdentifier("home_no_alarms_card")
                            }

                            if !state.activeAlarmWrappers.isEmpty {
                                Text("Active alarms")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(.white.opacity(0.9))
                                    .padding(.top, 4)

                                ForEach(state.activeAlarmWrappers) { wrapper in
                                    AlarmCardView(
                                        wrapper: wrapper,
                                        theme: appEnv.theme,
                                        onTap: { handleEditAlarm(wrapper.alarmId) },
                                        onToggleEnabled: { enabled in
                                            handleToggleAlarm(wrapper.alarmId, enabled: enabled)
                                        },
                                        onSkipNextChanged: { skip in
                                            viewModel?.onEvent(.skipNextAlarmChanged(alarmId: wrapper.alarmId, skip: skip))
                                        },
                                        onCopy: {
                                            viewModel?.onEvent(.copyAlarm(alarmId: wrapper.alarmId))
                                        },
                                        onDelete: {
                                            viewModel?.onEvent(.tryDeleteAlarm(alarmId: wrapper.alarmId))
                                        },
                                        onEmergency: {
                                            activeEmergencyAlarmId = wrapper.alarmId
                                        }
                                    )
                                }
                            }

                            if !state.nonActiveAlarmWrappers.isEmpty {
                                Text("Non-active alarms")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(.white.opacity(0.9))
                                    .padding(.top, 4)

                                ForEach(state.nonActiveAlarmWrappers) { wrapper in
                                    AlarmCardView(
                                        wrapper: wrapper,
                                        theme: appEnv.theme,
                                        onTap: { handleEditAlarm(wrapper.alarmId) },
                                        onToggleEnabled: { enabled in
                                            handleToggleAlarm(wrapper.alarmId, enabled: enabled)
                                        },
                                        onSkipNextChanged: { skip in
                                            viewModel?.onEvent(.skipNextAlarmChanged(alarmId: wrapper.alarmId, skip: skip))
                                        },
                                        onCopy: {
                                            viewModel?.onEvent(.copyAlarm(alarmId: wrapper.alarmId))
                                        },
                                        onDelete: {
                                            viewModel?.onEvent(.tryDeleteAlarm(alarmId: wrapper.alarmId))
                                        },
                                        onEmergency: {
                                            activeEmergencyAlarmId = wrapper.alarmId
                                        }
                                    )
                                }
                            }

                            Spacer().frame(height: 72)
                        }
                        .padding(.horizontal, QRAlarmSpace.medium)
                    }
                }
            }

            // Floating + button
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Button {
                        openNewAlarm()
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 58, height: 58)
                            .background(Circle().fill(QRAlarmColors.butterflyBush))
                            .shadow(color: .black.opacity(0.4), radius: 8, y: 4)
                    }
                    .padding(.trailing, QRAlarmSpace.medium)
                    .padding(.bottom, QRAlarmSpace.medium)
                    .accessibilityIdentifier("home_fab_add")
                }
            }

            // Toast / Snackbar for upcoming alarm
            if let snackbarText {
                VStack {
                    Spacer()
                    HStack(spacing: QRAlarmSpace.smallMedium) {
                        Text(snackbarText)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.white)
                        Spacer()
                        if showSnackbarCancel, let hash = snackbarEventHash {
                            Button("Cancel") {
                                if let msg = state.upcomingAlarmMessage {
                                    viewModel?.onEvent(.alarmEnabledChangeClicked(
                                        alarmId: msg.alarmId,
                                        enabled: false,
                                        fromSnackbar: true
                                    ))
                                }
                                self.snackbarText = nil
                                viewModel?.onEvent(.upcomingAlarmMessageShown(alarmContentHash: hash))
                            }
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(QRAlarmColors.gold)
                        }
                    }
                    .padding(QRAlarmSpace.medium)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color(hex: 0xFF1E1538))
                            .shadow(color: .black.opacity(0.4), radius: 8, y: 4)
                    )
                    .padding(.horizontal, QRAlarmSpace.medium)
                    .padding(.bottom, 78)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Home Dialogs
            if state.deleteAlarmDialogState.isVisible, let alarmId = state.deleteAlarmDialogState.alarmId {
                QRAlarmDialogView(
                    title: "Delete this alarm?",
                    message: "This alarm will be permanently removed.",
                    positiveButtonText: "Delete",
                    negativeButtonText: "Cancel",
                    onPositiveClick: {
                        viewModel?.onEvent(.deleteAlarm(alarmId: alarmId))
                    },
                    onNegativeClick: {
                        viewModel?.onEvent(.hideDeleteAlarmDialog)
                    }
                )
            }

            if state.isOptimizationGuideDialogVisible {
                QRAlarmDialogView(
                    title: "Optimization guide",
                    message: "Make QRAlarm work best in your system by checking our optimization guide and sleep assured!",
                    positiveButtonText: "Optimize now!",
                    negativeButtonText: "Not now",
                    onPositiveClick: {
                        viewModel?.onEvent(.optimizationGuideDialogVisible(isVisible: false))
                        showOptimizationGuide = true
                    },
                    onNegativeClick: {
                        viewModel?.onEvent(.optimizationGuideDialogVisible(isVisible: false))
                    }
                )
            }

            if state.isAlarmMissedDialogVisible {
                QRAlarmDialogView(
                    title: "Alarm didn't ring?",
                    message: "Was the last alarm missed? If so, make sure you've thoroughly followed our Optimization guide that is supposed to make sure that QRAlarm works best in your system!",
                    positiveButtonText: "Optimize now!",
                    negativeButtonText: "Cancel",
                    onPositiveClick: {
                        viewModel?.onEvent(.alarmMissedDialogVisible(isVisible: false))
                        showOptimizationGuide = true
                    },
                    onNegativeClick: {
                        viewModel?.onEvent(.alarmMissedDialogVisible(isVisible: false))
                    }
                )
            }

            if state.permissionsDialogState.isVisible {
                QRAlarmDialogView(
                    title: "Permissions required!",
                    message: "QRAlarm needs camera and notification permissions to schedule alarms and scan codes reliably.",
                    positiveButtonText: "Grant permissions",
                    negativeButtonText: "Cancel",
                    onPositiveClick: {
                        requestMissingPermissions()
                    },
                    onNegativeClick: {
                        viewModel?.onEvent(.hideMissingPermissionsDialog)
                    }
                )
            }
        }
        .onAppear {
            setupViewModelIfNeeded()
        }
        .sheet(isPresented: $showMenu) {
            MenuView(onDismiss: { showMenu = false })
                .environmentObject(appEnv)
        }
        .fullScreenCover(isPresented: $showAddEditAlarm) {
            AddEditAlarmFlowView(alarmId: editingAlarmId ?? 0, onDismiss: {
                showAddEditAlarm = false
                editingAlarmId = nil
            })
            .environmentObject(appEnv)
        }
        .fullScreenCover(isPresented: $showOptimizationGuide) {
            OptimizationGuideView(isLaunchedFromMenu: true, onBack: {
                showOptimizationGuide = false
            })
            .environmentObject(appEnv)
        }
        .fullScreenCover(item: Binding(
            get: { activeScannerAlarmId.map { AlarmIdWrapper(id: $0) } },
            set: { if $0 == nil { activeScannerAlarmId = nil } }
        )) { wrapper in
            DisableAlarmScannerView(
                idOfAlarm: wrapper.id,
                isDisablingBeforeAlarmFired: true,
                onDismiss: { activeScannerAlarmId = nil }
            )
            .environmentObject(appEnv)
        }
        .fullScreenCover(item: Binding(
            get: { activeEmergencyAlarmId.map { AlarmIdWrapper(id: $0) } },
            set: { if $0 == nil { activeEmergencyAlarmId = nil } }
        )) { wrapper in
            EmergencyView(
                idOfAlarmToCancel: wrapper.id,
                onClose: { activeEmergencyAlarmId = nil },
                onCompleted: { activeEmergencyAlarmId = nil }
            )
            .environmentObject(appEnv)
        }
    }

    private func setupViewModelIfNeeded() {
        if viewModel == nil {
            let c = appEnv.container
            let vm = HomeViewModel(
                alarmsRepository: c.alarmsRepository,
                userDataRepository: c.userDataRepository,
                setAlarm: c.setAlarm,
                setNextAlarmSkipped: c.setNextAlarmSkipped,
                disableAlarm: c.disableAlarm,
                canManipulateAlarm: c.canManipulateAlarm,
                deleteAlarm: c.deleteAlarm,
                copyAlarm: c.copyAlarm,
                alarmSaveMarker: c.alarmSaveMarker,
                requiredPermissionsGate: c.requiredPermissionsGate,
                alarmWrapperMapper: c.alarmWrapperMapper,
                clock: c.clock
            )
            vm.onBackendEvent = { event in
                handleBackendEvent(event)
            }
            self.viewModel = vm
            self.state = vm.state
            vm.stateBox.publisher
                .sink { newState in
                    self.state = newState
                    if let upcoming = newState.upcomingAlarmMessage {
                        updateSnackbar(for: upcoming)
                    }
                }
                .store(in: &cancellables)
        } else {
            viewModel?.refreshInitialState()
            self.state = viewModel?.state ?? state
        }
    }

    private func updateSnackbar(for msg: HomeScreenState.UpcomingAlarmMessage) {
        let text = TimeFormatting.getAlarmInString(
            alarmTimeInMillis: appEnv.container.clock.millis() + Int64((msg.daysHoursAndMinutesUntilAlarm.days * 86400 + msg.daysHoursAndMinutesUntilAlarm.hours * 3600 + msg.daysHoursAndMinutesUntilAlarm.minutes * 60) * 1000),
            currentTimeInMillis: appEnv.container.clock.millis()
        )
        withAnimation {
            snackbarText = text
            showSnackbarCancel = true
            snackbarEventHash = msg.alarmContentHash
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { [weak vm = viewModel] in
            if self.snackbarEventHash == msg.alarmContentHash {
                withAnimation {
                    self.snackbarText = nil
                }
                let hash = msg.alarmContentHash
                DispatchQueue.main.async {
                    vm?.onEvent(.upcomingAlarmMessageShown(alarmContentHash: hash))
                }
            }
        }
    }

    private func handleBackendEvent(_ event: HomeScreenBackendEvent) {
        switch event {
        case .redirectToAddEditAlarm(let alarmId):
            if let alarmId {
                editingAlarmId = alarmId
            } else {
                editingAlarmId = nil
            }
            showAddEditAlarm = true

        case .canNotEditAlarm:
            withAnimation {
                snackbarText = "Cancellation lock active — use toggle button to disable"
                showSnackbarCancel = false
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                withAnimation { self.snackbarText = nil }
            }

        case .canNotDisableAlarm(let alarmId):
            activeScannerAlarmId = alarmId
        }
    }

    private func openNewAlarm() {
        editingAlarmId = nil
        showAddEditAlarm = true
    }

    private func handleEditAlarm(_ alarmId: Int64) {
        viewModel?.onEvent(.editAlarmClicked(alarmId: alarmId))
    }

    private func handleToggleAlarm(_ alarmId: Int64, enabled: Bool) {
        if enabled {
            appEnv.container.requiredPermissionsGate.evaluate(
                dialogState: PermissionsDialogState(),
                isCameraPermissionGranted: appEnv.isCameraPermissionGranted,
                isNotificationsPermissionGranted: appEnv.isNotificationsPermissionGranted,
                isCameraPermissionRequired: false
            )
            viewModel?.onEvent(.alarmEnabledChangeClicked(
                alarmId: alarmId,
                enabled: true,
                cameraPermissionStatus: appEnv.isCameraPermissionGranted,
                notificationsPermissionStatus: appEnv.isNotificationsPermissionGranted
            ))
        } else {
            // Disabling an alarm with code enabled & active cancel lock triggers code scanner.
            let target = (state.activeAlarmWrappers + state.nonActiveAlarmWrappers).first { $0.alarmId == alarmId }
            let isCodeEnabled = target?.isCodeEnabled ?? false
            let canManipulate = appEnv.container.canManipulateAlarm.invoke(alarmId: alarmId)
            if isCodeEnabled && !canManipulate {
                activeScannerAlarmId = alarmId
            } else {
                viewModel?.onEvent(.alarmEnabledChangeClicked(
                    alarmId: alarmId,
                    enabled: false,
                    cameraPermissionStatus: appEnv.isCameraPermissionGranted,
                    notificationsPermissionStatus: appEnv.isNotificationsPermissionGranted
                ))
            }
        }
    }

    private func requestMissingPermissions() {
        let group = DispatchGroup()
        group.enter()
        AVCaptureDevice.requestAccess(for: .video) { granted in
            DispatchQueue.main.async {
                appEnv.isCameraPermissionGranted = granted
                group.leave()
            }
        }
        group.enter()
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            DispatchQueue.main.async {
                appEnv.isNotificationsPermissionGranted = granted
                group.leave()
            }
        }
        group.notify(queue: .main) {
            viewModel?.onEvent(.alarmEnabledChangeClicked(
                alarmId: nil,
                enabled: true,
                cameraPermissionStatus: appEnv.isCameraPermissionGranted,
                notificationsPermissionStatus: appEnv.isNotificationsPermissionGranted
            ))
        }
    }
}

public struct AlarmIdWrapper: Identifiable {
    public let id: Int64
}

// MARK: - Alarm Card (Mirrors features/home/components/AlarmCard.kt)

public struct AlarmCardView: View {
    @EnvironmentObject private var appEnv: AppEnvironment
    public let wrapper: AlarmWrapper
    public let theme: Theme
    public let onTap: () -> Void
    public let onToggleEnabled: (Bool) -> Void
    public let onSkipNextChanged: (Bool) -> Void
    public let onCopy: () -> Void
    public let onDelete: () -> Void
    public let onEmergency: () -> Void

    public var body: some View {
        VStack(spacing: QRAlarmSpace.smallMedium) {
            HStack(alignment: .top) {
                Button(action: onTap) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(TimeFormatting.getTimeString(
                                hourOfDay: wrapper.alarmHourOfDay,
                                minute: wrapper.alarmMinute,
                                is24HourFormat: true
                            ))
                            .font(.system(size: 36, weight: .heavy, design: .rounded))
                            .foregroundColor(.white)
                            .strikethrough(wrapper.skipNextAlarmConfig.isSkippingNextAlarm, color: QRAlarmColors.gold)

                            if let label = wrapper.alarmLabel, !label.isEmpty {
                                Text(label)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(QRAlarmColors.gold)
                                    .lineLimit(1)
                            }
                        }

                        HStack(spacing: 8) {
                            Text(wrapper.alarmRepeatingScheduleWrapper.shortDescription)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(QRAlarmColors.nobel)

                            if wrapper.skipNextAlarmConfig.isSkippingNextAlarm {
                                Text("Skipping next")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(QRAlarmColors.gold)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(QRAlarmColors.gold.opacity(0.18)))
                            }

                            if wrapper.isEmergencyAvailable {
                                Button {
                                    onEmergency()
                                } label: {
                                    Text("Emergency")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(QRAlarmColors.monza))
                                }
                                .accessibilityIdentifier("alarm_emergency_\(wrapper.alarmId)")
                            }
                        }
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                Toggle("", isOn: Binding(
                    get: { wrapper.isAlarmEnabled },
                    set: { onToggleEnabled($0) }
                ))
                .labelsHidden()
                .tint(QRAlarmColors.butterflyBush)
                .accessibilityIdentifier("alarm_toggle_\(wrapper.alarmId)")
            }

            Divider().background(Color.white.opacity(0.14))

            HStack(spacing: QRAlarmSpace.smallMedium) {
                if wrapper.skipNextAlarmConfig.isSkippingSupported {
                    Button {
                        onSkipNextChanged(!wrapper.skipNextAlarmConfig.isSkippingNextAlarm)
                    } label: {
                        Label(
                            wrapper.skipNextAlarmConfig.isSkippingNextAlarm ? "Undo skip" : "Skip next",
                            systemImage: "forward.end"
                        )
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(QRAlarmColors.gold)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.08)))
                    }
                    .accessibilityIdentifier("alarm_skip_\(wrapper.alarmId)")
                }

                if wrapper.isCodeEnabled {
                    Label("QR required", systemImage: "qrcode")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(QRAlarmColors.nobel)
                }

                Spacer()

                Button(action: onCopy) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(QRAlarmColors.nobel)
                        .frame(width: 32, height: 32)
                }
                .accessibilityIdentifier("alarm_copy_\(wrapper.alarmId)")

                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(QRAlarmColors.monza)
                        .frame(width: 32, height: 32)
                }
                .accessibilityIdentifier("alarm_delete_\(wrapper.alarmId)")
            }
        }
        .qrAlarmCard(theme: theme)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("alarm_card_\(wrapper.alarmId)")
    }
}
