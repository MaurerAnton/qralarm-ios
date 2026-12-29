// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import AVFoundation
import Combine

// MARK: - CustomCodeScannerViewModel

public struct CustomCodeScannerScreenState: Equatable {
    public var surfaceToken: CodeScannerSurfaceToken?
    public var isFlashEnabled: Bool = false

    public init() {}

    public static func == (lhs: CustomCodeScannerScreenState, rhs: CustomCodeScannerScreenState) -> Bool {
        lhs.surfaceToken?.sessionID == rhs.surfaceToken?.sessionID &&
        lhs.isFlashEnabled == rhs.isFlashEnabled
    }
}

public enum CustomCodeScannerScreenBackendEvent: Equatable {
    case cameraInitializationError
    case customCodeSaved
}

public enum CustomCodeScannerScreenUserEvent: Equatable {
    case initializeCamera
    case toggleFlash
    case analyzeFrame(code: String, hasStrongErrorCorrection: Bool)
}

public final class CustomCodeScannerViewModel {
    private let shouldScanForDefaultCode: Bool
    private let userDataRepository: UserDataRepository
    private let codesRepository: CodesRepository
    private let codeScannerCamera: CodeScannerCamera
    private let consecutiveDetector: ConsecutiveMatchCodeDetector

    private var hasHandledFoundCode = false

    public let stateBox = ObservableBox(CustomCodeScannerScreenState())
    public let backendEventsBox = ObservableBox<CustomCodeScannerScreenBackendEvent?>(nil)
    public var onBackendEvent: ((CustomCodeScannerScreenBackendEvent) -> Void)?

    public var state: CustomCodeScannerScreenState { stateBox.value }
    public var codeScannerSession: AVCaptureSession? { codeScannerCamera.captureSession }

    public init(
        shouldScanForDefaultCode: Bool,
        userDataRepository: UserDataRepository,
        codesRepository: CodesRepository,
        codeScannerCamera: CodeScannerCamera
    ) {
        self.shouldScanForDefaultCode = shouldScanForDefaultCode
        self.userDataRepository = userDataRepository
        self.codesRepository = codesRepository
        self.codeScannerCamera = codeScannerCamera
        self.consecutiveDetector = ConsecutiveMatchCodeDetector(delegate: InternalDetectorProxy())
        self.consecutiveDetector.delegate = InternalDetectorProxy(owner: self)
    }

    private final class InternalDetectorProxy: CodeDetector {
        weak var owner: CustomCodeScannerViewModel?

        init(owner: CustomCodeScannerViewModel? = nil) {
            self.owner = owner
        }

        func onCodeFound(codeValue: String, hasStrongErrorCorrection: Bool) {
            owner?.handleCodeFound(codeValue: codeValue)
        }

        func onError(exception: Error) {
            // Camera analysis errors are non-fatal during live scanning.
        }
    }

    private func handleCodeFound(codeValue: String) {
        if hasHandledFoundCode { return }
        hasHandledFoundCode = true

        if shouldScanForDefaultCode {
            try? codesRepository.setDefaultAlarmCode(value: codeValue, name: nil)
        } else {
            userDataRepository.setTemporaryScannedCode(code: codeValue)
        }
        emitBackend(.customCodeSaved)
    }

    public func onEvent(_ event: CustomCodeScannerScreenUserEvent) {
        switch event {
        case .initializeCamera:
            codeScannerCamera.start(
                analyzer: consecutiveDetector,
                onSurfaceReady: { [weak self] token in
                    self?.stateBox.update { current in
                        var next = current
                        next.surfaceToken = token
                        return next
                    }
                },
                onError: { [weak self] _ in
                    self?.emitBackend(.cameraInitializationError)
                }
            )

        case .toggleFlash:
            if let flashEnabled = codeScannerCamera.toggleTorch() {
                stateBox.update { current in
                    var next = current
                    next.isFlashEnabled = flashEnabled
                    return next
                }
            }

        case .analyzeFrame(let code, let strongECC):
            consecutiveDetector.onCodeFound(codeValue: code, hasStrongErrorCorrection: strongECC)
        }
    }

    private func emitBackend(_ event: CustomCodeScannerScreenBackendEvent) {
        backendEventsBox.value = event
        onBackendEvent?(event)
    }

    public func stopCamera() {
        codeScannerCamera.stop()
    }
}

// MARK: - DisableAlarmScannerViewModel

