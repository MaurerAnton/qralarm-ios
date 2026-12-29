// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Combine

// MARK: - MainViewModel

public struct MainActivityState: Equatable {
    public var shouldShowSplashScreen: Bool = true
    public var isIntroductionFinished: Bool = false
    public var isWhatsNewDialogVisible: Bool = false
    public var theme: Theme = .default

    public init() {}
}

public enum MainActivityBackendEvent: Equatable {
    case navigateToActiveAlarm(alarmId: Int64)
    case openAlarmRinging(alarmId: Int64, isSnoozeAlarm: Bool)
    case alarmCompleted(alarmId: Int64, reason: DismissAlarm.Reason)
    case snoozeCompleted(alarmId: Int64)
}

public enum MainActivityUserEvent: Equatable {
    case onResumed
    case onPaused
    case onOnboardingFinished
    case onWhatsNewDialogDismissed
}

public final class MainViewModel {
    private let userDataRepository: UserDataRepository
    private let alarmsRepository: AlarmsRepository
    private let alarmRingingState: AlarmRingingState
    private let codesRepository: CodesRepository
    private let rescheduleAlarms: RescheduleAlarms
    private let shouldShowWhatsNew: ShouldShowWhatsNew
    private let resetUnavailableEmergencyRequiredMatches: ResetUnavailableEmergencyRequiredMatches
    private let migrateCustomRingtonesToDeviceProtectedStorage: MigrateCustomRingtonesToDeviceProtectedStorage

    public let stateBox = ObservableBox(MainActivityState())
    public let backendEventsBox = ObservableBox<MainActivityBackendEvent?>(nil)
    public var onBackendEvent: ((MainActivityBackendEvent) -> Void)?

    private var cancellables = Set<AnyCancellable>()
    private var isObservingActiveAlarms = false

    public var state: MainActivityState { stateBox.value }

    public init(
        userDataRepository: UserDataRepository,
        alarmsRepository: AlarmsRepository,
        alarmRingingState: AlarmRingingState,
        codesRepository: CodesRepository,
        rescheduleAlarms: RescheduleAlarms,
        shouldShowWhatsNew: ShouldShowWhatsNew,
        resetUnavailableEmergencyRequiredMatches: ResetUnavailableEmergencyRequiredMatches,
        migrateCustomRingtonesToDeviceProtectedStorage: MigrateCustomRingtonesToDeviceProtectedStorage
    ) {
        self.userDataRepository = userDataRepository
        self.alarmsRepository = alarmsRepository
        self.alarmRingingState = alarmRingingState
        self.codesRepository = codesRepository
        self.rescheduleAlarms = rescheduleAlarms
        self.shouldShowWhatsNew = shouldShowWhatsNew
        self.resetUnavailableEmergencyRequiredMatches = resetUnavailableEmergencyRequiredMatches
        self.migrateCustomRingtonesToDeviceProtectedStorage = migrateCustomRingtonesToDeviceProtectedStorage

        performStartup()
    }

    private func performStartup() {
        rescheduleAlarms.invoke(rescheduleAlarmsIfMissedByFiveMinutes: false)
        try? codesRepository.migrateLegacyDefaultAlarmCode()
        migrateCustomRingtonesToDeviceProtectedStorage.invoke()
        resetUnavailableEmergencyRequiredMatches.invoke()

        let introFinished = userDataRepository.isIntroductionFinished
        let showWhatsNew = shouldShowWhatsNew.invoke()

        stateBox.update { current in
            var next = current
            next.shouldShowSplashScreen = false
            next.isIntroductionFinished = introFinished
            next.isWhatsNewDialogVisible = showWhatsNew
            next.theme = userDataRepository.theme
            return next
        }

        userDataRepository.themePublisher
            .sink { [weak self] theme in
                self?.stateBox.update { current in
                    var next = current
                    next.theme = theme
                    return next
                }
            }
            .store(in: &cancellables)
    }

    private func observeActiveAlarms() {
        guard !isObservingActiveAlarms else { return }
        isObservingActiveAlarms = true

        alarmsRepository.getAllAlarmsPublisher()
            .sink { [weak self] alarms in
                guard let self, self.isObservingActiveAlarms else { return }
                if let activeAlarm = alarms.first(where: { $0.isAlarmRunning || $0.snoozeConfig.isAlarmSnoozed }) {
                    if activeAlarm.isAlarmRunning && !self.alarmRingingState.isAnyAlarmRinging {
                        try? self.alarmsRepository.setAlarmRunning(alarmId: activeAlarm.alarmId, running: false)
                        return
                    }
                    self.emitBackend(.navigateToActiveAlarm(alarmId: activeAlarm.alarmId))
                }
            }
            .store(in: &cancellables)
    }

    private func emitBackend(_ event: MainActivityBackendEvent) {
        backendEventsBox.value = event
        onBackendEvent?(event)
    }

