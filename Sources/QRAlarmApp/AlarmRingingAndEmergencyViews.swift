// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import Combine
import AVFoundation
import QRAlarmCore

// MARK: - Alarm Ringing Screen (Full-Screen Alarm Activity Equivalent)

public struct AlarmRingingView: View {
    @EnvironmentObject private var appEnv: AppEnvironment
    public let idOfAlarm: Int64
    public let isTransient: Bool
    public let onStopAlarm: () -> Void
    public let onRequestCodeScan: () -> Void
    public let onSnoozeAlarm: () -> Void
    public let onEmergencyClicked: () -> Void

    @State private var viewModel: AlarmViewModel?
    @State private var state = AlarmScreenState()
    @State private var ringingSession: RingingSession?
    @State private var cancellables = Set<AnyCancellable>()
    @State private var timeTick: Timer?

    public init(
        idOfAlarm: Int64,
        isTransient: Bool = false,
        onStopAlarm: @escaping () -> Void,
        onRequestCodeScan: @escaping () -> Void,
        onSnoozeAlarm: @escaping () -> Void,
        onEmergencyClicked: @escaping () -> Void
    ) {
        self.idOfAlarm = idOfAlarm
        self.isTransient = isTransient
        self.onStopAlarm = onStopAlarm
        self.onRequestCodeScan = onRequestCodeScan
        self.onSnoozeAlarm = onSnoozeAlarm
        self.onEmergencyClicked = onEmergencyClicked
    }

    public var body: some View {
        ZStack {
            QRAlarmGradientBackground(theme: .default)

            VStack(spacing: QRAlarmSpace.mediumLarge) {
                Spacer()

                if let codeName = state.codeName, !codeName.isEmpty {
                    CodeNameChipView(codeName: codeName)
                }

                if let alarmLabel = state.alarmLabel, !alarmLabel.isEmpty {
                    Text(alarmLabel)
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, QRAlarmSpace.medium)
                }

                Text(TimeFormatting.getTimeString(
                    timeInMillis: state.timeToShow,
                    is24HourFormat: true,
                    timeZone: appEnv.container.clock.timeZone
                ))
                .font(.system(size: 68, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
                .minimumScaleFactor(0.6)
                .lineLimit(1)

                Spacer()

                Button {
                    handleStopButton()
                } label: {
                    Text("STOP")
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                        .padding(.vertical, QRAlarmSpace.mediumLarge)
                        .frame(maxWidth: 260)
                        .background(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .fill(QRAlarmColors.monza)
                        )
                }
                .disabled(!state.isInteractionEnabled)
                .opacity(state.isInteractionEnabled ? 1.0 : 0.55)
                .accessibilityIdentifier("alarm_ringing_stop_button")

                if state.isSnoozeAvailable {
                    Button {
                        viewModel?.onEvent(.snoozeAlarmClicked)
                    } label: {
                        Text("SNOOZE")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .padding(.vertical, 12)
                            .padding(.horizontal, 28)
                    }
                    .disabled(!state.isInteractionEnabled)
                    .accessibilityIdentifier("alarm_ringing_snooze_button")
                }

                Spacer().frame(height: 48)
            }

            if state.isEmergencyAvailable {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button {
                            onEmergencyClicked()
                        } label: {
                            Label("Emergency", systemImage: "exclamationmark.shield.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(QRAlarmColors.monza.opacity(0.85)))
                        }
                        .disabled(!state.isInteractionEnabled)
                        .padding(QRAlarmSpace.medium)
                        .accessibilityIdentifier("alarm_ringing_emergency_button")
                    }
                }
            }

            if state.permissionsDialogState.isVisible {
                QRAlarmDialogView(
                    title: "Camera permission required",
                    message: "Camera permission is required for scanning codes. In order to grant the permission go to settings and grant the camera permission manually.",
                    positiveButtonText: "Settings",
                    negativeButtonText: "Cancel",
                    onPositiveClick: {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    },
                    onNegativeClick: {
                        viewModel?.onEvent(.hideMissingPermissionsDialog)
                    }
                )
            }
        }
        .onAppear {
            setupIfNeeded()
        }
        .onDisappear {
            timeTick?.invalidate()
            timeTick = nil
            ringingSession?.stop()
            ringingSession = nil
            if appEnv.isUITestMode {
                // Avoid keeping audio active in simulator UI tests.
                appEnv.container.alarmRingingState.onRingingStopped()
            }
        }
    }