public struct DisableAlarmScannerScreenState: Equatable {
    public var surfaceToken: CodeScannerSurfaceToken?
    public var isFlashEnabled: Bool = false
    public var codeName: String?
    public var shouldShowIncorrectCodeWarning: Bool = false

    public init() {}

    public static func == (lhs: DisableAlarmScannerScreenState, rhs: DisableAlarmScannerScreenState) -> Bool {
        lhs.surfaceToken?.sessionID == rhs.surfaceToken?.sessionID &&
        lhs.isFlashEnabled == rhs.isFlashEnabled &&
        lhs.codeName == rhs.codeName &&
        lhs.shouldShowIncorrectCodeWarning == rhs.shouldShowIncorrectCodeWarning
    }
}

public enum DisableAlarmScannerScreenBackendEvent: Equatable {
    case cameraInitializationError
    case correctCodeScanned(uriStringToOpen: String?)
}

public enum DisableAlarmScannerScreenUserEvent: Equatable {
    case initializeCamera
    case toggleFlash
    case analyzeFrame(code: String, hasStrongErrorCorrection: Bool)
}

public final class DisableAlarmScannerViewModel {
    private let idOfAlarm: Int64
    private let isDisablingBeforeAlarmFired: Bool
    private let alarmsRepository: AlarmsRepository
    private let dismissAlarm: DismissAlarm
    private let codeScannerCamera: CodeScannerCamera

    private var alarm: Alarm?
    private var shouldScan = true
    private var lastWrongCodeWarningMillis: Int64 = 0
    private let wrongCodeWarningDelayMillis: Int64 = 3000
    private var lastDismissedCode: String?
    private var warningClearWorkItem: DispatchWorkItem?

    public let stateBox = ObservableBox(DisableAlarmScannerScreenState())
    public let backendEventsBox = ObservableBox<DisableAlarmScannerScreenBackendEvent?>(nil)
    public var onBackendEvent: ((DisableAlarmScannerScreenBackendEvent) -> Void)?

    public var state: DisableAlarmScannerScreenState { stateBox.value }
    public var codeScannerSession: AVCaptureSession? { codeScannerCamera.captureSession }

    public init(
        idOfAlarm: Int64,
        isDisablingBeforeAlarmFired: Bool,
        alarmsRepository: AlarmsRepository,
        dismissAlarm: DismissAlarm,
        codeScannerCamera: CodeScannerCamera
    ) {
        self.idOfAlarm = idOfAlarm
        self.isDisablingBeforeAlarmFired = isDisablingBeforeAlarmFired
        self.alarmsRepository = alarmsRepository
        self.dismissAlarm = dismissAlarm
        self.codeScannerCamera = codeScannerCamera

        if let loaded = alarmsRepository.getAlarm(alarmId: idOfAlarm) {
            self.alarm = loaded
            self.stateBox.update { current in
                var next = current
                next.codeName = loaded.assignedCode?.name
                return next
            }
        }
    }

    private final class DetectorProxy: CodeDetector {
        weak var owner: DisableAlarmScannerViewModel?

        init(owner: DisableAlarmScannerViewModel) {
            self.owner = owner
        }

        func onCodeFound(codeValue: String, hasStrongErrorCorrection: Bool) {
            owner?.handleCodeFound(codeValue: codeValue)
        }

        func onError(exception: Error) {
            // Non-fatal scan error.
        }
    }

    private func handleCodeFound(codeValue: String) {
        guard shouldScan, let alarm else { return }
        shouldScan = false

        if let expected = alarm.assignedCode {
            if codeValue == expected.value {
                dismissAlarmWithCode(scannedCodeText: codeValue)
            } else {
                showIncorrectCodeWarning()
                shouldScan = true
            }
        } else {
            dismissAlarmWithCode(scannedCodeText: codeValue)
        }
    }

    private func dismissAlarmWithCode(scannedCodeText: String) {
        guard let alarm else { return }
        lastDismissedCode = scannedCodeText
        let reason: DismissAlarm.Reason = isDisablingBeforeAlarmFired
            ? .codeScannedBeforeAlarmFired
            : .codeScanned
        dismissAlarm.invoke(alarmId: alarm.alarmId, reason: reason)
        let uriToOpen: String? = alarm.isOpenCodeLinkEnabled ? scannedCodeText : nil
        emitBackend(.correctCodeScanned(uriStringToOpen: uriToOpen))
    }