    public func onEvent(_ event: MainActivityUserEvent) {
        switch event {
        case .onResumed:
            observeActiveAlarms()

        case .onPaused:
            isObservingActiveAlarms = false
            cancellables.removeAll()
            userDataRepository.themePublisher
                .sink { [weak self] theme in
                    self?.stateBox.update { current in
                        var next = current
                        next.theme = theme
                        return next
                    }
                }
                .store(in: &cancellables)

        case .onOnboardingFinished:
            userDataRepository.setIntroductionFinished(finished: true)
            stateBox.update { current in
                var next = current
                next.isIntroductionFinished = true
                return next
            }

        case .onWhatsNewDialogDismissed:
            userDataRepository.setWhatsNewLastShownVersionCode(
                versionCode: AlarmConstants.whatsNewVersionCode
            )
            stateBox.update { current in
                var next = current
                next.isWhatsNewDialogVisible = false
                return next
            }
        }
    }
}

// MARK: - OptimizationViewModel

public struct OptimizationScreenState: Equatable {
    public var shouldDelayInstructionsTransitions: Bool = true
    public var isIgnoringBatteryOptimizations: Bool = false

    public init() {}
}

public enum OptimizationScreenUserEvent: Equatable {
    case refresh
}

public final class OptimizationViewModel {
    public let stateBox = ObservableBox(OptimizationScreenState())
    private let isLaunchedFromMenu: Bool
    private let userDataRepository: UserDataRepository
    private let checkBatteryOptimization: () -> Bool

    public var state: OptimizationScreenState { stateBox.value }

    public init(
        isLaunchedFromMenu: Bool,
        userDataRepository: UserDataRepository,
        checkBatteryOptimization: @escaping () -> Bool = { true }
    ) {
        self.isLaunchedFromMenu = isLaunchedFromMenu
        self.userDataRepository = userDataRepository
        self.checkBatteryOptimization = checkBatteryOptimization

        stateBox.update { current in
            var next = current
            next.shouldDelayInstructionsTransitions = !isLaunchedFromMenu
            return next
        }

        if userDataRepository.optimizationGuideState == .shouldBeSeen {
            userDataRepository.setOptimizationGuideState(state: .hasBeenSeen)
        }
        refreshInternal()
    }

    public func refresh() {
        refreshInternal()
    }

    private func refreshInternal() {
        stateBox.update { current in
            var next = current
            next.isIgnoringBatteryOptimizations = checkBatteryOptimization()
            return next
        }
    }

    public func onEvent(_ event: OptimizationScreenUserEvent) {
        switch event {
        case .refresh:
            refresh()
        }
    }
}

// MARK: - EmergencySettingsViewModel

public struct EmergencySettingsScreenState: Equatable {
    public var availableSliderRanges: [ClosedRange<Int>]
    public var selectedSliderRangeIndex: Int
    public var availableRequiredMatches: [Int]
    public var selectedRequiredMatchesIndex: Int
    public var isDisableRepeatingAlarmsEnabled: Bool

    public init(
        availableSliderRanges: [ClosedRange<Int>] = AlarmConstants.emergencyAvailableSliderRanges,
        selectedSliderRangeIndex: Int = 2,
        availableRequiredMatches: [Int] = AlarmConstants.emergencyAvailableRequiredMatches,
        selectedRequiredMatchesIndex: Int = 2,
        isDisableRepeatingAlarmsEnabled: Bool = true
    ) {
        self.availableSliderRanges = availableSliderRanges
        self.selectedSliderRangeIndex = selectedSliderRangeIndex
        self.availableRequiredMatches = availableRequiredMatches
        self.selectedRequiredMatchesIndex = selectedRequiredMatchesIndex
        self.isDisableRepeatingAlarmsEnabled = isDisableRepeatingAlarmsEnabled
    }
}

public enum EmergencySettingsScreenUserEvent: Equatable {
    case sliderRangeSelected(index: Int)
    case requiredMatchesSelected(index: Int)
    case disableRepeatingAlarmsEnabledChanged(isEnabled: Bool)
}

public final class EmergencySettingsViewModel {
    private let userDataRepository: UserDataRepository
    public let stateBox = ObservableBox(EmergencySettingsScreenState())

    public var state: EmergencySettingsScreenState { stateBox.value }

