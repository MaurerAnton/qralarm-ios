// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Combine

// MARK: - Permissions Dialog State & Gate

public struct PermissionsDialogState: Equatable, Sendable {
    public var isVisible: Bool
    public var cameraPermissionState: Bool?
    public var notificationsPermissionState: Bool?
    public var alarmsPermissionState: Bool?
    public var fullScreenIntentPermissionState: Bool?

    public init(
        isVisible: Bool = false,
        cameraPermissionState: Bool? = nil,
        notificationsPermissionState: Bool? = nil,
        alarmsPermissionState: Bool? = nil,
        fullScreenIntentPermissionState: Bool? = nil
    ) {
        self.isVisible = isVisible
        self.cameraPermissionState = cameraPermissionState
        self.notificationsPermissionState = notificationsPermissionState
        self.alarmsPermissionState = alarmsPermissionState
        self.fullScreenIntentPermissionState = fullScreenIntentPermissionState
    }

    public var areAllPermissionsGranted: Bool {
        (cameraPermissionState ?? true) &&
        (notificationsPermissionState ?? true) &&
        (alarmsPermissionState ?? true) &&
        (fullScreenIntentPermissionState ?? true)
    }
}

public final class RequiredPermissionsGate {
    public enum Decision: Equatable, Sendable {
        case proceed
        case showDialog(PermissionsDialogState)
    }

    private let alarmScheduler: AlarmScheduler

    public init(alarmScheduler: AlarmScheduler) {
        self.alarmScheduler = alarmScheduler
    }

    public func evaluate(
        dialogState: PermissionsDialogState,
        isCameraPermissionGranted: Bool,
        isNotificationsPermissionGranted: Bool,
        isCameraPermissionRequired: Bool
    ) -> Decision {
        if dialogState.isVisible {
            if dialogState.areAllPermissionsGranted {
                return .proceed
            }
            var updated = dialogState
            if dialogState.cameraPermissionState != nil {
                updated.cameraPermissionState = isCameraPermissionGranted
            }
            if dialogState.notificationsPermissionState != nil {
                updated.notificationsPermissionState = isNotificationsPermissionGranted
            }
            if dialogState.alarmsPermissionState != nil {
                updated.alarmsPermissionState = alarmScheduler.canScheduleExactAlarms()
            }
            if dialogState.fullScreenIntentPermissionState != nil {
                updated.fullScreenIntentPermissionState = alarmScheduler.canUseFullScreenIntent()
            }
            if updated.areAllPermissionsGranted {
                return .proceed
            }
            return .showDialog(updated)
        }

        let isCameraMissing = isCameraPermissionRequired && !isCameraPermissionGranted
        let isNotificationsMissing = !isNotificationsPermissionGranted
        let isAlarmsMissing = !alarmScheduler.canScheduleExactAlarms()
        let isFullScreenIntentMissing = !alarmScheduler.canUseFullScreenIntent()

        if !isCameraMissing && !isNotificationsMissing && !isAlarmsMissing && !isFullScreenIntentMissing {
            return .proceed
        }

        return .showDialog(
            PermissionsDialogState(
                isVisible: true,
                cameraPermissionState: isCameraMissing ? false : nil,
                notificationsPermissionState: isNotificationsMissing ? false : nil,
                alarmsPermissionState: isAlarmsMissing ? false : nil,
                fullScreenIntentPermissionState: isFullScreenIntentMissing ? false : nil
            )
        )
    }
}

// MARK: - Home ViewModel Models & Mapper

public struct AlarmWrapper: Equatable, Hashable, Identifiable, Sendable {
    public struct SkipNextAlarmConfig: Equatable, Hashable, Sendable {
        public var isSkippingSupported: Bool
        public var isSkippingNextAlarm: Bool

        public init(isSkippingSupported: Bool = false, isSkippingNextAlarm: Bool = false) {
            self.isSkippingSupported = isSkippingSupported
            self.isSkippingNextAlarm = isSkippingNextAlarm
        }
    }

    public let alarmId: Int64
    public let alarmHourOfDay: Int
    public let alarmMinute: Int
    public let alarmLabel: String?
    public let nextAlarmTimeInMillis: Int64
    public let alarmRepeatingScheduleWrapper: AlarmRepeatingScheduleWrapper
    public let isAlarmEnabled: Bool
    public let isCodeEnabled: Bool
    public let skipNextAlarmConfig: SkipNextAlarmConfig
    public let isEmergencyAvailable: Bool

    public var id: Int64 { alarmId }

    public init(
        alarmId: Int64,
        alarmHourOfDay: Int,
        alarmMinute: Int,
        alarmLabel: String?,
        nextAlarmTimeInMillis: Int64,
        alarmRepeatingScheduleWrapper: AlarmRepeatingScheduleWrapper,
        isAlarmEnabled: Bool,
        isCodeEnabled: Bool,
        skipNextAlarmConfig: SkipNextAlarmConfig,
        isEmergencyAvailable: Bool
    ) {
        self.alarmId = alarmId
        self.alarmHourOfDay = alarmHourOfDay
        self.alarmMinute = alarmMinute
        self.alarmLabel = alarmLabel
        self.nextAlarmTimeInMillis = nextAlarmTimeInMillis
        self.alarmRepeatingScheduleWrapper = alarmRepeatingScheduleWrapper
        self.isAlarmEnabled = isAlarmEnabled
        self.isCodeEnabled = isCodeEnabled
        self.skipNextAlarmConfig = skipNextAlarmConfig
        self.isEmergencyAvailable = isEmergencyAvailable
    }
}

public final class AlarmWrapperMapper {
    private let canManipulateAlarm: CanManipulateAlarm
    private let clock: Clock

    public init(canManipulateAlarm: CanManipulateAlarm, clock: Clock) {
        self.canManipulateAlarm = canManipulateAlarm
        self.clock = clock
    }

    public func toAlarmWrappers(alarms: [Alarm]) -> [AlarmWrapper] {
        alarms
            .compactMap { toAlarmWrapper(alarm: $0) }
            .sorted { lhs, rhs in
                if lhs.alarmHourOfDay != rhs.alarmHourOfDay {
                    return lhs.alarmHourOfDay < rhs.alarmHourOfDay
                }
                if lhs.alarmMinute != rhs.alarmMinute {
                    return lhs.alarmMinute < rhs.alarmMinute
                }
                return lhs.alarmId < rhs.alarmId
            }
    }

    private func toAlarmWrapper(alarm: Alarm) -> AlarmWrapper? {
        guard let scheduleWrapper = convertAlarmRepeatingMode(alarm.repeatingMode) else {
            return nil
        }

        let nowMillis = clock.millis()
        let isSkippingSupported = scheduleWrapper.alarmRepeatingMode != .onlyOnce && alarm.isAlarmEnabled
        let isSkippingNext = alarm.isSkippingNextAlarm(nowMillis: nowMillis)
        let isEmergencyAvailable = alarm.isEmergencyTaskEnabled && !canManipulateAlarm.invoke(alarmId: alarm.alarmId)

        return AlarmWrapper(
            alarmId: alarm.alarmId,
            alarmHourOfDay: alarm.alarmHourOfDay,
            alarmMinute: alarm.alarmMinute,
            alarmLabel: alarm.alarmLabel,
            nextAlarmTimeInMillis: alarm.nextAlarmTimeInMillis,
            alarmRepeatingScheduleWrapper: scheduleWrapper,
            isAlarmEnabled: alarm.isAlarmEnabled,
            isCodeEnabled: alarm.isUsingCode,
            skipNextAlarmConfig: AlarmWrapper.SkipNextAlarmConfig(
                isSkippingSupported: isSkippingSupported,
                isSkippingNextAlarm: isSkippingNext
            ),
            isEmergencyAvailable: isEmergencyAvailable
        )
    }
}

// MARK: - HomeScreenState & HomeViewModel

public struct HomeScreenState: Equatable {
    public struct DeleteAlarmDialogState: Equatable {
        public var isVisible: Bool
        public var alarmId: Int64?

        public init(isVisible: Bool = false, alarmId: Int64? = nil) {
            self.isVisible = isVisible
            self.alarmId = alarmId
        }
    }

    public struct UpcomingAlarmMessage: Equatable {
        public var alarmContentHash: Int
        public var alarmId: Int64
        public var daysHoursAndMinutesUntilAlarm: (days: Int, hours: Int, minutes: Int)