    private func setupIfNeeded() {
        guard viewModel == nil else { return }
        let c = appEnv.container
        let vm = AlarmViewModel(
            idOfAlarm: idOfAlarm,
            isTransient: isTransient,
            alarmsRepository: c.alarmsRepository,
            snoozeAlarm: c.snoozeAlarm,
            dismissAlarm: c.dismissAlarm,
            alarmMuter: c.alarmMuteController,
            clock: c.clock
        )
        vm.onBackendEvent = { event in
            switch event {
            case .stopAlarm:
                stopRingingSession()
                onStopAlarm()
            case .requestCodeScanToStopAlarm:
                onRequestCodeScan()
            case .snoozeAlarm:
                stopRingingSession()
                onSnoozeAlarm()
            }
        }
        self.viewModel = vm
        self.state = vm.state
        vm.stateBox.publisher
            .sink { newState in
                self.state = newState
                if newState.isAlarmSnoozed && self.isTransient {
                    onSnoozeAlarm()
                }
            }
            .store(in: &cancellables)

        if let alarm = c.alarmsRepository.getAlarm(alarmId: idOfAlarm) {
            c.alarmRingingState.onRingingStarted()
            if !appEnv.isUITestMode {
                let session = c.ringingSessionFactory.create(alarm: alarm)
                self.ringingSession = session
                session.start()
            }
        }

        timeTick?.invalidate()
        timeTick = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            vm.onEvent(.updateCurrentTime)
        }
    }

    private func handleStopButton() {
        viewModel?.onEvent(.tryStopAlarm(cameraPermissionStatus: appEnv.isCameraPermissionGranted))
    }

    private func stopRingingSession() {
        ringingSession?.stop()
        ringingSession = nil
        appEnv.container.alarmRingingState.onRingingStopped()
    }
}

// MARK: - Disable Alarm Scanner View (AVCaptureSession + Simulator Mock)

public struct DisableAlarmScannerView: View {
    @EnvironmentObject private var appEnv: AppEnvironment
    public let idOfAlarm: Int64
    public let isDisablingBeforeAlarmFired: Bool
    public let onDismiss: () -> Void

    @State private var viewModel: DisableAlarmScannerViewModel?
    @State private var state = DisableAlarmScannerScreenState()

    public init(
        idOfAlarm: Int64,
        isDisablingBeforeAlarmFired: Bool,
        onDismiss: @escaping () -> Void
    ) {
        self.idOfAlarm = idOfAlarm
        self.isDisablingBeforeAlarmFired = isDisablingBeforeAlarmFired
        self.onDismiss = onDismiss
    }

    public var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            // Live camera preview placeholder background for non-simulator
            #if !targetEnvironment(simulator)
            CameraPreviewRepresentable(session: viewModel?.codeScannerSession ?? AVCaptureSession())
                .ignoresSafeArea()
            #else
            LinearGradient(
                colors: [Color(hex: 0xFF141028), Color.black],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            #endif

            ScanOverlayView(
                isFlashEnabled: state.isFlashEnabled,
                onToggleFlash: {
                    viewModel?.onEvent(.toggleFlash)
                },
                onSimulateScan: {
                    let code = appEnv.simulatedScanCode ?? "QRAlarm-Default-Code"
                    viewModel?.onEvent(.analyzeFrame(code: code, hasStrongErrorCorrection: true))
                }
            )

            VStack {
                HStack {
                    Button {
                        viewModel?.stopCamera()
                        onDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(Color.black.opacity(0.55)))
                    }
                    .padding(.leading, QRAlarmSpace.medium)
                    .accessibilityIdentifier("scanner_close_button")
                    Spacer()
                }
                .padding(.top, QRAlarmSpace.small)

                Spacer()

                VStack(spacing: QRAlarmSpace.small) {
                    if let codeName = state.codeName, !codeName.isEmpty {
                        CodeNameChipView(codeName: codeName)
                    }
                    Text("Scan code to disable alarm")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                }
                .padding(.bottom, 120)
            }