    public init(userDataRepository: UserDataRepository) {
        self.userDataRepository = userDataRepository
        let sliderRange = userDataRepository.emergencySliderRange
        let requiredMatches = userDataRepository.emergencyRequiredMatches
        let disableRepeating = userDataRepository.isEmergencyDisableRepeatingAlarmsEnabled

        let sliderIdx = AlarmConstants.emergencyAvailableSliderRanges.firstIndex(of: sliderRange) ?? 2
        var requiredIdx = AlarmConstants.emergencyAvailableRequiredMatches.firstIndex(of: requiredMatches) ?? -1
        if requiredIdx == -1 {
            requiredIdx = AlarmConstants.emergencyAvailableRequiredMatches.firstIndex(
                of: AlarmConstants.emergencyDefaultRequiredMatches
            ) ?? 2
        }

        stateBox.value = EmergencySettingsScreenState(
            availableSliderRanges: AlarmConstants.emergencyAvailableSliderRanges,
            selectedSliderRangeIndex: sliderIdx,
            availableRequiredMatches: AlarmConstants.emergencyAvailableRequiredMatches,
            selectedRequiredMatchesIndex: requiredIdx,
            isDisableRepeatingAlarmsEnabled: disableRepeating
        )
    }

    public func onEvent(_ event: EmergencySettingsScreenUserEvent) {
        switch event {
        case .sliderRangeSelected(let index):
            let ranges = AlarmConstants.emergencyAvailableSliderRanges
            guard ranges.indices.contains(index) else { return }
            userDataRepository.setEmergencySliderRange(range: ranges[index])
            stateBox.update { current in
                var next = current
                next.selectedSliderRangeIndex = index
                return next
            }

        case .requiredMatchesSelected(let index):
            let matches = AlarmConstants.emergencyAvailableRequiredMatches
            guard matches.indices.contains(index) else { return }
            userDataRepository.setEmergencyRequiredMatches(matches: matches[index])
            stateBox.update { current in
                var next = current
                next.selectedRequiredMatchesIndex = index
                return next
            }

        case .disableRepeatingAlarmsEnabledChanged(let enabled):
            userDataRepository.setEmergencyDisableRepeatingAlarms(disable: enabled)
            stateBox.update { current in
                var next = current
                next.isDisableRepeatingAlarmsEnabled = enabled
                return next
            }
        }
    }
}

// MARK: - CodesManagementViewModel

public struct CodesManagementScreenState: Equatable {
    public var isLoading: Bool = true
    public var defaultAlarmCode: Code?
    public var otherCodes: [Code] = []
    public var isPickingDefault: Bool = false
    public var codeBeingEdited: Code?
    public var isCameraPermissionDeniedDialogVisible: Bool = false

    public init() {}
}

public enum CodesManagementScreenUserEvent: Equatable {
    case pickExistingCodeAsDefaultClicked
    case cancelPickingCodeClicked
    case codePickedAsDefault(code: Code)
    case clearDefaultCodeClicked
    case editCodeNameClicked(code: Code)
    case codeNameEditConfirmed(newName: String?)
    case codeNameEditDismissed
    case cameraPermissionDeniedDialogVisible(isVisible: Bool)
}

public final class CodesManagementViewModel {
    private let codesRepository: CodesRepository
    public let stateBox = ObservableBox(CodesManagementScreenState())
    private var cancellables = Set<AnyCancellable>()

    public var state: CodesManagementScreenState { stateBox.value }

    public init(codesRepository: CodesRepository) {
        self.codesRepository = codesRepository
        refreshState()

        Publishers.CombineLatest(
            codesRepository.getDefaultAlarmCodePublisher(),
            codesRepository.getCodesPublisher()
        )
        .sink { [weak self] defaultCode, allCodes in
            let others = allCodes.filter { $0.codeId != defaultCode?.codeId }
            self?.stateBox.update { current in
                var next = current
                next.isLoading = false
                next.defaultAlarmCode = defaultCode
                next.otherCodes = others
                return next
            }
        }
        .store(in: &cancellables)
    }

    private func refreshState() {
        let defaultCode = codesRepository.getDefaultAlarmCode()
        let allCodes = codesRepository.getCodes()
        let others = allCodes.filter { $0.codeId != defaultCode?.codeId }
        stateBox.update { current in
            var next = current
            next.isLoading = false
            next.defaultAlarmCode = defaultCode
            next.otherCodes = others
            return next
        }
    }

    public func onEvent(_ event: CodesManagementScreenUserEvent) {
        switch event {
        case .pickExistingCodeAsDefaultClicked:
            if !state.otherCodes.isEmpty {
                stateBox.update { current in
                    var next = current
                    next.isPickingDefault = true
                    return next
                }
            }

        case .cancelPickingCodeClicked:
            stateBox.update { current in
                var next = current
                next.isPickingDefault = false
                return next
            }

        case .codePickedAsDefault(let code):
            try? codesRepository.setDefaultAlarmCodeById(codeId: code.codeId)
            stateBox.update { current in
                var next = current
                next.isPickingDefault = false
                return next
            }
            refreshState()

        case .clearDefaultCodeClicked:
            try? codesRepository.setDefaultAlarmCodeById(codeId: nil)
            refreshState()

        case .editCodeNameClicked(let code):
            stateBox.update { current in
                var next = current
                next.codeBeingEdited = code
                return next
            }

        case .codeNameEditConfirmed(let newName):
            if let code = state.codeBeingEdited {
                try? codesRepository.updateCodeName(codeId: code.codeId, name: newName)
            }
            stateBox.update { current in
                var next = current
                next.codeBeingEdited = nil
                return next
            }
            refreshState()

        case .codeNameEditDismissed:
            stateBox.update { current in
                var next = current
                next.codeBeingEdited = nil
                return next
            }

        case .cameraPermissionDeniedDialogVisible(let visible):
            stateBox.update { current in
                var next = current
                next.isCameraPermissionDeniedDialogVisible = visible
                return next
            }
        }
    }
}