    private func showIncorrectCodeWarning() {
        let currentTime = Int64(Date().timeIntervalSince1970 * 1000)
        if currentTime - lastWrongCodeWarningMillis > wrongCodeWarningDelayMillis {
            stateBox.update { current in
                var next = current
                next.shouldShowIncorrectCodeWarning = true
                return next
            }
            lastWrongCodeWarningMillis = currentTime

            warningClearWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in
                self?.stateBox.update { current in
                    var next = current
                    next.shouldShowIncorrectCodeWarning = false
                    return next
                }
            }
            warningClearWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(2500), execute: item)
        }
    }

    public func onEvent(_ event: DisableAlarmScannerScreenUserEvent) {
        switch event {
        case .initializeCamera:
            let detector = DetectorProxy(owner: self)
            codeScannerCamera.start(
                analyzer: detector,
                onSurfaceReady: { [weak self] token in
                    self?.stateBox.update { current in
                        var next = current
                        next.surfaceToken = token
                        return next
                    }
                },
                onError: { [weak self] _ in
                    self?.emitBackend(.cameraInitializationError)
                }
            )

        case .toggleFlash:
            if let flashEnabled = codeScannerCamera.toggleTorch() {
                stateBox.update { current in
                    var next = current
                    next.isFlashEnabled = flashEnabled
                    return next
                }
            }

        case .analyzeFrame(let code, _):
            handleCodeFound(codeValue: code)
        }
    }

    private func emitBackend(_ event: DisableAlarmScannerScreenBackendEvent) {
        backendEventsBox.value = event
        onBackendEvent?(event)
    }

    public func stopCamera() {
        warningClearWorkItem?.cancel()
        codeScannerCamera.stop()
    }
}

// MARK: - EmergencyViewModel

public struct EmergencyTaskConfig: Equatable, Sendable {
    public var valueRange: ClosedRange<Int>
    public var targetValue: Int
    public var currentValue: Int
    public var remainingMatches: Int
    public var isCompleted: Bool

    public init(
        valueRange: ClosedRange<Int> = 0...100,
        targetValue: Int = 50,
        currentValue: Int = 0,
        remainingMatches: Int = 50,
        isCompleted: Bool = false
    ) {
        self.valueRange = valueRange
        self.targetValue = targetValue
        self.currentValue = currentValue
        self.remainingMatches = remainingMatches
        self.isCompleted = isCompleted
    }
}

public struct EmergencyScreenState: Equatable {
    public var isTaskStarted: Bool = false
    public var emergencyTaskConfig: EmergencyTaskConfig = EmergencyTaskConfig()
    public var alarmMuteProgress: Float? = nil

    public init() {}
}

public enum EmergencyScreenBackendEvent: Equatable {
    case emergencyTaskCompleted
}

public enum EmergencyScreenUserEvent: Equatable {
    case onTaskStarted
    case onTaskValueChanged(value: Int)
    case onTaskValueSelected
}

public final class EmergencyViewModel {
    private let idOfAlarmToCancel: Int64
    private let dismissAlarm: DismissAlarm
    private let alarmRingingState: AlarmRingingState
    private let userDataRepository: UserDataRepository
    private let alarmNotifier: AlarmNotifier
    private let alarmMuter: AlarmMuter
    private let randomGenerator: (ClosedRange<Int>) -> Int
    private let completionDelay: TimeInterval

    private var alarmMuteIndicationWorkItem: DispatchWorkItem?
    private var completionWorkItem: DispatchWorkItem?

    public let stateBox = ObservableBox(EmergencyScreenState())
    public let backendEventsBox = ObservableBox<EmergencyScreenBackendEvent?>(nil)
    public var onBackendEvent: ((EmergencyScreenBackendEvent) -> Void)?

    public var state: EmergencyScreenState { stateBox.value }

    public init(
        idOfAlarmToCancel: Int64,
        dismissAlarm: DismissAlarm,
        alarmRingingState: AlarmRingingState,
        userDataRepository: UserDataRepository,
        alarmNotifier: AlarmNotifier,
        alarmMuter: AlarmMuter,
        randomGenerator: @escaping (ClosedRange<Int>) -> Int = { range in Int.random(in: range) },
        completionDelay: TimeInterval = 1.5
    ) {
        self.idOfAlarmToCancel = idOfAlarmToCancel
        self.dismissAlarm = dismissAlarm
        self.alarmRingingState = alarmRingingState
        self.userDataRepository = userDataRepository
        self.alarmNotifier = alarmNotifier
        self.alarmMuter = alarmMuter
        self.randomGenerator = randomGenerator
        self.completionDelay = completionDelay

        initializeConfig()
    }