        public static func == (lhs: UpcomingAlarmMessage, rhs: UpcomingAlarmMessage) -> Bool {
            lhs.alarmContentHash == rhs.alarmContentHash &&
            lhs.alarmId == rhs.alarmId &&
            lhs.daysHoursAndMinutesUntilAlarm.days == rhs.daysHoursAndMinutesUntilAlarm.days &&
            lhs.daysHoursAndMinutesUntilAlarm.hours == rhs.daysHoursAndMinutesUntilAlarm.hours &&
            lhs.daysHoursAndMinutesUntilAlarm.minutes == rhs.daysHoursAndMinutesUntilAlarm.minutes
        }
    }

    public var isLoading: Bool = true
    public var activeAlarmWrappers: [AlarmWrapper] = []
    public var nonActiveAlarmWrappers: [AlarmWrapper] = []
    public var permissionsDialogState: PermissionsDialogState = PermissionsDialogState()
    public var isNotificationsPermissionDeniedDialogVisible: Bool = false
    public var isCameraPermissionDeniedDialogVisible: Bool = false
    public var isOptimizationGuideDialogVisible: Bool = false
    public var isAlarmMissedDialogVisible: Bool = false
    public var deleteAlarmDialogState: DeleteAlarmDialogState = DeleteAlarmDialogState()
    public var upcomingAlarmMessage: UpcomingAlarmMessage? = nil

    public init() {}
}

public enum HomeScreenBackendEvent: Equatable {
    case redirectToAddEditAlarm(alarmId: Int64? = nil)
    case canNotEditAlarm
    case canNotDisableAlarm(alarmId: Int64)
}

public enum HomeScreenUserEvent: Equatable {
    case menuClicked
    case addNewAlarm
    case editAlarmClicked(alarmId: Int64)
    case alarmEnabledChangeClicked(alarmId: Int64?, enabled: Bool, fromSnackbar: Bool = false, cameraPermissionStatus: Bool = true, notificationsPermissionStatus: Bool = true)
    case hideMissingPermissionsDialog
    case notificationsPermissionDeniedDialogVisible(isVisible: Bool)
    case cameraPermissionDeniedDialogVisible(isVisible: Bool)
    case optimizationGuideDialogVisible(isVisible: Bool)
    case alarmMissedDialogVisible(isVisible: Bool)
    case tryDeleteAlarm(alarmId: Int64)
    case hideDeleteAlarmDialog
    case deleteAlarm(alarmId: Int64)
    case skipNextAlarmChanged(alarmId: Int64, skip: Bool)
    case copyAlarm(alarmId: Int64)
    case upcomingAlarmMessageShown(alarmContentHash: Int)
    case emergencyClicked(alarmId: Int64)
}

public final class HomeViewModel {
    public let stateBox = ObservableBox(HomeScreenState())
    public let backendEventsBox = ObservableBox<HomeScreenBackendEvent?>(nil)
    public var onBackendEvent: ((HomeScreenBackendEvent) -> Void)?

    private let alarmsRepository: AlarmsRepository
    private let userDataRepository: UserDataRepository
    private let setAlarm: SetAlarm
    private let setNextAlarmSkipped: SetNextAlarmSkipped
    private let disableAlarm: DisableAlarm
    private let canManipulateAlarm: CanManipulateAlarm
    private let deleteAlarm: DeleteAlarm
    private let copyAlarm: CopyAlarm
    private let alarmSaveMarker: AlarmSaveMarker
    private let requiredPermissionsGate: RequiredPermissionsGate
    private let alarmWrapperMapper: AlarmWrapperMapper
    private let clock: Clock

    private var isTogglingAlarm = false
    private var alarmIdAwaitingPermissions: Int64?
    private var cancellables = Set<AnyCancellable>()
    private var isObservingSavedAlarmAnimation = true

    public var state: HomeScreenState {
        stateBox.value
    }

    public init(
        alarmsRepository: AlarmsRepository,
        userDataRepository: UserDataRepository,
        setAlarm: SetAlarm,
        setNextAlarmSkipped: SetNextAlarmSkipped,
        disableAlarm: DisableAlarm,
        canManipulateAlarm: CanManipulateAlarm,
        deleteAlarm: DeleteAlarm,
        copyAlarm: CopyAlarm,
        alarmSaveMarker: AlarmSaveMarker,
        requiredPermissionsGate: RequiredPermissionsGate,
        alarmWrapperMapper: AlarmWrapperMapper,
        clock: Clock
    ) {
        self.alarmsRepository = alarmsRepository
        self.userDataRepository = userDataRepository
        self.setAlarm = setAlarm
        self.setNextAlarmSkipped = setNextAlarmSkipped
        self.disableAlarm = disableAlarm
        self.canManipulateAlarm = canManipulateAlarm
        self.deleteAlarm = deleteAlarm
        self.copyAlarm = copyAlarm
        self.alarmSaveMarker = alarmSaveMarker
        self.requiredPermissionsGate = requiredPermissionsGate
        self.alarmWrapperMapper = alarmWrapperMapper
        self.clock = clock

        subscribeToRepositories()
        refreshInitialState()
    }

    private func subscribeToRepositories() {
        alarmsRepository.getAllAlarmsPublisher()
            .sink { [weak self] allAlarms in
                self?.handleAlarmsUpdate(allAlarms)
            }
            .store(in: &cancellables)

        userDataRepository.isAlarmMissedDetectedPublisher
            .sink { [weak self] missed in
                if missed {
                    self?.stateBox.update { current in
                        var next = current
                        next.isAlarmMissedDialogVisible = true
                        return next
                    }
                }
            }
            .store(in: &cancellables)

        if userDataRepository.optimizationGuideState != .hasBeenSeen {
            userDataRepository.optimizationGuideStatePublisher
                .sink { [weak self] guideState in
                    self?.stateBox.update { current in
                        var next = current
                        next.isOptimizationGuideDialogVisible = (guideState == .shouldBeSeen)
                        return next
                    }
                }
                .store(in: &cancellables)
        }
    }

    public func refreshInitialState() {
        let guideState = userDataRepository.optimizationGuideState
        if guideState != .hasBeenSeen && guideState == .shouldBeSeen {
            stateBox.update { current in
                var next = current
                next.isOptimizationGuideDialogVisible = true
                return next
            }
        }
        handleAlarmsUpdate(alarmsRepository.getAllAlarms())
    }

    private func handleAlarmsUpdate(_ allAlarms: [Alarm]) {
        let newlyEnabledAlarm: Alarm?
        if let savedAlarm = alarmSaveMarker.consume() {
            newlyEnabledAlarm = findNewlyEnabledAlarm(allAlarms: allAlarms, savedAlarm: savedAlarm)
        } else {
            newlyEnabledAlarm = nil
        }

        let active = allAlarms.filter { $0.isAlarmEnabled }
        let nonActive = allAlarms.filter { !$0.isAlarmEnabled }
        let activeWrappers = alarmWrapperMapper.toAlarmWrappers(alarms: active)
        let nonActiveWrappers = alarmWrapperMapper.toAlarmWrappers(alarms: nonActive)
        let newMessage = newlyEnabledAlarm.map { getUpcomingAlarmMessage(alarm: $0) }

        stateBox.update { currentState in
            var updated = currentState
            updated.isLoading = false
            updated.activeAlarmWrappers = activeWrappers
            updated.nonActiveAlarmWrappers = nonActiveWrappers
            if let newMessage {
                updated.upcomingAlarmMessage = newMessage
            }
            return updated
        }
    }

    private func findNewlyEnabledAlarm(
        allAlarms: [Alarm],
        savedAlarm: AlarmSaveMarker.SavedAlarm
    ) -> Alarm? {
        switch savedAlarm {
        case .new:
            let previousIds = Set((state.activeAlarmWrappers + state.nonActiveAlarmWrappers).map(\.alarmId))
            return allAlarms.first { !previousIds.contains($0.alarmId) && $0.isAlarmEnabled }
        case .existing(let alarmId):
            return allAlarms.first { $0.alarmId == alarmId && $0.isAlarmEnabled }
        }
    }

    private func getUpcomingAlarmMessage(alarm: Alarm) -> HomeScreenState.UpcomingAlarmMessage {
        let tuple = TimeFormatting.getDaysHoursAndMinutesUntilAlarm(
            alarmTimeInMillis: alarm.nextAlarmTimeInMillis,
            currentTimeInMillis: clock.millis()
        )
        return HomeScreenState.UpcomingAlarmMessage(
            alarmContentHash: alarm.contentHash,
            alarmId: alarm.alarmId,
            daysHoursAndMinutesUntilAlarm: tuple
        )
    }