// MARK: - BackupViewModel

public struct BackupScreenMessage: Equatable {
    public var text: String
    public var isSuccess: Bool

    public init(text: String, isSuccess: Bool) {
        self.text = text
        self.isSuccess = isSuccess
    }
}

public struct BackupScreenState: Equatable {
    public var isBackupInProgress: Bool = false
    public var isImportInProgress: Bool = false
    public var isImportConfirmationDialogVisible: Bool = false
    public var exportMessage: BackupScreenMessage?
    public var importMessage: BackupScreenMessage?

    public init() {}

    public mutating func withoutMessages() -> BackupScreenState {
        var next = self
        next.exportMessage = nil
        next.importMessage = nil
        return next
    }
}

public enum BackupScreenUserEvent: Equatable {
    case onExportBackupClicked
    case backupDestinationPicked(destinationUriString: String)
    case onImportBackupClicked
    case importConfirmationDialogVisible(isVisible: Bool)
    case onImportBackupConfirmed
    case backupSourcePicked(sourceUriString: String)
}

public final class BackupViewModel {
    private let createBackup: CreateBackup
    private let restoreBackup: RestoreBackup
    public let stateBox = ObservableBox(BackupScreenState())

    public var state: BackupScreenState { stateBox.value }

    public init(createBackup: CreateBackup, restoreBackup: RestoreBackup) {
        self.createBackup = createBackup
        self.restoreBackup = restoreBackup
    }

    private var isWorkInProgress: Bool {
        stateBox.value.isBackupInProgress || stateBox.value.isImportInProgress
    }

    public func onEvent(_ event: BackupScreenUserEvent) {
        switch event {
        case .onExportBackupClicked:
            stateBox.update { current in
                var next = current
                next.exportMessage = nil
                next.importMessage = nil
                return next
            }

        case .backupDestinationPicked(let destinationUriString):
            guard !isWorkInProgress else { return }
            stateBox.update { current in
                var next = current
                next.exportMessage = nil
                next.importMessage = nil
                next.isBackupInProgress = true
                return next
            }

            let result = createBackup.invoke(destinationUriString: destinationUriString)
            let message: BackupScreenMessage
            switch result {
            case .success:
                message = BackupScreenMessage(text: "Backup created.", isSuccess: true)
            case .error:
                message = BackupScreenMessage(text: "Couldn't create the backup. Please try again.", isSuccess: false)
            }
            stateBox.update { current in
                var next = current
                next.isBackupInProgress = false
                next.exportMessage = message
                return next
            }

        case .onImportBackupClicked:
            stateBox.update { current in
                var next = current
                next.exportMessage = nil
                next.importMessage = nil
                next.isImportConfirmationDialogVisible = true
                return next
            }

        case .importConfirmationDialogVisible(let visible):
            stateBox.update { current in
                var next = current
                next.exportMessage = nil
                next.importMessage = nil
                next.isImportConfirmationDialogVisible = visible
                return next
            }

        case .onImportBackupConfirmed:
            stateBox.update { current in
                var next = current
                next.exportMessage = nil
                next.importMessage = nil
                next.isImportConfirmationDialogVisible = false
                return next
            }

        case .backupSourcePicked(let sourceUriString):
            guard !isWorkInProgress else { return }
            stateBox.update { current in
                var next = current
                next.exportMessage = nil
                next.importMessage = nil
                next.isImportInProgress = true
                return next
            }

            let result = restoreBackup.invoke(sourceUriString: sourceUriString)
            let message: BackupScreenMessage
            switch result {
            case .success:
                message = BackupScreenMessage(
                    text: "Backup imported. The restored alarms are switched off.",
                    isSuccess: true
                )
            case .error(let error):
                let text: String
                switch error {
                case .notAQRAlarmBackup:
                    text = "This file is not a QRAlarm backup."
                case .unsupportedFormatVersion:
                    text = "This backup was made with a newer version of QRAlarm. Update the app and try again."
                case .ioFailure:
                    text = "Couldn't read the backup. Please try again."
                }
                message = BackupScreenMessage(text: text, isSuccess: false)
            }
            stateBox.update { current in
                var next = current
                next.isImportInProgress = false
                next.importMessage = message
                return next
            }
        }
    }
}

// MARK: - ThemeViewModel

public enum ThemeUi: String, Equatable, Sendable {
    case `default` = "Default"
    case dynamic = "Dynamic"
}

