// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import SwiftUI
import UIKit
import Combine
import AVFoundation
import Vision
import QRAlarmCore

// MARK: - Clipboard Abstraction (Injected for Unit Tests & Simulator)

public protocol ClipboardHandler {
    func copy(text: String)
}

public final class SystemClipboardHandler: ClipboardHandler {
    public init() {}
    public func copy(text: String) {
        UIPasteboard.general.string = text
    }
}

// MARK: - Real AVCaptureSession CodeScannerCamera

public final class AVCaptureCodeScannerCamera: NSObject, CodeScannerCamera, AVCaptureMetadataOutputObjectsDelegate {
    private let session = AVCaptureSession()
    private var metadataOutput: AVCaptureMetadataOutput?
    private var videoDevice: AVCaptureDevice?
    private var analyzer: CodeDetector?
    private var onSurfaceReady: ((CodeScannerSurfaceToken) -> Void)?
    private var onError: ((CodeScannerCameraError) -> Void)?
    private var _isTorchOn = false
    private let sessionQueue = DispatchQueue(label: "com.maureranton.qralarm.camera")

    public var isTorchOn: Bool { _isTorchOn }
    public var captureSession: AVCaptureSession? { session }

    public func start(
        analyzer: CodeDetector,
        onSurfaceReady: @escaping (CodeScannerSurfaceToken) -> Void,
        onError: @escaping (CodeScannerCameraError) -> Void
    ) {
        self.analyzer = analyzer
        self.onSurfaceReady = onSurfaceReady
        self.onError = onError

        #if targetEnvironment(simulator)
        // Simulator has no camera hardware; report clean surface token so UI stays responsive.
        DispatchQueue.main.async {
            onSurfaceReady(CodeScannerSurfaceToken())
        }
        return
        #else
        let authStatus = AVCaptureDevice.authorizationStatus(for: .video)
        switch authStatus {
        case .authorized:
            configureAndStart()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                if granted {
                    self?.configureAndStart()
                } else {
                    DispatchQueue.main.async {
                        onError(.permissionDenied)
                    }
                }
            }
        default:
            DispatchQueue.main.async {
                onError(.permissionDenied)
            }
        }
        #endif
    }

    private func configureAndStart() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.session.beginConfiguration()
            self.session.sessionPreset = .high

            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                  let input = try? AVCaptureDeviceInput(device: device),
                  self.session.canAddInput(input) else {
                self.session.commitConfiguration()
                DispatchQueue.main.async {
                    self.onError?(.initializationFailed("Unable to access back camera"))
                }
                return
            }

            self.videoDevice = device
            self.session.addInput(input)

            let output = AVCaptureMetadataOutput()
            if self.session.canAddOutput(output) {
                self.session.addOutput(output)
                output.setMetadataObjectsDelegate(self, queue: .main)
                let desiredTypes: [AVMetadataObject.ObjectType] = [
                    .qr, .aztec, .dataMatrix, .pdf417, .ean13, .ean8, .upce,
                    .code39, .code93, .code128, .interleaved2of5, .itf14, .codabar
                ]
                let available = Set(output.availableMetadataObjectTypes)
                output.metadataObjectTypes = desiredTypes.filter { available.contains($0) }
                self.metadataOutput = output
            }

            self.session.commitConfiguration()
            if !self.session.isRunning {
                self.session.startRunning()
            }

            DispatchQueue.main.async {
                self.onSurfaceReady?(CodeScannerSurfaceToken(sessionID: device.uniqueID))
            }
        }
    }

    public func toggleTorch() -> Bool? {
        guard let device = videoDevice, device.hasTorch else {
            _isTorchOn.toggle()
            return _isTorchOn
        }
        do {
            try device.lockForConfiguration()
            let nextState = !_isTorchOn
            device.torchMode = nextState ? .on : .off
            device.unlockForConfiguration()
            _isTorchOn = nextState
            return nextState
        } catch {
            return _isTorchOn
        }
    }

    public func stop() {
        #if !targetEnvironment(simulator)
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.session.isRunning {
                self.session.stopRunning()
            }
            if let device = self.videoDevice, device.hasTorch, device.torchMode == .on {
                try? device.lockForConfiguration()
                device.torchMode = .off
                device.unlockForConfiguration()
            }
        }
        #endif
        _isTorchOn = false
    }

    public func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        for object in metadataObjects {
            guard let readable = object as? AVMetadataMachineReadableCodeObject,
                  let stringValue = readable.stringValue,
                  !stringValue.isEmpty else {
                continue
            }
            let strongECC: Bool
            switch readable.type {
            case .qr, .aztec, .dataMatrix, .pdf417:
                strongECC = true
            default:
                strongECC = false
            }
            analyzer?.onCodeFound(codeValue: stringValue, hasStrongErrorCorrection: strongECC)
        }
    }
}