    private func emit(_ event: HomeScreenBackendEvent) {
        backendEventsBox.value = event
        onBackendEvent?(event)
    }

    public func onEvent(_ event: HomeScreenUserEvent) {
        switch event {
        case .menuClicked:
            break

        case .addNewAlarm:
            emit(.redirectToAddEditAlarm(alarmId: nil))

        case .editAlarmClicked(let alarmId):
            if canManipulateAlarm.invoke(alarmId: alarmId) {
                emit(.redirectToAddEditAlarm(alarmId: alarmId))
            } else {
                emit(.canNotEditAlarm)
            }

        case .alarmEnabledChangeClicked(let alarmId, let enabled, let ignoreCancelLock, let camStatus, let notifStatus):
            if !enabled {
                guard let alarmId else { return }
                if ignoreCancelLock || canManipulateAlarm.invoke(alarmId: alarmId) {
                    toggleAlarm(alarmId: alarmId, enabled: false)
                } else {
                    emit(.canNotDisableAlarm(alarmId: alarmId))
                }
                return
            }

            if let alarmId {
                alarmIdAwaitingPermissions = alarmId
            } else if alarmIdAwaitingPermissions == nil {
                stateBox.update { current in
                    var next = current
                    next.permissionsDialogState = PermissionsDialogState()
                    return next
                }
                return
            }

            let isCodeEnabled = state.nonActiveAlarmWrappers
                .first { $0.alarmId == alarmId }?.isCodeEnabled ?? false

            // If re-evaluating an existing visible dialog, keep cameraPermissionState check accurate.
            let decision = requiredPermissionsGate.evaluate(
                dialogState: state.permissionsDialogState,
                isCameraPermissionGranted: camStatus,
                isNotificationsPermissionGranted: notifStatus,
                isCameraPermissionRequired: isCodeEnabled
            )

            switch decision {
            case .proceed:
                if let alarmId = alarmIdAwaitingPermissions {
                    toggleAlarm(alarmId: alarmId, enabled: true)
                }
                stateBox.update { current in
                    var next = current
                    next.permissionsDialogState = PermissionsDialogState()
                    return next
                }
            case .showDialog(let dialogState):
                stateBox.update { current in
                    var next = current
                    next.permissionsDialogState = dialogState
                    return next
                }
            }

        case .hideMissingPermissionsDialog:
            stateBox.update { current in
                var next = current
                next.permissionsDialogState = PermissionsDialogState()
                return next
            }

        case .notificationsPermissionDeniedDialogVisible(let visible):
            stateBox.update { current in
                var next = current
                next.isNotificationsPermissionDeniedDialogVisible = visible
                return next
            }

        case .cameraPermissionDeniedDialogVisible(let visible):
            stateBox.update { current in
                var next = current
                next.isCameraPermissionDeniedDialogVisible = visible
                return next
            }

        case .optimizationGuideDialogVisible(let visible):
            stateBox.update { current in
                var next = current
                next.isOptimizationGuideDialogVisible = visible
                return next
            }

        case .alarmMissedDialogVisible(let visible):
            userDataRepository.setAlarmMissedDetected(detected: false)
            stateBox.update { current in
                var next = current
                next.isAlarmMissedDialogVisible = visible
                return next
            }

        case .tryDeleteAlarm(let alarmId):
            if canManipulateAlarm.invoke(alarmId: alarmId) {
                stateBox.update { current in
                    var next = current
                    next.deleteAlarmDialogState = HomeScreenState.DeleteAlarmDialogState(
                        isVisible: true,
                        alarmId: alarmId
                    )
                    return next
                }
            } else {
                emit(.canNotEditAlarm)
            }

        case .hideDeleteAlarmDialog:
            stateBox.update { current in
                var next = current
                next.deleteAlarmDialogState = HomeScreenState.DeleteAlarmDialogState(isVisible: false)
                return next
            }

        case .deleteAlarm(let alarmId):
            deleteAlarm.invoke(alarmId: alarmId)
            stateBox.update { current in
                var updated = current
                updated.deleteAlarmDialogState = HomeScreenState.DeleteAlarmDialogState(isVisible: false)
                if updated.upcomingAlarmMessage?.alarmId == alarmId {
                    updated.upcomingAlarmMessage = nil
                }
                return updated
            }

        case .skipNextAlarmChanged(let alarmId, let skip):
            if canManipulateAlarm.invoke(alarmId: alarmId) {
                setNextAlarmSkipped.invoke(alarmId: alarmId, skipped: skip)
            } else {
                emit(.canNotEditAlarm)
            }

        case .copyAlarm(let alarmId):
            copyAlarm.invoke(alarmId: alarmId)

        case .upcomingAlarmMessageShown(let alarmContentHash):
            stateBox.update { current in
                var updated = current
                if updated.upcomingAlarmMessage?.alarmContentHash == alarmContentHash {
                    updated.upcomingAlarmMessage = nil
                }
                return updated
            }

        case .emergencyClicked:
            break
        }
    }

    private func toggleAlarm(alarmId: Int64, enabled: Bool) {
        if isTogglingAlarm { return }
        isTogglingAlarm = true
        alarmIdAwaitingPermissions = nil
        defer { isTogglingAlarm = false }

        var setAlarmResult: SetAlarm.Result?
        if enabled {
            try? alarmsRepository.setSkipNextAlarm(alarmId: alarmId, skip: false)
            setAlarmResult = setAlarm.invoke(alarmId: alarmId, isReschedulingMissedAlarm: false)
        } else {
            disableAlarm.invoke(alarmId: alarmId)
            stateBox.update { current in
                var updated = current
                if updated.upcomingAlarmMessage?.alarmId == alarmId {
                    updated.upcomingAlarmMessage = nil
                }
                return updated
            }
        }

        if case .success = setAlarmResult, let alarm = alarmsRepository.getAlarm(alarmId: alarmId) {
            let msg = getUpcomingAlarmMessage(alarm: alarm)
            stateBox.update { current in
                var next = current
                next.upcomingAlarmMessage = msg
                return next
            }
        }
    }
}

// MARK: - AlarmDraftHandle & AddEditAlarmFlowViewModel

public protocol AlarmDraftHandle: AnyObject {
    var draft: AlarmDraft { get }
    var draftPublisher: AnyPublisher<AlarmDraft, Never> { get }
    var isLoading: Bool { get }
    var isLoadingPublisher: AnyPublisher<Bool, Never> { get }
    var previouslySavedCodes: [Code] { get }
    var previouslySavedCodesPublisher: AnyPublisher<[Code], Never> { get }
    var hasUnsavedChanges: Bool { get set }
    var isRestoredFromSavedState: Bool { get }
    func updateDraft(countsAsUnsavedChange: Bool, transform: (AlarmDraft) -> AlarmDraft)
}

public final class AddEditAlarmFlowViewModel: AlarmDraftHandle {
    private let idOfAlarmToEdit: Int64
    private let alarmRingtonePlayer: AlarmRingtonePlayer
    private let alarmsRepository: AlarmsRepository
    private let codesRepository: CodesRepository
    private let alarmDraftMapper: AlarmDraftMapper

    private let draftBox: ObservableBox<AlarmDraft>
    private let isLoadingBox: ObservableBox<Bool>
    private let previouslySavedCodesBox: ObservableBox<[Code]>
    public var hasUnsavedChanges: Bool = false
    public let isRestoredFromSavedState: Bool

    public init(
        idOfAlarmToEdit: Int64,
        alarmRingtonePlayer: AlarmRingtonePlayer,
        alarmsRepository: AlarmsRepository,
        codesRepository: CodesRepository,
        alarmDraftMapper: AlarmDraftMapper,
        restoredDraft: AlarmDraft? = nil,
        restoredCodes: [Code]? = nil
    ) {
        self.idOfAlarmToEdit = idOfAlarmToEdit
        self.alarmRingtonePlayer = alarmRingtonePlayer
        self.alarmsRepository = alarmsRepository
        self.codesRepository = codesRepository
        self.alarmDraftMapper = alarmDraftMapper

        if let restoredDraft {
            self.draftBox = ObservableBox(restoredDraft)
            self.previouslySavedCodesBox = ObservableBox(restoredCodes ?? [])
            self.isLoadingBox = ObservableBox(false)
            self.isRestoredFromSavedState = true
        } else {
            self.draftBox = ObservableBox(AlarmDraft())
            self.previouslySavedCodesBox = ObservableBox([])
            self.isLoadingBox = ObservableBox(true)
            self.isRestoredFromSavedState = false
            loadDraft()
        }
    }