public struct ThemeScreenState: Equatable {
    public var theme: ThemeUi = .default

    public init() {}
}

public enum ThemeScreenBackendEvent: Equatable {
    case redirectToQRAlarmPro
}

public enum ThemeScreenUserEvent: Equatable {
    case onDynamicThemeToggled(isChecked: Bool)
    case onCustomThemeToggled
    case onCustomThemeSelected
    case onColorPickerOpened
}

public final class ThemeViewModel {
    private let userDataRepository: UserDataRepository
    public let stateBox = ObservableBox(ThemeScreenState())
    public let backendEventsBox = ObservableBox<ThemeScreenBackendEvent?>(nil)
    public var onBackendEvent: ((ThemeScreenBackendEvent) -> Void)?
    private var cancellables = Set<AnyCancellable>()

    public var state: ThemeScreenState { stateBox.value }

    public init(userDataRepository: UserDataRepository) {
        self.userDataRepository = userDataRepository
        syncTheme(userDataRepository.theme)
        userDataRepository.themePublisher
            .sink { [weak self] theme in
                self?.syncTheme(theme)
            }
            .store(in: &cancellables)
    }

    private func syncTheme(_ theme: Theme) {
        stateBox.update { current in
            var next = current
            next.theme = (theme == .dynamic) ? .dynamic : .default
            return next
        }
    }

    public func onEvent(_ event: ThemeScreenUserEvent) {
        switch event {
        case .onDynamicThemeToggled(let isChecked):
            userDataRepository.setTheme(theme: isChecked ? .dynamic : .default)
            stateBox.update { current in
                var next = current
                next.theme = isChecked ? .dynamic : .default
                return next
            }

        case .onCustomThemeToggled, .onCustomThemeSelected, .onColorPickerOpened:
            backendEventsBox.value = .redirectToQRAlarmPro
            onBackendEvent?(.redirectToQRAlarmPro)
        }
    }
}

// MARK: - PermissionsViewModel (Onboarding)

public enum PermissionsPagePermissionKey: String, CaseIterable, Hashable, Sendable {
    case camera = "CAMERA"
    case alarms = "ALARMS"
    case notifications = "NOTIFICATIONS"
    case fullScreenIntent = "FULL_SCREEN_INTENT"
    case backgroundWork = "BACKGROUND_WORK"
}

public struct PermissionsPageState: Equatable, Sendable {
    public var cameraPermissionGranted: Bool = false
    public var notificationsPermissionGranted: Bool = true
    public var alarmsPermissionGranted: Bool = true
    public var fullScreenIntentPermissionGranted: Bool = true
    public var backgroundWorkPermissionGranted: Bool = true

    public var alarmsPermissionVisible: Bool = false
    public var notificationsPermissionVisible: Bool = true
    public var fullScreenIntentPermissionVisible: Bool = false

    public var permissionsRequiringInteraction: Set<PermissionsPagePermissionKey> = []
    public var interactedPermissions: Set<PermissionsPagePermissionKey> = []
    public var areAllRequiredPermissionsHandled: Bool = false
    public var isCameraPermissionDeniedDialogVisible: Bool = false
    public var isNotificationsPermissionDeniedDialogVisible: Bool = false

    public init() {}
}

public enum PermissionsPageBackendEvent: Equatable {
    case onboardingFinished
}

public enum PermissionsPageUserEvent: Equatable {
    case refresh
    case permissionsUpdated(cameraPermissionGranted: Bool, notificationsPermissionGranted: Bool)
    case cameraPermissionClicked
    case alarmsPermissionClicked
    case notificationsPermissionClicked
    case fullScreenIntentPermissionClicked
    case backgroundWorkPermissionClicked
    case cameraPermissionDeniedDialogVisible(isVisible: Bool)
    case notificationsPermissionDeniedDialogVisible(isVisible: Bool)
    case goToApplicationSettingsClicked
    case letsGoClicked
}

public final class PermissionsViewModel {
    private let alarmScheduler: AlarmScheduler
    private let userDataRepository: UserDataRepository
    private let checkBackgroundWorkPermission: () -> Bool
    private let isIOSPlatform: Bool

    public let stateBox = ObservableBox(PermissionsPageState())
    public let backendEventsBox = ObservableBox<PermissionsPageBackendEvent?>(nil)
    public var onBackendEvent: ((PermissionsPageBackendEvent) -> Void)?

    public var state: PermissionsPageState { stateBox.value }

