// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import Combine
import QRAlarmCore

// MARK: - Root Coordinator View (MainViewModel + Navigation + Active Alarm Overlay)

public struct RootView: View {
    @EnvironmentObject private var appEnv: AppEnvironment

    @State private var mainViewModel: MainViewModel?
    @State private var mainState = MainActivityState()
    @State private var activeAlarmId: Int64?
    @State private var activeScannerAlarmId: Int64?
    @State private var activeEmergencyAlarmId: Int64?
    @State private var cancellables = Set<AnyCancellable>()

    public init() {}

    public var body: some View {
        ZStack {
            if mainState.shouldShowSplashScreen {
                splashView
            } else if !mainState.isIntroductionFinished {
                OnboardingView(onFinished: {
                    mainViewModel?.onEvent(.onOnboardingFinished)
                    appEnv.refreshTheme()
                })
                .environmentObject(appEnv)
            } else {
                HomeView()
                    .environmentObject(appEnv)
            }

            if mainState.isWhatsNewDialogVisible {
                WhatsNewDialogView {
                    mainViewModel?.onEvent(.onWhatsNewDialogDismissed)
                }
            }

            if let alarmId = activeAlarmId {
                AlarmRingingView(
                    idOfAlarm: alarmId,
                    isTransient: false,
                    onStopAlarm: {
                        stopRingingAndClear()
                    },
                    onRequestCodeScan: {
                        activeScannerAlarmId = alarmId
                    },
                    onSnoozeAlarm: {
                        clearActiveAlarmOverlay()
                    },
                    onEmergencyClicked: {
                        activeEmergencyAlarmId = alarmId
                    }
                )
                .environmentObject(appEnv)
                .zIndex(50)
            }

            if let scanAlarmId = activeScannerAlarmId {
                DisableAlarmScannerView(
                    idOfAlarm: scanAlarmId,
                    isDisablingBeforeAlarmFired: false,
                    onDismiss: {
                        activeScannerAlarmId = nil
                        if activeAlarmId == scanAlarmId {
                            stopRingingAndClear()
                        }
                    }
                )
                .environmentObject(appEnv)
                .zIndex(60)
            }

            if let emergencyAlarmId = activeEmergencyAlarmId {
                EmergencyView(
                    idOfAlarmToCancel: emergencyAlarmId,
                    onClose: {
                        activeEmergencyAlarmId = nil
                    },
                    onCompleted: {
                        activeEmergencyAlarmId = nil
                        stopRingingAndClear()
                    }
                )
                .environmentObject(appEnv)
                .zIndex(70)
            }
        }
        .preferredColorScheme(mainState.theme == .default ? .dark : nil)
        .onAppear {
            setupMainViewModel()
        }
    }

    private var splashView: some View {
        ZStack {
            QRAlarmGradientBackground(theme: .default)
            VStack(spacing: QRAlarmSpace.medium) {
                Image(systemName: "qrcode.viewfinder")
                    .font(.system(size: 72, weight: .bold))
                    .foregroundColor(QRAlarmColors.gold)
                Text("QRAlarm")
                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                Text("Scan to stop. Get up on time.")
                    .font(.system(size: 15))
                    .foregroundColor(QRAlarmColors.nobel)
            }
        }
    }

    private func setupMainViewModel() {
        guard mainViewModel == nil else { return }
        let c = appEnv.container
        let vm = MainViewModel(
            userDataRepository: c.userDataRepository,
            alarmsRepository: c.alarmsRepository,
            alarmRingingState: c.alarmRingingState,
            codesRepository: c.codesRepository,
            rescheduleAlarms: c.rescheduleAlarms,
            shouldShowWhatsNew: c.shouldShowWhatsNew,
            resetUnavailableEmergencyRequiredMatches: c.resetUnavailableEmergencyRequiredMatches,
            migrateCustomRingtonesToDeviceProtectedStorage: c.migrateCustomRingtones
        )
        vm.stateBox.publisher
            .sink { newState in
                self.mainState = newState
                appEnv.refreshTheme()
            }
            .store(in: &cancellables)

        let hasUITestRingingArg = ProcessInfo.processInfo.arguments.contains("-uitest-ringing")
        vm.onBackendEvent = { event in
            switch event {
            case .navigateToActiveAlarm(let alarmId):
                if hasUITestRingingArg {
                    self.activeAlarmId = alarmId
                }
            case .openAlarmRinging(let alarmId, _):
                self.activeAlarmId = alarmId
            case .alarmCompleted, .snoozeCompleted:
                self.clearActiveAlarmOverlay()
            }
        }

        self.mainViewModel = vm
        self.mainState = vm.state
        vm.onEvent(.onResumed)

        if hasUITestRingingArg,
           let running = c.alarmsRepository.getAllAlarms().first(where: { $0.isAlarmRunning }) {
            self.activeAlarmId = running.alarmId
        }
    }

    private func stopRingingAndClear() {
        if let id = activeAlarmId {
            appEnv.container.stopAlarmRinging.invoke(alarmId: id)
        }
        clearActiveAlarmOverlay()
    }

    private func clearActiveAlarmOverlay() {
        activeAlarmId = nil
        appEnv.container.alarmRingingState.onRingingStopped()
    }
}