    public var draft: AlarmDraft { draftBox.value }
    public var draftPublisher: AnyPublisher<AlarmDraft, Never> { draftBox.publisher }
    public var isLoading: Bool { isLoadingBox.value }
    public var isLoadingPublisher: AnyPublisher<Bool, Never> { isLoadingBox.publisher }
    public var previouslySavedCodes: [Code] { previouslySavedCodesBox.value }
    public var previouslySavedCodesPublisher: AnyPublisher<[Code], Never> { previouslySavedCodesBox.publisher }

    public func updateDraft(countsAsUnsavedChange: Bool, transform: (AlarmDraft) -> AlarmDraft) {
        let current = draftBox.value
        let newDraft = transform(current)
        let hasChanged = newDraft != current
        if hasChanged {
            draftBox.value = newDraft
        }
        if countsAsUnsavedChange && hasChanged {
            hasUnsavedChanges = true
        }
    }

    private func loadDraft() {
        let codes = codesRepository.getCodes()
        previouslySavedCodesBox.value = codes

        if idOfAlarmToEdit == 0 {
            let updated = alarmDraftMapper.withNewAlarm(currentDraft: draftBox.value)
            draftBox.value = updated
        } else if let alarm = alarmsRepository.getAlarm(alarmId: idOfAlarmToEdit),
                  let wrapper = convertAlarmRepeatingMode(alarm.repeatingMode) {
            let isSystemDefaultAvailable = alarmRingtonePlayer.isSystemDefaultAlarmRingtoneAvailable()
            let updated = alarmDraftMapper.withExistingAlarm(
                currentDraft: draftBox.value,
                alarm: alarm,
                alarmRepeatingScheduleWrapper: wrapper,
                isSystemDefaultAlarmRingtoneAvailable: isSystemDefaultAvailable
            )
            draftBox.value = updated
        }
        isLoadingBox.value = false
    }
}

// MARK: - AddEditAlarmState & ViewModel

public struct AddEditAlarmUiState: Equatable {
    public struct EditCodeNameDialogState: Equatable {
        public var isVisible: Bool
        public var initialCodeName: String?

        public init(isVisible: Bool = false, initialCodeName: String? = nil) {
            self.isVisible = isVisible
            self.initialCodeName = initialCodeName
        }
    }

    public var isLoading: Bool = true
    public var isEditingExistingAlarm: Bool = false
    public var availableRingtones: [Alarm.Ringtone] = Alarm.Ringtone.allCases
    public var isVibrationIntensitySupported: Bool = true
    public var daysHoursAndMinutesUntilAlarm: (days: Int, hours: Int, minutes: Int)?
    public var permissionsDialogState: PermissionsDialogState = PermissionsDialogState()
    public var isNotificationsPermissionDeniedDialogVisible: Bool = false
    public var isDiscardAlarmChangesDialogVisible: Bool = false
    public var isDialerPickerDialogVisible: Bool = false
    public var isDatePickerDialogVisible: Bool = false
    public var isChooseAlarmRepeatingScheduleDialogVisible: Bool = false
    public var isChooseAlarmSnoozeConfigurationDialogVisible: Bool = false
    public var isChooseAlarmRingtoneConfigDialogVisible: Bool = false
    public var isChooseVibrationIntensityDialogVisible: Bool = false
    public var isAssignCodeDialogVisible: Bool = false
    public var editCodeNameDialogState: EditCodeNameDialogState = EditCodeNameDialogState()
    public var isCameraPermissionDeniedDialogVisible: Bool = false
    public var isDeleteAlarmDialogVisible: Bool = false
    public var isDownloadCodeDialogVisible: Bool = false

    public init() {}

    public static func == (lhs: AddEditAlarmUiState, rhs: AddEditAlarmUiState) -> Bool {
        lhs.isLoading == rhs.isLoading &&
        lhs.isEditingExistingAlarm == rhs.isEditingExistingAlarm &&
        lhs.availableRingtones == rhs.availableRingtones &&
        lhs.isVibrationIntensitySupported == rhs.isVibrationIntensitySupported &&
        lhs.permissionsDialogState == rhs.permissionsDialogState &&
        lhs.isNotificationsPermissionDeniedDialogVisible == rhs.isNotificationsPermissionDeniedDialogVisible &&
        lhs.isDiscardAlarmChangesDialogVisible == rhs.isDiscardAlarmChangesDialogVisible &&
        lhs.isDialerPickerDialogVisible == rhs.isDialerPickerDialogVisible &&
        lhs.isDatePickerDialogVisible == rhs.isDatePickerDialogVisible &&
        lhs.isChooseAlarmRepeatingScheduleDialogVisible == rhs.isChooseAlarmRepeatingScheduleDialogVisible &&
        lhs.isChooseAlarmSnoozeConfigurationDialogVisible == rhs.isChooseAlarmSnoozeConfigurationDialogVisible &&
        lhs.isChooseAlarmRingtoneConfigDialogVisible == rhs.isChooseAlarmRingtoneConfigDialogVisible &&
        lhs.isChooseVibrationIntensityDialogVisible == rhs.isChooseVibrationIntensityDialogVisible &&
        lhs.isAssignCodeDialogVisible == rhs.isAssignCodeDialogVisible &&
        lhs.editCodeNameDialogState == rhs.editCodeNameDialogState &&
        lhs.isCameraPermissionDeniedDialogVisible == rhs.isCameraPermissionDeniedDialogVisible &&
        lhs.isDeleteAlarmDialogVisible == rhs.isDeleteAlarmDialogVisible &&
        lhs.isDownloadCodeDialogVisible == rhs.isDownloadCodeDialogVisible
    }
}

public struct AddEditAlarmState: Equatable {
    public var draft: AlarmDraft
    public var previouslySavedCodes: [Code]
    public var playingRingtonePreview: Alarm.Ringtone?
    public var ui: AddEditAlarmUiState

    public init(
        draft: AlarmDraft,
        previouslySavedCodes: [Code],
        playingRingtonePreview: Alarm.Ringtone?,
        ui: AddEditAlarmUiState
    ) {
        self.draft = draft
        self.previouslySavedCodes = previouslySavedCodes
        self.playingRingtonePreview = playingRingtonePreview
        self.ui = ui
    }
}

public enum AddEditAlarmScreenBackendEvent: Equatable {
    case alarmChangesDiscarded
    case alarmSaved
    case alarmDeleted
    case alarmRingtonePreviewPlaybackError
    case customRingtoneRetrievalFinished(isSuccess: Bool)
    case customCodeAssignmentFinished
}

public enum AddEditAlarmScreenUserEvent: Equatable {
    public enum TimeChangeSource: Equatable {
        case spinner
        case dialer
        case direct
    }

    case onCancelClicked
    case discardAlarmChangesDialogVisible(isVisible: Bool)
    case confirmDiscardAlarmChanges
    case saveAlarmClicked
    case trySaveAlarm(cameraPermissionStatus: Bool, notificationsPermissionStatus: Bool)
    case hideMissingPermissionsDialog
    case notificationsPermissionDeniedDialogVisible(isVisible: Bool)
    case dialerPickerDialogVisible(isVisible: Bool)
    case alarmTimeChanged(newAlarmHourOfDay: Int, newAlarmMinute: Int, source: TimeChangeSource = .direct)
    case datePickerDialogVisible(isVisible: Bool)
    case alarmDateSelected(selectedDateInMillis: Int64)
    case chooseAlarmRepeatingScheduleDialogVisible(isVisible: Bool)
    case alarmRepeatingScheduleSelected(newAlarmRepeatingScheduleWrapper: AlarmRepeatingScheduleWrapper)
    case chooseAlarmSnoozeConfigurationDialogVisible(isVisible: Bool)
    case alarmSnoozeConfigurationSelected(newSnoozeNumberToDurationPair: AlarmDraft.SnoozePair)
    case chooseAlarmRingtoneDialogVisible(isVisible: Bool)
    case alarmRingtoneConfigSelected(newRingtone: Alarm.Ringtone, newAlarmVolumePercentage: Int?)
    case toggleAlarmRingtonePlayback(ringtone: Alarm.Ringtone)
    case customRingtoneUriRetrieved(customRingtoneUri: String?)
    case chooseVibrationIntensityDialogVisible(isVisible: Bool)
    case vibrationIntensitySelected(newVibrationIntensityPercentage: Int)
    case vibrationsEnabledChanged(areEnabled: Bool)
    case previewVibration(vibrationIntensityPercentage: Int)
    case codeEnabledChanged(isEnabled: Bool)
    case assignCodeDialogVisible(isVisible: Bool)
    case editCodeNameDialogVisible(isVisible: Bool)
    case codeNameEdited(newName: String?)
    case cameraPermissionDeniedDialogVisible(isVisible: Bool)
    case codeChosenFromList(code: Code)
    case clearAssignedCode
    case alarmLabelChanged(newAlarmLabel: String)
    case deleteAlarmDialogVisible(isVisible: Bool)
    case deleteAlarm
    case downloadCodeDialogVisible(isVisible: Bool)
    case refreshAlarmCountdown
}