    public init(
        alarmScheduler: AlarmScheduler,
        userDataRepository: UserDataRepository,
        checkBackgroundWorkPermission: @escaping () -> Bool = { true },
        isIOSPlatform: Bool = true
    ) {
        self.alarmScheduler = alarmScheduler
        self.userDataRepository = userDataRepository
        self.checkBackgroundWorkPermission = checkBackgroundWorkPermission
        self.isIOSPlatform = isIOSPlatform

        let alarmsVisible = !isIOSPlatform
        let notificationsVisible = true
        let fullScreenVisible = !isIOSPlatform

        stateBox.update { current in
            var next = current
            next.alarmsPermissionVisible = alarmsVisible
            next.notificationsPermissionVisible = notificationsVisible
            next.fullScreenIntentPermissionVisible = fullScreenVisible
            next.notificationsPermissionGranted = true
            return next
        }

        refreshSystemPermissionsOnly()
    }

    public func refresh() {
        refreshSystemPermissionsOnly()
    }

    private func refreshSystemPermissionsOnly() {
        stateBox.update { current in
            var next = current
            next.alarmsPermissionGranted = current.alarmsPermissionVisible
                ? self.alarmScheduler.canScheduleExactAlarms()
                : true
            next.fullScreenIntentPermissionGranted = current.fullScreenIntentPermissionVisible
                ? self.alarmScheduler.canUseFullScreenIntent()
                : true
            next.backgroundWorkPermissionGranted = self.checkBackgroundWorkPermission()
            return next
        }
        recomputePermissionsRequiringInteraction()
    }

    public func onEvent(_ event: PermissionsPageUserEvent) {
        switch event {
        case .refresh:
            refresh()

        case .permissionsUpdated(let cam, let notif):
            stateBox.update { current in
                var next = current
                next.cameraPermissionGranted = cam
                next.notificationsPermissionGranted = notif
                return next
            }
            recomputePermissionsRequiringInteraction()

        case .cameraPermissionClicked:
            addInteraction(.camera)
        case .alarmsPermissionClicked:
            addInteraction(.alarms)
        case .notificationsPermissionClicked:
            addInteraction(.notifications)
        case .fullScreenIntentPermissionClicked:
            addInteraction(.fullScreenIntent)
        case .backgroundWorkPermissionClicked:
            addInteraction(.backgroundWork)

        case .cameraPermissionDeniedDialogVisible(let visible):
            stateBox.update { current in
                var next = current
                next.isCameraPermissionDeniedDialogVisible = visible
                return next
            }

        case .notificationsPermissionDeniedDialogVisible(let visible):
            stateBox.update { current in
                var next = current
                next.isNotificationsPermissionDeniedDialogVisible = visible
                return next
            }

        case .goToApplicationSettingsClicked:
            stateBox.update {
                var next = $0
                next.isCameraPermissionDeniedDialogVisible = false
                next.isNotificationsPermissionDeniedDialogVisible = false
                return next
            }

        case .letsGoClicked:
            userDataRepository.setIntroductionFinished(finished: true)
            backendEventsBox.value = .onboardingFinished
            onBackendEvent?(.onboardingFinished)
        }
    }

    private func addInteraction(_ key: PermissionsPagePermissionKey) {
        stateBox.update { current in
            var next = current
            next.interactedPermissions.insert(key)
            next.areAllRequiredPermissionsHandled = current.permissionsRequiringInteraction.allSatisfy {
                next.interactedPermissions.contains($0)
            }
            return next
        }
    }

    private func recomputePermissionsRequiringInteraction() {
        stateBox.update { current in
            let notificationsEffective = current.notificationsPermissionVisible
                ? current.notificationsPermissionGranted
                : true

            var requiring = Set<PermissionsPagePermissionKey>()
            if !current.cameraPermissionGranted {
                requiring.insert(.camera)
            }
            if current.alarmsPermissionVisible && !current.alarmsPermissionGranted {
                requiring.insert(.alarms)
            }
            if current.notificationsPermissionVisible && !notificationsEffective {
                requiring.insert(.notifications)
            }
            if current.fullScreenIntentPermissionVisible && !current.fullScreenIntentPermissionGranted {
                requiring.insert(.fullScreenIntent)
            }
            if !current.backgroundWorkPermissionGranted {
                requiring.insert(.backgroundWork)
            }

            let newInteracted = current.interactedPermissions.intersection(requiring)
            var next = current
            next.permissionsRequiringInteraction = requiring
            next.interactedPermissions = newInteracted
            next.areAllRequiredPermissionsHandled = requiring.allSatisfy { newInteracted.contains($0) }
            return next
        }
    }
}

// MARK: - Dependency Container

public final class AppContainer {
    public let database: QRAlarmDatabase
    public let alarmsRepository: AlarmsRepository
    public let codesRepository: CodesRepository
    public let userDataRepository: UserDataRepository
    public let alarmRingtoneStorage: AlarmRingtoneStorage
    public let alarmScheduler: AlarmScheduler
    public let alarmNotifier: AlarmNotifier
    public let alarmRingingState: AlarmServiceRingingState
    public let alarmMuteController: AlarmMuteController
    public let alarmVolumeController: AlarmVolumeController
    public let alarmSaveMarker: AlarmSaveMarker
    public let clock: Clock
    public let backupRepository: BackupRepository
    public let backupCodec: BackupCodec