            if state.shouldShowIncorrectCodeWarning {
                VStack {
                    Text("Incorrect code scanned!")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(QRAlarmColors.monza))
                        .padding(.top, 76)
                        .accessibilityIdentifier("scanner_incorrect_code_banner")
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .onAppear {
            setupIfNeeded()
        }
        .onDisappear {
            viewModel?.stopCamera()
        }
    }

    private func setupIfNeeded() {
        guard viewModel == nil else { return }
        let camera: CodeScannerCamera
        if let simulatedCode = appEnv.simulatedScanCode, appEnv.isUITestMode {
            camera = SimulatedCodeScannerCamera(framesToEmit: [(simulatedCode, true)])
        } else {
            camera = appEnv.scannerCameraFactory()
        }
        let vm = DisableAlarmScannerViewModel(
            idOfAlarm: idOfAlarm,
            isDisablingBeforeAlarmFired: isDisablingBeforeAlarmFired,
            alarmsRepository: appEnv.container.alarmsRepository,
            dismissAlarm: appEnv.container.dismissAlarm,
            codeScannerCamera: camera
        )
        vm.onBackendEvent = { event in
            switch event {
            case .cameraInitializationError:
                break
            case .correctCodeScanned(let uriToOpen):
                if let uriString = uriToOpen, let url = URL(string: uriString), url.scheme?.hasPrefix("http") == true {
                    UIApplication.shared.open(url)
                }
                onDismiss()
            }
        }
        self.viewModel = vm
        self.state = vm.state
        vm.stateBox.publisher
            .sink { newState in
                self.state = newState
            }
            .store(in: &cancellables)
        vm.onEvent(.initializeCamera)
    }

    @State private var cancellables = Set<AnyCancellable>()
}

// MARK: - Custom Code Scanner View (Assign Code / Set Default Code)

public struct CustomCodeScannerView: View {
    @EnvironmentObject private var appEnv: AppEnvironment
    public let shouldScanForDefaultCode: Bool
    public let onScanned: (String) -> Void
    public let onDismiss: () -> Void

    @State private var viewModel: CustomCodeScannerViewModel?
    @State private var state = CustomCodeScannerScreenState()
    @State private var cancellables = Set<AnyCancellable>()
    @State private var manualCodeText: String = ""

    public init(
        shouldScanForDefaultCode: Bool,
        onScanned: @escaping (String) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.shouldScanForDefaultCode = shouldScanForDefaultCode
        self.onScanned = onScanned
        self.onDismiss = onDismiss
    }