public final class AddEditAlarmViewModel {
    private let idOfAlarm: Int64
    private let alarmDraftHandle: AlarmDraftHandle
    private let ringtonePreviewController: RingtonePreviewController
    private let userDataRepository: UserDataRepository
    private let codesRepository: CodesRepository
    private let alarmScheduler: AlarmScheduler
    private let addOrEditAlarm: AddOrEditAlarm
    private let alarmSaveMarker: AlarmSaveMarker
    private let deleteAlarm: DeleteAlarm
    private let setAlarm: SetAlarm
    private let alarmScheduleCalculator: AlarmScheduleCalculator
    private let alarmDraftMapper: AlarmDraftMapper
    private let requiredPermissionsGate: RequiredPermissionsGate
    private let clock: Clock

    public let uiStateBox = ObservableBox(AddEditAlarmUiState())
    public let stateBox = ObservableBox(
        AddEditAlarmState(
            draft: AlarmDraft(),
            previouslySavedCodes: [],
            playingRingtonePreview: nil,
            ui: AddEditAlarmUiState()
        )
    )
    public var onBackendEvent: ((AddEditAlarmScreenBackendEvent) -> Void)?
    public var backendEventsBox = ObservableBox<AddEditAlarmScreenBackendEvent?>(nil)

    private var cancellables = Set<AnyCancellable>()
    private var hasAlarmSaveStarted = false
    private var launchedFromSavedState: Bool
    private var initialDefaultCodeUpdate = true

    public var state: AddEditAlarmState { stateBox.value }
    private var currentDraft: AlarmDraft { alarmDraftHandle.draft }

    public init(
        idOfAlarm: Int64,
        alarmDraftHandle: AlarmDraftHandle,
        ringtonePreviewController: RingtonePreviewController,
        userDataRepository: UserDataRepository,
        codesRepository: CodesRepository,
        alarmScheduler: AlarmScheduler,
        addOrEditAlarm: AddOrEditAlarm,
        alarmSaveMarker: AlarmSaveMarker,
        deleteAlarm: DeleteAlarm,
        setAlarm: SetAlarm,
        alarmScheduleCalculator: AlarmScheduleCalculator,
        alarmDraftMapper: AlarmDraftMapper,
        requiredPermissionsGate: RequiredPermissionsGate,
        clock: Clock
    ) {
        self.idOfAlarm = idOfAlarm
        self.alarmDraftHandle = alarmDraftHandle
        self.ringtonePreviewController = ringtonePreviewController
        self.userDataRepository = userDataRepository
        self.codesRepository = codesRepository
        self.alarmScheduler = alarmScheduler
        self.addOrEditAlarm = addOrEditAlarm
        self.alarmSaveMarker = alarmSaveMarker
        self.deleteAlarm = deleteAlarm
        self.setAlarm = setAlarm
        self.alarmScheduleCalculator = alarmScheduleCalculator
        self.alarmDraftMapper = alarmDraftMapper
        self.requiredPermissionsGate = requiredPermissionsGate
        self.clock = clock
        self.launchedFromSavedState = alarmDraftHandle.isRestoredFromSavedState

        bindPublishers()
        completeLoading()
        initializeTemporaryScannedCode()
    }

    private func bindPublishers() {
        Publishers.CombineLatest4(
            alarmDraftHandle.draftPublisher,
            alarmDraftHandle.previouslySavedCodesPublisher,
            ringtonePreviewController.playingRingtonePublisher,
            uiStateBox.publisher
        )
        .sink { [weak self] draft, codes, playingRingtone, ui in
            self?.stateBox.value = AddEditAlarmState(
                draft: draft,
                previouslySavedCodes: codes,
                playingRingtonePreview: playingRingtone,
                ui: ui
            )
        }
        .store(in: &cancellables)
    }

    private func completeLoading() {
        let availableRingtones = ringtonePreviewController.getAvailableRingtones()
        if !alarmDraftHandle.isLoading {
            uiStateBox.update { ui in
                var next = ui
                next.isLoading = false
                next.isEditingExistingAlarm = self.idOfAlarm != 0
                next.availableRingtones = availableRingtones
                next.isVibrationIntensitySupported = self.ringtonePreviewController.isVibrationIntensitySupported
                return self.withRefreshedCountdown(next)
            }
        } else {
            alarmDraftHandle.isLoadingPublisher
                .filter { !$0 }
                .first()
                .sink { [weak self] _ in
                    guard let self else { return }
                    self.uiStateBox.update { ui in
                        var next = ui
                        next.isLoading = false
                        next.isEditingExistingAlarm = self.idOfAlarm != 0
                        next.availableRingtones = availableRingtones
                        next.isVibrationIntensitySupported = self.ringtonePreviewController.isVibrationIntensitySupported
                        return self.withRefreshedCountdown(next)
                    }
                }
                .store(in: &cancellables)
        }
    }

    private func initializeTemporaryScannedCode() {
        if launchedFromSavedState {
            userDataRepository.setTemporaryScannedCode(code: currentDraft.temporaryAssignedCode?.value)
        } else if idOfAlarm == 0 {
            let defaultCode = codesRepository.getDefaultAlarmCode()
            userDataRepository.setTemporaryScannedCode(code: defaultCode?.value)
        } else {
            userDataRepository.setTemporaryScannedCode(code: nil)
        }

        userDataRepository.temporaryScannedCodePublisher
            .sink { [weak self] temporaryScannedCode in
                guard let self else { return }
                if self.launchedFromSavedState {
                    self.launchedFromSavedState = false
                    self.initialDefaultCodeUpdate = false
                } else {
                    let existingCode = self.alarmDraftHandle.previouslySavedCodes
                        .first { $0.value == temporaryScannedCode }
                    self.alarmDraftHandle.updateDraft(countsAsUnsavedChange: false) { draft in
                        var updated = draft
                        updated.temporaryAssignedCode = temporaryScannedCode.map {
                            Code(codeId: existingCode?.codeId ?? 0, value: $0, name: existingCode?.name)
                        }
                        return updated
                    }
                    if temporaryScannedCode != nil && !self.initialDefaultCodeUpdate {
                        self.emitBackend(.customCodeAssignmentFinished)
                    }
                    self.initialDefaultCodeUpdate = false
                }
            }
            .store(in: &cancellables)
    }

    private func emitBackend(_ event: AddEditAlarmScreenBackendEvent) {
        backendEventsBox.value = event
        onBackendEvent?(event)
    }