    // Use cases
    public let setAlarm: SetAlarm
    public let disableAlarm: DisableAlarm
    public let snoozeAlarm: SnoozeAlarm
    public let advanceAlarmToNextOccurrence: AdvanceAlarmToNextOccurrence
    public let dismissAlarm: DismissAlarm
    public let startAlarmRinging: StartAlarmRinging
    public let stopAlarmRinging: StopAlarmRinging
    public let handleEarlyStoppedAlarm: HandleEarlyStoppedAlarm
    public let rescheduleAlarms: RescheduleAlarms
    public let setNextAlarmSkipped: SetNextAlarmSkipped
    public let getNextAlarm: GetNextAlarm
    public let canManipulateAlarm: CanManipulateAlarm
    public let addOrEditAlarm: AddOrEditAlarm
    public let copyAlarm: CopyAlarm
    public let deleteAlarm: DeleteAlarm
    public let migrateCustomRingtones: MigrateCustomRingtonesToDeviceProtectedStorage
    public let resetUnavailableEmergencyRequiredMatches: ResetUnavailableEmergencyRequiredMatches
    public let shouldShowWhatsNew: ShouldShowWhatsNew
    public let createBackup: CreateBackup
    public let restoreBackup: RestoreBackup
    public let alarmScheduleCalculator: AlarmScheduleCalculator
    public let alarmDraftMapper: AlarmDraftMapper
    public let alarmWrapperMapper: AlarmWrapperMapper
    public let requiredPermissionsGate: RequiredPermissionsGate
    public let deliveryValidator: AlarmDeliveryValidator
    public let ringtonePreviewController: RingtonePreviewController
    public let ringingSessionFactory: RingingSession.Factory
    public let qrCodeGenerator: QRCodeGenerator