    public var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            #if !targetEnvironment(simulator)
            CameraPreviewRepresentable(session: viewModel?.codeScannerSession ?? AVCaptureSession()).ignoresSafeArea()
            #else
            LinearGradient(colors: [Color(hex: 0xFF141028), .black], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            #endif

            ScanOverlayView(
                isFlashEnabled: state.isFlashEnabled,
                onToggleFlash: { viewModel?.onEvent(.toggleFlash) },
                onSimulateScan: {
                    let code = appEnv.simulatedScanCode ?? "QRAlarm-Default-Code"
                    viewModel?.onEvent(.analyzeFrame(code: code, hasStrongErrorCorrection: true))
                }
            )

            VStack {
                HStack {
                    Button {
                        viewModel?.stopCamera()
                        onDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(Color.black.opacity(0.55)))
                    }
                    .padding(.leading, QRAlarmSpace.medium)
                    .accessibilityIdentifier("scanner_close_button")
                    Spacer()
                }
                .padding(.top, QRAlarmSpace.small)

                Spacer()

                VStack(spacing: QRAlarmSpace.small) {
                    Text(shouldScanForDefaultCode ? "Scan default alarm code" : "Scan your own code")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundColor(.white)

                    HStack(spacing: QRAlarmSpace.small) {
                        TextField("", text: $manualCodeText, prompt: Text("Or type code...").foregroundColor(.white.opacity(0.6)))
                            .font(.system(size: 14))
                            .foregroundColor(.white)
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.65)))
                            .accessibilityIdentifier("manual_scan_code_textfield")
                        Button("Use") {
                            let trimmed = manualCodeText.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !trimmed.isEmpty {
                                viewModel?.onEvent(.analyzeFrame(code: trimmed, hasStrongErrorCorrection: true))
                            }
                        }
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(QRAlarmColors.butterflyBush))
                        .accessibilityIdentifier("manual_scan_use_button")
                    }
                    .padding(.horizontal, 32)
                }
                .padding(.bottom, 40)
            }
        }
        .onAppear {
            setupIfNeeded()
        }
        .onDisappear {
            viewModel?.stopCamera()
        }
    }

    private func setupIfNeeded() {
        guard viewModel == nil else { return }
        let camera: CodeScannerCamera
        if let simulatedCode = appEnv.simulatedScanCode, appEnv.isUITestMode {
            camera = SimulatedCodeScannerCamera(framesToEmit: [(simulatedCode, true)])
        } else {
            camera = appEnv.scannerCameraFactory()
        }
        let vm = CustomCodeScannerViewModel(
            shouldScanForDefaultCode: shouldScanForDefaultCode,
            userDataRepository: appEnv.container.userDataRepository,
            codesRepository: appEnv.container.codesRepository,
            codeScannerCamera: camera
        )
        vm.onBackendEvent = { event in
            switch event {
            case .customCodeSaved:
                let saved = appEnv.container.userDataRepository.temporaryScannedCode
                    ?? appEnv.container.codesRepository.getDefaultAlarmCode()?.value
                    ?? QRCodeGenerator.defaultCodeValue
                onScanned(saved)
            case .cameraInitializationError:
                break
            }
        }
        self.viewModel = vm
        self.state = vm.state
        vm.stateBox.publisher
            .sink { newState in
                self.state = newState
            }
            .store(in: &cancellables)
        vm.onEvent(.initializeCamera)
    }
}

// MARK: - Emergency Task Screen

public struct EmergencyView: View {
    @EnvironmentObject private var appEnv: AppEnvironment
    public let idOfAlarmToCancel: Int64
    public let onClose: () -> Void
    public let onCompleted: () -> Void

    @State private var viewModel: EmergencyViewModel?
    @State private var state = EmergencyScreenState()
    @State private var cancellables = Set<AnyCancellable>()

    public init(
        idOfAlarmToCancel: Int64,
        onClose: @escaping () -> Void,
        onCompleted: @escaping () -> Void
    ) {
        self.idOfAlarmToCancel = idOfAlarmToCancel
        self.onClose = onClose
        self.onCompleted = onCompleted
    }