    public func onEvent(_ event: AddEditAlarmScreenUserEvent) {
        switch event {
        case .onCancelClicked:
            if uiStateBox.value.isEditingExistingAlarm && alarmDraftHandle.hasUnsavedChanges {
                uiStateBox.update { current in
                    var next = current
                    next.isDiscardAlarmChangesDialogVisible = true
                    return next
                }
            } else {
                emitBackend(.alarmChangesDiscarded)
            }

        case .discardAlarmChangesDialogVisible(let visible):
            uiStateBox.update { current in
                var next = current
                next.isDiscardAlarmChangesDialogVisible = visible
                return next
            }

        case .confirmDiscardAlarmChanges:
            uiStateBox.update { current in
                var next = current
                next.isDiscardAlarmChangesDialogVisible = false
                return next
            }
            emitBackend(.alarmChangesDiscarded)

        case .trySaveAlarm(let camStatus, let notifStatus):
            let decision = requiredPermissionsGate.evaluate(
                dialogState: uiStateBox.value.permissionsDialogState,
                isCameraPermissionGranted: camStatus,
                isNotificationsPermissionGranted: notifStatus,
                isCameraPermissionRequired: currentDraft.isCodeEnabled
            )
            switch decision {
            case .proceed:
                setAlarm(draft: currentDraft)
                uiStateBox.update { current in
                    var next = current
                    next.permissionsDialogState = PermissionsDialogState()
                    return next
                }
            case .showDialog(let dialogState):
                uiStateBox.update { current in
                    var next = current
                    next.permissionsDialogState = dialogState
                    return next
                }
            }

        case .saveAlarmClicked:
            break

        case .hideMissingPermissionsDialog:
            uiStateBox.update { current in
                var next = current
                next.permissionsDialogState = PermissionsDialogState()
                return next
            }

        case .notificationsPermissionDeniedDialogVisible(let visible):
            uiStateBox.update { current in
                var next = current
                next.isNotificationsPermissionDeniedDialogVisible = visible
                return next
            }

        case .dialerPickerDialogVisible(let visible):
            uiStateBox.update { current in
                var next = current
                next.isDialerPickerDialogVisible = visible
                return next
            }

        case .alarmTimeChanged(let hour, let minute, _):
            alarmDraftHandle.updateDraft(countsAsUnsavedChange: true) { draft in
                var updated = draft
                updated.alarmHourOfDay = hour
                updated.alarmMinute = minute
                return updated
            }
            alarmDraftHandle.updateDraft(countsAsUnsavedChange: false) { draft in
                var updated = draft
                updated.onlyOnceAlarmDateInMillis = self.alarmScheduleCalculator.resolveOnlyOnceAlarmDateInMillis(
                    currentDateInMillis: draft.onlyOnceAlarmDateInMillis,
                    hourOfDay: hour,
                    minute: minute,
                    isDateSticky: draft.isOnlyOnceAlarmDateSticky
                )
                return updated
            }
            uiStateBox.update { self.withRefreshedCountdown($0).withDialerHidden() }

        case .datePickerDialogVisible(let visible):
            uiStateBox.update { current in
                var next = current
                next.isDatePickerDialogVisible = visible
                return next
            }

        case .alarmDateSelected(let selectedDateInMillis):
            let selectedDay = clock.calendar.startOfDay(for: Date(epochMillis: selectedDateInMillis))
            let hour = currentDraft.alarmHourOfDay ?? 0
            let minute = currentDraft.alarmMinute ?? 0
            var comps = clock.calendar.dateComponents([.year, .month, .day], from: selectedDay)
            comps.hour = hour
            comps.minute = minute
            comps.second = 0
            comps.nanosecond = 0
            let newDateMillis = (clock.calendar.date(from: comps) ?? selectedDay).epochMillis
            let todayStart = clock.calendar.startOfDay(for: clock.now)
            let isSticky = selectedDay == todayStart

            alarmDraftHandle.updateDraft(countsAsUnsavedChange: true) { draft in
                var updated = draft
                updated.onlyOnceAlarmDateInMillis = newDateMillis
                updated.isOnlyOnceAlarmDateSticky = isSticky
                return updated
            }
            uiStateBox.update { var ui = self.withRefreshedCountdown($0); ui.isDatePickerDialogVisible = false; return ui }

        case .chooseAlarmRepeatingScheduleDialogVisible(let visible):
            uiStateBox.update { current in
                var next = current
                next.isChooseAlarmRepeatingScheduleDialogVisible = visible
                return next
            }

        case .alarmRepeatingScheduleSelected(let wrapper):
            alarmDraftHandle.updateDraft(countsAsUnsavedChange: true) { draft in
                var updated = draft
                updated.alarmRepeatingScheduleWrapper = wrapper
                return updated
            }
            uiStateBox.update { var ui = self.withRefreshedCountdown($0); ui.isChooseAlarmRepeatingScheduleDialogVisible = false; return ui }

        case .chooseAlarmSnoozeConfigurationDialogVisible(let visible):
            uiStateBox.update { current in
                var next = current
                next.isChooseAlarmSnoozeConfigurationDialogVisible = visible
                return next
            }

        case .alarmSnoozeConfigurationSelected(let pair):
            alarmDraftHandle.updateDraft(countsAsUnsavedChange: true) { draft in
                var updated = draft
                updated.snoozeNumberToDurationPair = pair
                return updated
            }
            uiStateBox.update { current in
                var next = current
                next.isChooseAlarmSnoozeConfigurationDialogVisible = false
                return next
            }

        case .chooseAlarmRingtoneDialogVisible(let visible):
            uiStateBox.update { current in
                var next = current
                next.isChooseAlarmRingtoneConfigDialogVisible = visible
                return next
            }

        case .alarmRingtoneConfigSelected(let ringtone, let volumePercentage):
            ringtonePreviewController.stop()
            alarmDraftHandle.updateDraft(countsAsUnsavedChange: true) { draft in
                var updated = draft
                updated.ringtone = ringtone
                updated.alarmVolumePercentage = volumePercentage
                return updated
            }
            uiStateBox.update { current in
                var next = current
                next.isChooseAlarmRingtoneConfigDialogVisible = false
                return next
            }

        case .toggleAlarmRingtonePlayback(let ringtone):
            ringtonePreviewController.toggle(
                ringtone: ringtone,
                customRingtoneUri: currentDraft.temporaryCustomAlarmRingtoneUri ?? currentDraft.currentCustomAlarmRingtoneUri,
                onPlaybackError: { [weak self] in
                    self?.emitBackend(.alarmRingtonePreviewPlaybackError)
                }
            )

        case .customRingtoneUriRetrieved(let uri):
            if let uri {
                alarmDraftHandle.updateDraft(countsAsUnsavedChange: true) { draft in
                    var updated = draft
                    updated.ringtone = .customSound
                    updated.temporaryCustomAlarmRingtoneUri = uri
                    return updated
                }
                emitBackend(.customRingtoneRetrievalFinished(isSuccess: true))
            } else {
                emitBackend(.customRingtoneRetrievalFinished(isSuccess: false))
            }

        case .chooseVibrationIntensityDialogVisible(let visible):
            uiStateBox.update { current in
                var next = current
                next.isChooseVibrationIntensityDialogVisible = visible
                return next
            }

        case .vibrationIntensitySelected(let percentage):
            ringtonePreviewController.stop()
            alarmDraftHandle.updateDraft(countsAsUnsavedChange: true) { draft in
                var updated = draft
                updated.vibrationIntensityPercentage = percentage
                return updated
            }
            uiStateBox.update { current in
                var next = current
                next.isChooseVibrationIntensityDialogVisible = false
                return next
            }

        case .vibrationsEnabledChanged(let areEnabled):
            let newPercentage = areEnabled
                ? AlarmConstants.defaultVibrationIntensityPercentage
                : AlarmConstants.disabledVibrationIntensityPercentage
            alarmDraftHandle.updateDraft(countsAsUnsavedChange: true) { draft in
                var updated = draft
                updated.vibrationIntensityPercentage = newPercentage
                return updated
            }

        case .previewVibration(let percentage):
            ringtonePreviewController.previewVibration(intensityPercentage: percentage)

        case .codeEnabledChanged(let enabled):
            alarmDraftHandle.updateDraft(countsAsUnsavedChange: true) { draft in
                var updated = draft
                updated.isCodeEnabled = enabled
                return updated
            }

        case .assignCodeDialogVisible(let visible):
            uiStateBox.update { current in
                var next = current
                next.isAssignCodeDialogVisible = visible
                return next
            }

        case .editCodeNameDialogVisible(let visible):
            uiStateBox.update { ui in
                var next = ui
                if visible {
                    let targetCode = self.currentDraft.temporaryAssignedCode ?? self.currentDraft.currentlyAssignedCode
                    next.editCodeNameDialogState = AddEditAlarmUiState.EditCodeNameDialogState(
                        isVisible: true,
                        initialCodeName: targetCode?.name
                    )
                } else {
                    next.editCodeNameDialogState = AddEditAlarmUiState.EditCodeNameDialogState()
                }
                return next
            }

        case .codeNameEdited(let newName):
            alarmDraftHandle.updateDraft(countsAsUnsavedChange: true) { draft in
                var updated = draft
                let target = updated.temporaryAssignedCode ?? updated.currentlyAssignedCode
                let modified = target.map { Code(codeId: $0.codeId, value: $0.value, name: newName) }
                if updated.temporaryAssignedCode != nil {
                    updated.temporaryAssignedCode = modified
                } else {
                    updated.currentlyAssignedCode = modified
                }
                return updated
            }
            uiStateBox.update { current in
                var next = current
                next.editCodeNameDialogState = AddEditAlarmUiState.EditCodeNameDialogState()
                return next
            }

        case .cameraPermissionDeniedDialogVisible(let visible):
            uiStateBox.update { current in
                var next = current
                next.isCameraPermissionDeniedDialogVisible = visible
                return next
            }

        case .codeChosenFromList(let code):
            userDataRepository.setTemporaryScannedCode(code: code.value)
            uiStateBox.update { current in
                var next = current
                next.isAssignCodeDialogVisible = false
                return next
            }

        case .clearAssignedCode:
            if currentDraft.currentlyAssignedCode != nil && currentDraft.temporaryAssignedCode == nil {
                alarmDraftHandle.updateDraft(countsAsUnsavedChange: true) { draft in
                    var updated = draft
                    updated.currentlyAssignedCode = nil
                    return updated
                }
            } else {
                userDataRepository.setTemporaryScannedCode(code: nil)
            }

        case .alarmLabelChanged(let newLabel):
            let trimmed = newLabel.trimmingCharacters(in: .whitespacesAndNewlines)
            alarmDraftHandle.updateDraft(countsAsUnsavedChange: true) { draft in
                var updated = draft
                updated.alarmLabel = trimmed.isEmpty ? nil : newLabel
                return updated
            }

        case .deleteAlarmDialogVisible(let visible):
            uiStateBox.update { current in
                var next = current
                next.isDeleteAlarmDialogVisible = visible
                return next
            }

        case .deleteAlarm:
            deleteAlarm.invoke(alarmId: idOfAlarm)
            emitBackend(.alarmDeleted)

        case .downloadCodeDialogVisible(let visible):
            uiStateBox.update { current in
                var next = current
                next.isDownloadCodeDialogVisible = visible
                return next
            }

        case .refreshAlarmCountdown:
            alarmDraftHandle.updateDraft(countsAsUnsavedChange: false) { draft in
                let isOnlyOnce = draft.alarmRepeatingScheduleWrapper.alarmRepeatingMode == .onlyOnce
                guard let next = self.computeNextAlarmTimeInMillis(draft: draft) else { return draft }
                if isOnlyOnce {
                    var updated = draft
                    updated.onlyOnceAlarmDateInMillis = next
                    return updated
                }
                return draft
            }
            uiStateBox.update { self.withRefreshedCountdown($0) }
        }
    }