    public init(
        database: QRAlarmDatabase,
        clock: Clock = SystemClock(),
        alarmScheduler: AlarmScheduler? = nil,
        alarmNotifier: AlarmNotifier? = nil,
        alarmRingtoneStorage: AlarmRingtoneStorage? = nil,
        alarmRingtonePlayer: AlarmRingtonePlayer? = nil,
        backupCodec: BackupCodec? = nil
    ) {
        self.database = database
        self.clock = clock
        let alarmsDao = SQLiteAlarmsDao(database: database)
        let codesDao = SQLiteCodesDao(database: database)

        let userDataRepo = SQLiteUserDataRepository(database: database)
        self.userDataRepository = userDataRepo

        let alarmsRepo = SQLiteAlarmsRepository(alarmsDao: alarmsDao, codesDao: codesDao)
        self.alarmsRepository = alarmsRepo

        let codesRepo = SQLiteCodesRepository(codesDao: codesDao, preferences: userDataRepo)
        self.codesRepository = codesRepo

        let ringtoneStorage = alarmRingtoneStorage ?? FileAlarmRingtoneStorage()
        self.alarmRingtoneStorage = ringtoneStorage

        let scheduler = alarmScheduler ?? UNAlarmScheduler(clock: clock)
        self.alarmScheduler = scheduler

        let notifier = alarmNotifier ?? UNAlarmNotifier(timeZone: clock.timeZone)
        self.alarmNotifier = notifier

        self.alarmRingingState = AlarmServiceRingingState()
        self.alarmMuteController = AlarmMuteController()
        self.alarmVolumeController = AlarmVolumeController()
        self.alarmSaveMarker = AlarmSaveMarker()

        let backupRepo = SQLiteBackupRepository(alarmsDao: alarmsDao, codesDao: codesDao)
        self.backupRepository = backupRepo

        let codec = backupCodec ?? ZipBackupCodec(appInfo: AppInfo(), clock: clock)
        self.backupCodec = codec

        let setAlarmUC = SetAlarm(
            alarmScheduler: scheduler,
            alarmNotifier: notifier,
            alarmsRepository: alarmsRepo,
            clock: clock
        )
        self.setAlarm = setAlarmUC

        let disableUC = DisableAlarm(alarmScheduler: scheduler, alarmsRepository: alarmsRepo)
        self.disableAlarm = disableUC

        let snoozeUC = SnoozeAlarm(
            alarmScheduler: scheduler,
            alarmNotifier: notifier,
            alarmsRepository: alarmsRepo,
            clock: clock
        )
        self.snoozeAlarm = snoozeUC

        let advanceUC = AdvanceAlarmToNextOccurrence(
            alarmsRepository: alarmsRepo,
            setAlarm: setAlarmUC,
            disableAlarm: disableUC
        )
        self.advanceAlarmToNextOccurrence = advanceUC

        self.dismissAlarm = DismissAlarm(
            alarmsRepository: alarmsRepo,
            disableAlarm: disableUC,
            advanceAlarmToNextOccurrence: advanceUC,
            userDataRepository: userDataRepo
        )

        self.startAlarmRinging = StartAlarmRinging(
            alarmsRepository: alarmsRepo,
            advanceAlarmToNextOccurrence: advanceUC
        )
        self.stopAlarmRinging = StopAlarmRinging(
            alarmsRepository: alarmsRepo,
            alarmScheduler: scheduler
        )
        self.handleEarlyStoppedAlarm = HandleEarlyStoppedAlarm(
            alarmsRepository: alarmsRepo,
            advanceAlarmToNextOccurrence: advanceUC
        )
        self.rescheduleAlarms = RescheduleAlarms(
            alarmsRepository: alarmsRepo,
            alarmScheduler: scheduler,
            alarmNotifier: notifier,
            userDataRepository: userDataRepo,
            setAlarm: setAlarmUC,
            disableAlarm: disableUC,
            snoozeAlarm: snoozeUC,
            advanceAlarmToNextOccurrence: advanceUC,
            clock: clock
        )
        self.setNextAlarmSkipped = SetNextAlarmSkipped(
            alarmsRepository: alarmsRepo,
            alarmScheduler: scheduler,
            rescheduleAlarms: rescheduleAlarms
        )
        self.getNextAlarm = GetNextAlarm(alarmsRepository: alarmsRepo)
        self.canManipulateAlarm = CanManipulateAlarm(alarmsRepository: alarmsRepo, clock: clock)
        self.addOrEditAlarm = AddOrEditAlarm(
            alarmsRepository: alarmsRepo,
            codesRepository: codesRepo,
            alarmRingtoneStorage: ringtoneStorage
        )
        self.copyAlarm = CopyAlarm(
            alarmsRepository: alarmsRepo,
            alarmRingtoneStorage: ringtoneStorage
        )
        self.deleteAlarm = DeleteAlarm(
            alarmsRepository: alarmsRepo,
            codesRepository: codesRepo,
            alarmScheduler: scheduler,
            alarmRingtoneStorage: ringtoneStorage
        )
        self.migrateCustomRingtones = MigrateCustomRingtonesToDeviceProtectedStorage(
            alarmsRepository: alarmsRepo,
            alarmRingtoneStorage: ringtoneStorage
        )
        self.resetUnavailableEmergencyRequiredMatches = ResetUnavailableEmergencyRequiredMatches(
            userDataRepository: userDataRepo
        )
        self.shouldShowWhatsNew = ShouldShowWhatsNew(userDataRepository: userDataRepo)
        self.createBackup = CreateBackup(
            backupRepository: backupRepo,
            codesRepository: codesRepo,
            userDataRepository: userDataRepo,
            alarmRingtoneStorage: ringtoneStorage,
            backupCodec: codec
        )
        self.restoreBackup = RestoreBackup(
            backupRepository: backupRepo,
            alarmsRepository: alarmsRepo,
            codesRepository: codesRepo,
            userDataRepository: userDataRepo,
            alarmRingtoneStorage: ringtoneStorage,
            alarmScheduler: scheduler,
            backupCodec: codec
        )

        self.alarmScheduleCalculator = AlarmScheduleCalculator(clock: clock)
        self.alarmDraftMapper = AlarmDraftMapper(
            alarmScheduleCalculator: alarmScheduleCalculator,
            clock: clock
        )
        self.alarmWrapperMapper = AlarmWrapperMapper(
            canManipulateAlarm: canManipulateAlarm,
            clock: clock
        )
        self.requiredPermissionsGate = RequiredPermissionsGate(alarmScheduler: scheduler)
        self.deliveryValidator = AlarmDeliveryValidator(clock: clock)

        let player = alarmRingtonePlayer ?? AVAudioAlarmRingtonePlayer()
        self.ringtonePreviewController = RingtonePreviewController(alarmRingtonePlayer: player)
        self.ringingSessionFactory = RingingSession.Factory(
            playerFactory: { alarmRingtonePlayer ?? AVAudioAlarmRingtonePlayer() },
            alarmMuteController: alarmMuteController,
            alarmVolumeController: alarmVolumeController
        )
        self.qrCodeGenerator = QRCodeGenerator()
    }

    public static func makeInMemory(clock: Clock = FixedClock(date: Date())) -> AppContainer {
        let db = try! QRAlarmDatabase(inMemory: true)
        return AppContainer(
            database: db,
            clock: clock,
            alarmScheduler: MockAlarmScheduler(),
            alarmNotifier: MockAlarmNotifier(),
            alarmRingtoneStorage: FileAlarmRingtoneStorage(
                storageDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("qralarm_test_ringtones_\(UUID().uuidString)"),
                legacyDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("qralarm_test_legacy_\(UUID().uuidString)")
            ),
            alarmRingtonePlayer: AVAudioAlarmRingtonePlayer(),
            backupCodec: ZipBackupCodec(appInfo: AppInfo(), clock: clock)
        )
    }
}