// MARK: - App Environment

public final class AppEnvironment: ObservableObject {
    public let container: AppContainer
    public let clipboard: ClipboardHandler
    public let scannerCameraFactory: () -> CodeScannerCamera
    public let isUITestMode: Bool
    public let simulatedScanCode: String?

    @Published public var theme: Theme = .default
    @Published public var mainState: MainActivityState = MainActivityState()
    @Published public var isCameraPermissionGranted: Bool = true
    @Published public var isNotificationsPermissionGranted: Bool = true

    public init(
        container: AppContainer,
        clipboard: ClipboardHandler = SystemClipboardHandler(),
        scannerCameraFactory: @escaping () -> CodeScannerCamera = { AVCaptureCodeScannerCamera() }
    ) {
        self.container = container
        self.clipboard = clipboard
        self.scannerCameraFactory = scannerCameraFactory

        let args = ProcessInfo.processInfo.arguments
        self.isUITestMode = args.contains("-uitest")
        if let idx = args.firstIndex(of: "-uitest-simulate-scan"), idx + 1 < args.count {
            self.simulatedScanCode = args[idx + 1]
        } else if args.contains("-uitest") {
            self.simulatedScanCode = "QRAlarm-Default-Code"
        } else {
            self.simulatedScanCode = nil
        }

        if args.contains("-uitest-skip-onboarding") {
            container.userDataRepository.setIntroductionFinished(finished: true)
            container.userDataRepository.setOptimizationGuideState(state: .hasBeenSeen)
            container.userDataRepository.setWhatsNewLastShownVersionCode(
                versionCode: AlarmConstants.whatsNewVersionCode
            )
        } else if args.contains("-uitest-fresh-onboarding") {
            container.userDataRepository.setIntroductionFinished(finished: false)
            container.userDataRepository.setOptimizationGuideState(state: .none)
            container.userDataRepository.setWhatsNewLastShownVersionCode(versionCode: nil)
        }

        self.theme = container.userDataRepository.theme
        if args.contains("-uitest-ringing") {
            seedRingingAlarmForUITest()
        }
    }

    private func seedRingingAlarmForUITest() {
        let nowMillis = container.clock.millis()
        var codeId: Int64 = 0
        if let existing = container.codesRepository.getCodes().first {
            codeId = existing.codeId
        } else {
            codeId = (try? container.codesRepository.findOrCreateCode(value: "QRAlarm-Default-Code")) ?? 1
        }
        let assignedCode = Code(codeId: codeId, value: "QRAlarm-Default-Code", name: "Kitchen Counter")

        let ringingAlarm = Alarm(
            alarmId: 0,
            alarmHourOfDay: 7,
            alarmMinute: 30,
            isAlarmEnabled: true,
            isAlarmRunning: true,
            repeatingMode: .days([.monday, .tuesday, .wednesday, .thursday, .friday]),
            nextAlarmTimeInMillis: nowMillis,
            snoozeConfig: Alarm.SnoozeConfig(
                snoozeMode: Alarm.SnoozeMode(numberOfSnoozes: 3, snoozeDurationInMinutes: 10),
                numberOfSnoozesLeft: 3,
                isAlarmSnoozed: false,
                nextSnoozedAlarmTimeInMillis: nil
            ),
            ringtone: .gentleGuitar,
            customRingtoneUriString: nil,
            alarmVolumeMode: .system,
            vibrationIntensityPercentage: 100,
            isUsingCode: true,
            assignedCode: assignedCode,
            isOpenCodeLinkEnabled: false,
            cancelLockDurationInMinutes: 60,
            isEmergencyTaskEnabled: true,
            alarmLabel: "Morning Workout",
            gentleWakeUpDurationInSeconds: 10,
            temporaryMuteDurationInSeconds: 30,
            skipAlarmUntilTimeInMillis: nil
        )
        if let id = try? container.alarmsRepository.addOrEditAlarm(ringingAlarm) {
            container.alarmRingingState.onRingingStarted()
            _ = id
        }
    }

    public func refreshTheme() {
        let updated = container.userDataRepository.theme
        if updated != theme {
            theme = updated
        }
    }
}

// MARK: - Observation Helpers for SwiftUI

public struct ObservableBoxReader<Value, Content: View>: View {
    private let box: ObservableBox<Value>
    @State private var value: Value
    private let content: (Value) -> Content

    public init(_ box: ObservableBox<Value>, content: @escaping (Value) -> Content) {
        self.box = box
        self._value = State(initialValue: box.value)
        self.content = content
    }

    public var body: some View {
        content(value)
            .onReceive(box.publisher) { newValue in
                self.value = newValue
            }
    }
}