    public var body: some View {
        ZStack {
            QRAlarmGradientBackground(theme: appEnv.theme)

            VStack(spacing: QRAlarmSpace.mediumLarge) {
                Spacer()

                if !state.isTaskStarted {
                    VStack(alignment: .leading, spacing: QRAlarmSpace.medium) {
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 28))
                                .foregroundColor(QRAlarmColors.gold)
                            Text("Emergency")
                                .font(.system(size: 24, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                        }

                        Text("Have you lost or forgot the code? You can finish this long task to stop the alarm. Just move the slider to match the target number. Good luck.")
                            .font(.system(size: 16))
                            .foregroundColor(QRAlarmColors.nobel)

                        Button("Start") {
                            viewModel?.onEvent(.onTaskStarted)
                        }
                        .qrAlarmPrimaryButtonStyle()
                        .accessibilityIdentifier("emergency_start_button")
                    }
                    .qrAlarmCard(theme: appEnv.theme, padding: QRAlarmSpace.mediumLarge)
                    .padding(.horizontal, QRAlarmSpace.medium)
                } else {
                    VStack(spacing: QRAlarmSpace.medium) {
                        Text("Target: \(state.emergencyTaskConfig.targetValue)")
                            .font(.system(size: 28, weight: .heavy, design: .rounded))
                            .foregroundColor(QRAlarmColors.gold)
                            .accessibilityIdentifier("emergency_target_label")

                        Text("Remaining: \(state.emergencyTaskConfig.remainingMatches)")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.white)
                            .accessibilityIdentifier("emergency_remaining_label")

                        Text("\(state.emergencyTaskConfig.currentValue)")
                            .font(.system(size: 52, weight: .heavy, design: .rounded))
                            .foregroundColor(.white)
                            .accessibilityIdentifier("emergency_current_value_label")

                        Slider(
                            value: Binding(
                                get: { Double(state.emergencyTaskConfig.currentValue) },
                                set: { newValue in
                                    viewModel?.onEvent(.onTaskValueChanged(value: Int(newValue.rounded())))
                                }
                            ),
                            in: Double(state.emergencyTaskConfig.valueRange.lowerBound)...Double(state.emergencyTaskConfig.valueRange.upperBound),
                            step: 1
                        )
                        .tint(QRAlarmColors.gold)
                        .accessibilityIdentifier("emergency_slider")

                        Button("Match & Continue") {
                            viewModel?.onEvent(.onTaskValueSelected)
                        }
                        .qrAlarmPrimaryButtonStyle()
                        .disabled(state.emergencyTaskConfig.isCompleted)
                        .accessibilityIdentifier("emergency_match_button")

                        if state.emergencyTaskConfig.isCompleted {
                            Text("Task completed!")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(QRAlarmColors.gold)
                        }
                    }
                    .qrAlarmCard(theme: appEnv.theme, padding: QRAlarmSpace.mediumLarge)
                    .padding(.horizontal, QRAlarmSpace.medium)
                }

                Spacer()
            }

            // Close button
            VStack {
                HStack {
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityIdentifier("emergency_close_button")
                    Spacer()
                }
                .padding(.leading, QRAlarmSpace.smallMedium)
                .padding(.top, QRAlarmSpace.smallMedium)
                Spacer()
            }

            // Alarm mute indicator
            if let progress = state.alarmMuteProgress {
                VStack {
                    HStack {
                        Spacer()
                        HStack(spacing: 6) {
                            Image(systemName: "speaker.slash.fill")
                                .foregroundColor(QRAlarmColors.gold)
                            Text("Muted \(Int(progress * 100))%")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.black.opacity(0.65)))
                        .padding(QRAlarmSpace.medium)
                    }
                    Spacer()
                }
            }
        }
        .onAppear {
            setupIfNeeded()
        }
        .onDisappear {
            viewModel?.cancelPendingWork()
        }
    }

    private func setupIfNeeded() {
        guard viewModel == nil else { return }
        let c = appEnv.container
        let vm = EmergencyViewModel(
            idOfAlarmToCancel: idOfAlarmToCancel,
            dismissAlarm: c.dismissAlarm,
            alarmRingingState: c.alarmRingingState,
            userDataRepository: c.userDataRepository,
            alarmNotifier: c.alarmNotifier,
            alarmMuter: c.alarmMuteController
        )
        vm.onBackendEvent = { event in
            switch event {
            case .emergencyTaskCompleted:
                onCompleted()
            }
        }
        self.viewModel = vm
        self.state = vm.state
        vm.stateBox.publisher
            .sink { newState in
                self.state = newState
            }
            .store(in: &cancellables)
    }
}

// MARK: - Emergency Task Global Settings Screen

public final class EmergencySettingsObservable: ObservableObject {
    public let viewModel: EmergencySettingsViewModel
    @Published public var state: EmergencySettingsScreenState
    private var cancellable: AnyCancellable?

    public init(viewModel: EmergencySettingsViewModel) {
        self.viewModel = viewModel
        self.state = viewModel.state
        self.cancellable = viewModel.stateBox.publisher.sink { [weak self] newState in
            self?.state = newState
        }
    }
}

public struct EmergencySettingsView: View {
    @EnvironmentObject private var appEnv: AppEnvironment
    public let onBack: () -> Void
    public let onPreviewEmergencyTask: () -> Void

    @State private var observable: EmergencySettingsObservable?