    private func initializeConfig() {
        let requiredMatches = userDataRepository.emergencyRequiredMatches
        let valueRange = userDataRepository.emergencySliderRange
        let targetValue = randomGenerator(valueRange)
        var currentValue = randomGenerator(valueRange)
        var guardCounter = 0
        while currentValue == targetValue && guardCounter < 64 {
            currentValue = randomGenerator(valueRange)
            guardCounter += 1
        }
        if currentValue == targetValue {
            currentValue = valueRange.lowerBound == targetValue
                ? min(valueRange.upperBound, valueRange.lowerBound + 1)
                : valueRange.lowerBound
        }

        stateBox.update { current in
            var next = current
            next.emergencyTaskConfig = EmergencyTaskConfig(
                valueRange: valueRange,
                targetValue: targetValue,
                currentValue: currentValue,
                remainingMatches: requiredMatches,
                isCompleted: false
            )
            return next
        }
    }

    public func onEvent(_ event: EmergencyScreenUserEvent) {
        switch event {
        case .onTaskStarted:
            stateBox.update { current in
                var next = current
                next.isTaskStarted = true
                return next
            }

        case .onTaskValueChanged(let value):
            stateBox.update { current in
                var next = current
                next.emergencyTaskConfig.currentValue = value
                return next
            }

        case .onTaskValueSelected:
            let selected = state.emergencyTaskConfig.currentValue
            let target = state.emergencyTaskConfig.targetValue
            guard selected == target else { return }

            let remaining = state.emergencyTaskConfig.remainingMatches - 1
            if remaining > 0 && alarmRingingState.isAnyAlarmRinging {
                indicateAlarmMute()
            }

            if remaining <= 0 {
                stateBox.update { current in
                    var next = current
                    next.emergencyTaskConfig.isCompleted = true
                    next.emergencyTaskConfig.remainingMatches = 0
                    return next
                }
                completeEmergencyTask()
            } else {
                let range = state.emergencyTaskConfig.valueRange
                var newTarget = randomGenerator(range)
                var guardCounter = 0
                while newTarget == selected && guardCounter < 64 {
                    newTarget = randomGenerator(range)
                    guardCounter += 1
                }
                if newTarget == selected {
                    newTarget = range.lowerBound == selected
                        ? min(range.upperBound, range.lowerBound + 1)
                        : range.lowerBound
                }

                stateBox.update { current in
                    var next = current
                    next.emergencyTaskConfig.targetValue = newTarget
                    next.emergencyTaskConfig.remainingMatches = remaining
                    return next
                }
            }
        }
    }

    private func completeEmergencyTask() {
        let dismissalResult: DismissAlarm.Result?
        if idOfAlarmToCancel == 0 {
            dismissalResult = nil
        } else {
            dismissalResult = dismissAlarm.invoke(
                alarmId: idOfAlarmToCancel,
                reason: .emergencyTaskCompleted
            )
        }

        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if dismissalResult == .repeatingAlarmDisabled {
                self.alarmNotifier.notifyAboutEmergencyDisabledRepeatingAlarm()
            }
            self.backendEventsBox.value = .emergencyTaskCompleted
            self.onBackendEvent?(.emergencyTaskCompleted)
        }
        completionWorkItem = work
        if completionDelay > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + completionDelay, execute: work)
        } else {
            work.perform()
        }
    }

    private func indicateAlarmMute() {
        alarmMuteIndicationWorkItem?.cancel()

        let duration = AlarmConstants.emergencyTaskAlarmMuteDurationInSeconds
        alarmMuter.muteForEmergencyTask()
        stateBox.update { current in
            var next = current
            next.alarmMuteProgress = 1.0
            return next
        }

        let steps = duration
        for step in 0..<steps {
            let delay = TimeInterval(step + 1)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self else { return }
                let progress = 0.1 * Float(duration - step - 1)
                self.stateBox.update { current in
                    var next = current
                    next.alarmMuteProgress = max(0, progress)
                    return next
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + TimeInterval(steps + 1)) { [weak self] in
            self?.stateBox.update { current in
                var next = current
                next.alarmMuteProgress = nil
                return next
            }
        }
    }

    public func cancelPendingWork() {
        alarmMuteIndicationWorkItem?.cancel()
        completionWorkItem?.cancel()
    }
}