    private func computeNextAlarmTimeInMillis(draft: AlarmDraft) -> Int64? {
        guard let hour = draft.alarmHourOfDay, let minute = draft.alarmMinute else { return nil }
        return alarmScheduleCalculator.computeNextAlarmTimeInMillis(
            hourOfDay: hour,
            minute: minute,
            repeatingScheduleWrapper: draft.alarmRepeatingScheduleWrapper,
            onlyOnceAlarmDateInMillis: draft.onlyOnceAlarmDateInMillis
        )
    }

    private func withRefreshedCountdown(_ ui: AddEditAlarmUiState) -> AddEditAlarmUiState {
        guard let next = computeNextAlarmTimeInMillis(draft: currentDraft) else { return ui }
        let tuple = TimeFormatting.getDaysHoursAndMinutesUntilAlarm(
            alarmTimeInMillis: next,
            currentTimeInMillis: clock.millis()
        )
        var nextUi = ui
        nextUi.daysHoursAndMinutesUntilAlarm = tuple
        return nextUi
    }

    private func setAlarm(draft: AlarmDraft) {
        guard let alarmToSave = alarmDraftMapper.toAlarm(draft: draft, alarmId: idOfAlarm) else {
            return
        }
        if hasAlarmSaveStarted { return }
        hasAlarmSaveStarted = true

        if userDataRepository.optimizationGuideState == .none {
            userDataRepository.setOptimizationGuideState(state: .shouldBeSeen)
        }

        alarmSaveMarker.markSaveStarted(idOfAlarmToEdit: idOfAlarm)

        let tempRingtoneUri: String?
        if let tempUri = draft.temporaryCustomAlarmRingtoneUri {
            if let url = URL(string: tempUri) {
                tempRingtoneUri = url.path
            } else {
                tempRingtoneUri = tempUri
            }
        } else {
            tempRingtoneUri = nil
        }

        let addResult = try? addOrEditAlarm.invoke(
            alarm: alarmToSave,
            temporaryCustomRingtoneContentUriString: tempRingtoneUri
        )

        if case .customRingtoneSaveFailed = addResult {
            emitBackend(.customRingtoneRetrievalFinished(isSuccess: false))
        }

        guard let alarmId = addResult?.alarmId else { return }
        alarmScheduler.cancelUpcomingAlarmNotification(alarmId: alarmId)

        let setResult = setAlarm.invoke(alarmId: alarmId, isReschedulingMissedAlarm: false)
        if case .success = setResult {
            emitBackend(.alarmSaved)
        }
    }

    public func release() {
        ringtonePreviewController.release()
    }
}

private extension AddEditAlarmUiState {
    func withDialerHidden() -> AddEditAlarmUiState {
        var next = self
        next.isDialerPickerDialogVisible = false
        return next
    }
}

// MARK: - AdvancedAlarmSettings & SpecialSettings

public struct AdvancedAlarmSettingsState: Equatable {
    public var draft: AlarmDraft
    public var isChooseGentleWakeUpDurationDialogVisible: Bool = false
    public var isChooseTemporaryMuteDurationDialogVisible: Bool = false
    public var isChooseCancelLockDurationDialogVisible: Bool = false

    public init(draft: AlarmDraft) {
        self.draft = draft
    }
}

public enum AdvancedAlarmSettingsScreenUserEvent: Equatable {
    case onCancelClicked
    case chooseGentleWakeUpDurationDialogVisible(isVisible: Bool)
    case gentleWakeUpDurationSelected(newGentleWakeUpDurationInSeconds: Int)
    case chooseTemporaryMuteDurationDialogVisible(isVisible: Bool)
    case temporaryMuteDurationSelected(newTemporaryMuteDurationInSeconds: Int)
    case openCodeLinkEnabledChanged(isEnabled: Bool)
    case chooseCancelLockDurationDialogVisible(isVisible: Bool)
    case cancelLockDurationSelected(newCancelLockDurationInMinutes: Int)
    case emergencyTaskEnabledChanged(isEnabled: Bool)
}

public final class AdvancedAlarmSettingsViewModel {
    private let alarmDraftHandle: AlarmDraftHandle
    private let uiStateBox = ObservableBox(AdvancedAlarmSettingsState(draft: AlarmDraft()))
    private var cancellables = Set<AnyCancellable>()

    public var state: AdvancedAlarmSettingsState { uiStateBox.value }

    public init(alarmDraftHandle: AlarmDraftHandle) {
        self.alarmDraftHandle = alarmDraftHandle
        uiStateBox.value = AdvancedAlarmSettingsState(draft: alarmDraftHandle.draft)
        alarmDraftHandle.draftPublisher
            .sink { [weak self] draft in
                self?.uiStateBox.update { current in
                    var next = current
                    next.draft = draft
                    return next
                }
            }
            .store(in: &cancellables)
    }