    public init(onBack: @escaping () -> Void, onPreviewEmergencyTask: @escaping () -> Void) {
        self.onBack = onBack
        self.onPreviewEmergencyTask = onPreviewEmergencyTask
    }

    public var body: some View {
        ZStack {
            QRAlarmGradientBackground(theme: appEnv.theme)
            if let observable {
                EmergencySettingsContentView(
                    state: observable.state,
                    onBack: onBack,
                    onPreviewEmergencyTask: onPreviewEmergencyTask,
                    onSliderRangeSelected: { idx in
                        observable.viewModel.onEvent(.sliderRangeSelected(index: idx))
                    },
                    onRequiredMatchesSelected: { idx in
                        observable.viewModel.onEvent(.requiredMatchesSelected(index: idx))
                    },
                    onDisableRepeatingChanged: { enabled in
                        observable.viewModel.onEvent(.disableRepeatingAlarmsEnabledChanged(isEnabled: enabled))
                    }
                )
            } else {
                ProgressView().tint(.white)
            }
        }
        .onAppear {
            if observable == nil {
                let vm = EmergencySettingsViewModel(userDataRepository: appEnv.container.userDataRepository)
                observable = EmergencySettingsObservable(viewModel: vm)
            }
        }
    }
}

public struct EmergencySettingsContentView: View {
    public let state: EmergencySettingsScreenState
    public let onBack: () -> Void
    public let onPreviewEmergencyTask: () -> Void
    public let onSliderRangeSelected: (Int) -> Void
    public let onRequiredMatchesSelected: (Int) -> Void
    public let onDisableRepeatingChanged: (Bool) -> Void

    public var body: some View {
        VStack(spacing: 0) {
            TopBarView(title: "Emergency task", leadingAction: onBack)

            ScrollView {
                VStack(alignment: .leading, spacing: QRAlarmSpace.medium) {
                    Text("If you forget your code and an alarm rings you can use the emergency task to disable the alarm.\n\nYou can adjust emergency task difficulty by changing the following settings and preview how it will look:")
                        .font(.system(size: 14))
                        .foregroundColor(QRAlarmColors.nobel)

                    VStack(alignment: .leading, spacing: QRAlarmSpace.small) {
                        Text("Slider range:")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(QRAlarmColors.gold)

                        ForEach(Array(state.availableSliderRanges.enumerated()), id: \.offset) { idx, range in
                            let selected = idx == state.selectedSliderRangeIndex
                            Button {
                                onSliderRangeSelected(idx)
                            } label: {
                                HStack {
                                    Text("0 to \(range.upperBound)")
                                        .font(.system(size: 15, weight: selected ? .bold : .regular))
                                        .foregroundColor(.white)
                                    Spacer()
                                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                        .foregroundColor(selected ? QRAlarmColors.gold : QRAlarmColors.nobel)
                                }
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .qrAlarmCard(theme: .default)

                    VStack(alignment: .leading, spacing: QRAlarmSpace.small) {
                        Text("Required matches:")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(QRAlarmColors.gold)

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 70))], spacing: 8) {
                            ForEach(Array(state.availableRequiredMatches.enumerated()), id: \.offset) { idx, count in
                                let selected = idx == state.selectedRequiredMatchesIndex
                                Button {
                                    onRequiredMatchesSelected(idx)
                                } label: {
                                    Text("\(count)")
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
                    .qrAlarmCard(theme: .default)

                    VStack(spacing: 0) {
                        ToggleSettingRow(
                            title: "Disable repeating alarms",
                            subtitle: "Finishing emergency task will disable the alarm if it is repeating.",
                            isChecked: state.isDisableRepeatingAlarmsEnabled,
                            onToggle: onDisableRepeatingChanged
                        )
                        .accessibilityIdentifier("emergency_disable_repeating_toggle")
                    }
                    .qrAlarmCard(theme: .default)

                    Button("Preview emergency task") {
                        onPreviewEmergencyTask()
                    }
                    .qrAlarmPrimaryButtonStyle()
                    .accessibilityIdentifier("emergency_preview_button")

                    Spacer().frame(height: 24)
                }
                .padding(QRAlarmSpace.medium)
            }
        }
    }
}