    public func onEvent(_ event: AdvancedAlarmSettingsScreenUserEvent) {
        switch event {
        case .onCancelClicked:
            break
        case .chooseGentleWakeUpDurationDialogVisible(let visible):
            uiStateBox.update { var next = $0; next.isChooseGentleWakeUpDurationDialogVisible = visible; return next }
        case .gentleWakeUpDurationSelected(let seconds):
            alarmDraftHandle.updateDraft(countsAsUnsavedChange: true) { var draft = $0; draft.gentleWakeupDurationInSeconds = seconds; return draft }
            uiStateBox.update { var next = $0; next.isChooseGentleWakeUpDurationDialogVisible = false; return next }
        case .chooseTemporaryMuteDurationDialogVisible(let visible):
            uiStateBox.update { var next = $0; next.isChooseTemporaryMuteDurationDialogVisible = visible; return next }
        case .temporaryMuteDurationSelected(let seconds):
            alarmDraftHandle.updateDraft(countsAsUnsavedChange: true) { var draft = $0; draft.temporaryMuteDurationInSeconds = seconds; return draft }
            uiStateBox.update { var next = $0; next.isChooseTemporaryMuteDurationDialogVisible = false; return next }
        case .openCodeLinkEnabledChanged(let enabled):
            alarmDraftHandle.updateDraft(countsAsUnsavedChange: true) { var draft = $0; draft.isOpenCodeLinkEnabled = enabled; return draft }
        case .chooseCancelLockDurationDialogVisible(let visible):
            uiStateBox.update { var next = $0; next.isChooseCancelLockDurationDialogVisible = visible; return next }
        case .cancelLockDurationSelected(let minutes):
            alarmDraftHandle.updateDraft(countsAsUnsavedChange: true) { var draft = $0; draft.cancelLockDurationInMinutes = minutes; return draft }
            uiStateBox.update { var next = $0; next.isChooseCancelLockDurationDialogVisible = false; return next }
        case .emergencyTaskEnabledChanged(let enabled):
            alarmDraftHandle.updateDraft(countsAsUnsavedChange: true) { var draft = $0; draft.isEmergencyTaskEnabled = enabled; return draft }
        }
    }
}

// MARK: - AlarmViewModel

public struct AlarmScreenState: Equatable {
    public var alarmLabel: String?
    public var codeName: String?
    public var timeToShow: Int64
    public var isAlarmSnoozed: Bool = false
    public var isSnoozeAvailable: Bool = false
    public var isInteractionEnabled: Bool = true
    public var isEmergencyAvailable: Bool = false
    public var isTransient: Bool = false
    public var permissionsDialogState: PermissionsDialogState = PermissionsDialogState()
    public var isCameraPermissionDeniedDialogVisible: Bool = false

    public init() {
        self.timeToShow = Int64(Date().timeIntervalSince1970 * 1000)
    }
}

public enum AlarmScreenBackendEvent: Equatable {
    case stopAlarm
    case requestCodeScanToStopAlarm
    case snoozeAlarm
}

public enum AlarmScreenUserEvent: Equatable {
    case tryStopAlarm(cameraPermissionStatus: Bool)
    case snoozeAlarmClicked
    case hideMissingPermissionsDialog
    case cameraPermissionDeniedDialogVisible(isVisible: Bool)
    case updateCurrentTime
}

public final class AlarmViewModel {
    private let idOfAlarm: Int64
    private let isTransient: Bool
    private let alarmsRepository: AlarmsRepository
    private let snoozeAlarm: SnoozeAlarm
    private let dismissAlarm: DismissAlarm
    private let alarmMuter: AlarmMuter
    private let clock: Clock

    private var alarm: Alarm?
    private var isAlarmBeingStopped = false

    public let stateBox = ObservableBox(AlarmScreenState())
    public let backendEventsBox = ObservableBox<AlarmScreenBackendEvent?>(nil)
    public var onBackendEvent: ((AlarmScreenBackendEvent) -> Void)?

    private var cancellables = Set<AnyCancellable>()

    public var state: AlarmScreenState { stateBox.value }

    public init(
        idOfAlarm: Int64,
        isTransient: Bool,
        alarmsRepository: AlarmsRepository,
        snoozeAlarm: SnoozeAlarm,
        dismissAlarm: DismissAlarm,
        alarmMuter: AlarmMuter,
        clock: Clock = SystemClock()
    ) {
        self.idOfAlarm = idOfAlarm
        self.isTransient = isTransient
        self.alarmsRepository = alarmsRepository
        self.snoozeAlarm = snoozeAlarm
        self.dismissAlarm = dismissAlarm
        self.alarmMuter = alarmMuter
        self.clock = clock

        stateBox.update { current in
            var next = current
            next.isTransient = isTransient
            return next
        }

        alarmsRepository.getAlarmPublisher(alarmId: idOfAlarm)
            .compactMap { $0 }
            .sink { [weak self] updatedAlarm in
                self?.handleAlarmUpdate(updatedAlarm)
            }
            .store(in: &cancellables)
    }

    private func handleAlarmUpdate(_ updatedAlarm: Alarm) {
        alarm = updatedAlarm
        guard !isAlarmBeingStopped else { return }

        let isSnoozed = updatedAlarm.snoozeConfig.isAlarmSnoozed
        let isSnoozeAvail = updatedAlarm.isSnoozeAvailable
        let isRunning = updatedAlarm.isAlarmRunning
        let interactionEnabled = isRunning || (isSnoozed && !isTransient)

        let label: String?
        if isRunning {
            label = updatedAlarm.alarmLabel ?? "Alarm - wake up!"
        } else if isSnoozed {
            label = "Alarm snoozed until:"
        } else {
            label = nil
        }

        let codeName: String?
        if updatedAlarm.isUsingCode && (isRunning || isSnoozed) {
            codeName = updatedAlarm.assignedCode?.name
        } else {
            codeName = nil
        }

        let timeToShow: Int64
        if isSnoozed, let snoozedTime = updatedAlarm.snoozeConfig.nextSnoozedAlarmTimeInMillis {
            timeToShow = snoozedTime
        } else {
            timeToShow = clock.millis()
        }

        stateBox.update { current in
            var next = current
            next.alarmLabel = label
            next.codeName = codeName
            next.timeToShow = timeToShow
            next.isAlarmSnoozed = isSnoozed
            next.isSnoozeAvailable = isSnoozeAvail
            next.isInteractionEnabled = interactionEnabled
            next.isEmergencyAvailable = updatedAlarm.isUsingCode && updatedAlarm.isEmergencyTaskEnabled
            return next
        }
    }

    private func emitBackend(_ event: AlarmScreenBackendEvent) {
        backendEventsBox.value = event
        onBackendEvent?(event)
    }

    public func onEvent(_ event: AlarmScreenUserEvent) {
        switch event {
        case .tryStopAlarm(let cameraPermissionStatus):
            let isUsingCode = alarm?.isUsingCode ?? false
            if !isUsingCode {
                isAlarmBeingStopped = true
                dismissAlarm.invoke(alarmId: idOfAlarm, reason: .stoppedWithoutCode)
                emitBackend(.stopAlarm)
                return
            }

            if state.permissionsDialogState.isVisible {
                if state.permissionsDialogState.cameraPermissionState == true {
                    emitBackend(.requestCodeScanToStopAlarm)
                    stateBox.update { current in
                        var next = current
                        next.permissionsDialogState = PermissionsDialogState(isVisible: false)
                        return next
                    }
                } else if state.permissionsDialogState.cameraPermissionState != nil {
                    stateBox.update { current in
                        var next = current
                        next.permissionsDialogState.cameraPermissionState = cameraPermissionStatus
                        return next
                    }
                }
                return
            }

            if !cameraPermissionStatus {
                muteAlarmTemporarilyIfEnabled()
                stateBox.update { current in
                    var next = current
                    next.permissionsDialogState = PermissionsDialogState(
                        isVisible: true,
                        cameraPermissionState: false
                    )
                    return next
                }
                return
            }

            muteAlarmTemporarilyIfEnabled()
            emitBackend(.requestCodeScanToStopAlarm)

        case .snoozeAlarmClicked:
            stateBox.update { current in
                var next = current
                next.isInteractionEnabled = !self.isTransient
                return next
            }
            let result = snoozeAlarm.invoke(alarmId: idOfAlarm, isReschedulingCurrentOrMissedSnooze: false)
            if result == .notAvailable {
                stateBox.update { current in
                    var next = current
                    next.isInteractionEnabled = true
                    return next
                }
                return
            }
            emitBackend(.snoozeAlarm)

        case .hideMissingPermissionsDialog:
            stateBox.update { current in
                var next = current
                next.permissionsDialogState = PermissionsDialogState(isVisible: false)
                return next
            }

        case .cameraPermissionDeniedDialogVisible(let visible):
            stateBox.update { current in
                var next = current
                next.isCameraPermissionDeniedDialogVisible = visible
                return next
            }

        case .updateCurrentTime:
            if !stateBox.value.isAlarmSnoozed {
                stateBox.update { current in
                    var next = current
                    next.timeToShow = self.clock.millis()
                    return next
                }
            }
        }
    }

    private func muteAlarmTemporarilyIfEnabled() {
        if let duration = alarm?.temporaryMuteDurationInSeconds, duration > 0 {
            alarmMuter.muteTemporarily(durationInSeconds: duration)
        }
    }
}
