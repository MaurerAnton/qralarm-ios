// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import Combine
import UIKit
import UniformTypeIdentifiers
import QRAlarmCore

// MARK: - Main Menu Sheet (Mirrors MenuScreen.kt)

public struct MenuView: View {
    @EnvironmentObject private var appEnv: AppEnvironment
    public let onDismiss: () -> Void

    @State private var activeRoute: MenuRoute?

    enum MenuRoute: String, Identifiable {
        case optimizationGuide
        case codesManagement
        case emergencySettings
        case theme
        case backup
        case qralarmPro
        case rate
        case support

        var id: String { rawValue }
    }

    public var body: some View {
        ZStack {
            QRAlarmGradientBackground(theme: appEnv.theme)
            VStack(spacing: 0) {
                TopBarView(title: "Menu", leadingAction: onDismiss)

                ScrollView {
                    VStack(spacing: QRAlarmSpace.small) {
                        menuEntry("Optimization guide", symbol: "bolt.shield.fill") {
                            activeRoute = .optimizationGuide
                        }
                        .accessibilityIdentifier("menu_optimization_guide")

                        menuEntry("Codes management", symbol: "qrcode") {
                            activeRoute = .codesManagement
                        }
                        .accessibilityIdentifier("menu_codes_management")

                        menuEntry("Emergency task", symbol: "exclamationmark.shield.fill") {
                            activeRoute = .emergencySettings
                        }
                        .accessibilityIdentifier("menu_emergency_settings")

                        menuEntry("QRAlarm PRO", symbol: "crown.fill") {
                            activeRoute = .qralarmPro
                        }
                        .accessibilityIdentifier("menu_qralarm_pro")

                        menuEntry("Theme", symbol: "paintpalette.fill") {
                            activeRoute = .theme
                        }
                        .accessibilityIdentifier("menu_theme")

                        menuEntry("Backup", symbol: "externaldrive.fill.badge.timemachine") {
                            activeRoute = .backup
                        }
                        .accessibilityIdentifier("menu_backup")

                        menuEntry("Rate QRAlarm", symbol: "star.fill") {
                            openExternalURL("https://github.com/sweakpl/qralarm-android")
                        }

                        menuEntry("Tell me what's wrong", symbol: "ladybug.fill") {
                            openExternalURL("https://github.com/sweakpl/qralarm-android/issues")
                        }
                    }
                    .padding(QRAlarmSpace.medium)
                }
            }
        }
        .fullScreenCover(item: $activeRoute) { route in
            switch route {
            case .optimizationGuide:
                OptimizationGuideView(isLaunchedFromMenu: true, onBack: { activeRoute = nil })
                    .environmentObject(appEnv)
            case .codesManagement:
                CodesManagementView(onBack: { activeRoute = nil })
                    .environmentObject(appEnv)
            case .emergencySettings:
                EmergencySettingsFlowContainer(onDismiss: { activeRoute = nil })
                    .environmentObject(appEnv)
            case .theme:
                ThemeSettingsView(onBack: { activeRoute = nil })
                    .environmentObject(appEnv)
            case .backup:
                BackupView(onBack: { activeRoute = nil })
                    .environmentObject(appEnv)
            case .qralarmPro:
                QRAlarmProView(onBack: { activeRoute = nil })
                    .environmentObject(appEnv)
            case .rate, .support:
                EmptyView()
            }
        }
    }

    private func menuEntry(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: QRAlarmSpace.smallMedium) {
                Image(systemName: symbol)
                    .font(.system(size: 18))
                    .foregroundColor(QRAlarmColors.gold)
                    .frame(width: 28)
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.white)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(QRAlarmColors.nobel)
            }
            .padding(.horizontal, QRAlarmSpace.medium)
            .padding(.vertical, 14)
            .background(RoundedRectangle(cornerRadius: 14).fill(QRAlarmColors.cardDark))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func openExternalURL(_ string: String) {
        if let url = URL(string: string) {
            UIApplication.shared.open(url)
        }
    }
}

// MARK: - Emergency Settings Flow Container

public struct EmergencySettingsFlowContainer: View {
    @EnvironmentObject private var appEnv: AppEnvironment
    public let onDismiss: () -> Void
    @State private var showPreview = false

    public var body: some View {
        if showPreview {
            EmergencyView(
                idOfAlarmToCancel: 0,
                onClose: { showPreview = false },
                onCompleted: { showPreview = false }
            )
            .environmentObject(appEnv)
        } else {
            EmergencySettingsView(
                onBack: onDismiss,
                onPreviewEmergencyTask: { showPreview = true }
            )
            .environmentObject(appEnv)
        }
    }
}

// MARK: - Codes Management Screen

public struct CodesManagementView: View {
    @EnvironmentObject private var appEnv: AppEnvironment
    public let onBack: () -> Void

    @State private var viewModel: CodesManagementViewModel?
    @State private var state = CodesManagementScreenState()
    @State private var cancellables = Set<AnyCancellable>()
    @State private var showScanner = false
    @State private var editingNameText: String = ""

    public init(onBack: @escaping () -> Void) {
        self.onBack = onBack
    }

    public var body: some View {
        ZStack {
            QRAlarmGradientBackground(theme: appEnv.theme)
            VStack(spacing: 0) {
                TopBarView(title: "Codes management", leadingAction: onBack)

                ScrollView {
                    VStack(alignment: .leading, spacing: QRAlarmSpace.medium) {
                        Text("All codes used across your alarms. The default code is applied automatically to newly created alarms.")
                            .font(.system(size: 14))
                            .foregroundColor(QRAlarmColors.nobel)

                        HStack(spacing: 6) {
                            Image(systemName: "star.fill").foregroundColor(QRAlarmColors.gold)
                            Text("Default alarm code")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(.white)
                        }

                        // Default code card
                        VStack(alignment: .leading, spacing: QRAlarmSpace.smallMedium) {
                            if let defaultCode = state.defaultAlarmCode {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(defaultCode.displayName)
                                        .font(.system(size: 17, weight: .bold))
                                        .foregroundColor(.white)
                                    Text(defaultCode.value)
                                        .font(.system(size: 13))
                                        .foregroundColor(QRAlarmColors.nobel)
                                        .lineLimit(2)
                                }
                                .accessibilityIdentifier("codes_default_code_value")

                                HStack(spacing: QRAlarmSpace.small) {
                                    Button("Scan new") {
                                        showScanner = true
                                    }
                                    .qrAlarmPrimaryButtonStyle()
                                    .accessibilityIdentifier("codes_scan_default_button")

                                    Button("Edit name") {
                                        editingNameText = defaultCode.name ?? ""
                                        viewModel?.onEvent(.editCodeNameClicked(code: defaultCode))
                                    }
                                    .qrAlarmSecondaryButtonStyle()
                                }

                                if !state.otherCodes.isEmpty {
                                    Button("Pick existing") {
                                        viewModel?.onEvent(.pickExistingCodeAsDefaultClicked)
                                    }
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(QRAlarmColors.azureRadiance)
                                }

                                Button("Clear default code") {
                                    viewModel?.onEvent(.clearDefaultCodeClicked)
                                }
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(QRAlarmColors.monza)
                            } else {
                                Text("No default code yet")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundColor(.white)
                                Text("Set one so newly created alarms get it auto-assigned.")
                                    .font(.system(size: 13))
                                    .foregroundColor(QRAlarmColors.nobel)
                                Button("Scan new") {
                                    showScanner = true
                                }
                                .qrAlarmPrimaryButtonStyle()
                                .accessibilityIdentifier("codes_scan_default_button")
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .qrAlarmCard(theme: appEnv.theme)

                        // Other codes section
                        HStack {
                            Text(state.isPickingDefault ? "Pick default code" : "Other codes")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(.white)
                            Spacer()
                            if state.isPickingDefault {
                                Button("Cancel") {
                                    viewModel?.onEvent(.cancelPickingCodeClicked)
                                }
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(QRAlarmColors.gold)
                            }
                        }

                        if state.otherCodes.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("No other codes yet")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(.white)
                                Text("Codes assigned to specific alarms, other than the default, will appear here.")
                                    .font(.system(size: 13))
                                    .foregroundColor(QRAlarmColors.nobel)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .qrAlarmCard(theme: appEnv.theme)
                        } else {
                            VStack(spacing: 0) {
                                ForEach(state.otherCodes, id: \.codeId) { code in
                                    HStack(spacing: QRAlarmSpace.smallMedium) {
                                        Button {
                                            if state.isPickingDefault {
                                                viewModel?.onEvent(.codePickedAsDefault(code: code))
                                            }
                                        } label: {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(code.displayName)
                                                    .font(.system(size: 15, weight: .semibold))
                                                    .foregroundColor(.white)
                                                Text(code.value)
                                                    .font(.system(size: 12))
                                                    .foregroundColor(QRAlarmColors.nobel)
                                                    .lineLimit(1)
                                            }
                                            Spacer()
                                        }
                                        .buttonStyle(.plain)

                                        Button("Edit") {
                                            editingNameText = code.name ?? ""
                                            viewModel?.onEvent(.editCodeNameClicked(code: code))
                                        }
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(QRAlarmColors.gold)
                                    }
                                    .padding(.vertical, 12)
                                    .padding(.horizontal, QRAlarmSpace.medium)
                                    Divider().background(Color.white.opacity(0.1))
                                }
                            }
                            .qrAlarmCard(theme: appEnv.theme, padding: 0)
                        }

                        Spacer().frame(height: 24)
                    }
                    .padding(QRAlarmSpace.medium)
                }
            }

            if state.codeBeingEdited != nil {
                SheetContainerView(title: "Edit code name", onDismiss: {
                    viewModel?.onEvent(.codeNameEditDismissed)
                }) {
                    TextField("", text: $editingNameText, prompt: Text("Enter code name...").foregroundColor(QRAlarmColors.nobel.opacity(0.6)))
                        .font(.system(size: 16))
                        .foregroundColor(.white)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.1)))
                    Button("Save") {
                        let trimmed = editingNameText.trimmingCharacters(in: .whitespacesAndNewlines)
                        viewModel?.onEvent(.codeNameEditConfirmed(newName: trimmed.isEmpty ? nil : trimmed))
                    }
                    .qrAlarmPrimaryButtonStyle()
                    .padding(.top, QRAlarmSpace.small)
                }
            }
        }
        .fullScreenCover(isPresented: $showScanner) {
            CustomCodeScannerView(
                shouldScanForDefaultCode: true,
                onScanned: { _ in
                    showScanner = false
                },
                onDismiss: { showScanner = false }
            )
            .environmentObject(appEnv)
        }
        .onAppear {
            if viewModel == nil {
                let vm = CodesManagementViewModel(codesRepository: appEnv.container.codesRepository)
                self.viewModel = vm
                self.state = vm.state
                vm.stateBox.publisher
                    .sink { self.state = $0 }
                    .store(in: &cancellables)
            }
        }
    }
}

// MARK: - Theme Screen

public struct ThemeSettingsView: View {
    @EnvironmentObject private var appEnv: AppEnvironment
    public let onBack: () -> Void

    @State private var viewModel: ThemeViewModel?
    @State private var state = ThemeScreenState()
    @State private var showProSheet = false

    public init(onBack: @escaping () -> Void) {
        self.onBack = onBack
    }

    public var body: some View {
        ZStack {
            QRAlarmGradientBackground(theme: appEnv.theme)
            VStack(spacing: 0) {
                TopBarView(title: "Theme", leadingAction: onBack)

                ScrollView {
                    VStack(spacing: QRAlarmSpace.medium) {
                        VStack(spacing: 0) {
                            ToggleSettingRow(
                                title: "Dynamic theme",
                                subtitle: "Follows your device light/dark system appearance",
                                isChecked: state.theme == .dynamic,
                                onToggle: { checked in
                                    viewModel?.onEvent(.onDynamicThemeToggled(isChecked: checked))
                                    appEnv.refreshTheme()
                                }
                            )
                            .accessibilityIdentifier("theme_dynamic_toggle")
                        }
                        .qrAlarmCard(theme: appEnv.theme)

                        VStack(spacing: 0) {
                            ToggleSettingRow(
                                title: "Custom theme",
                                subtitle: "Create your own theme with custom colors.",
                                isChecked: false,
                                onToggle: { _ in
                                    viewModel?.onEvent(.onCustomThemeToggled)
                                }
                            )
                            Divider().background(Color.white.opacity(0.12))
                            NavigationSettingRow(
                                title: "Custom color",
                                subtitle: "Unlock custom palettes with QRAlarm PRO",
                                symbolName: "paintbrush.fill",
                                action: { viewModel?.onEvent(.onColorPickerOpened) }
                            )
                        }
                        .qrAlarmCard(theme: appEnv.theme)
                    }
                    .padding(QRAlarmSpace.medium)
                }
            }
        }
        .sheet(isPresented: $showProSheet) {
            QRAlarmProView(onBack: { showProSheet = false })
                .environmentObject(appEnv)
        }
        .onAppear {
            if viewModel == nil {
                let vm = ThemeViewModel(userDataRepository: appEnv.container.userDataRepository)
                vm.onBackendEvent = { event in
                    if event == .redirectToQRAlarmPro {
                        showProSheet = true
                    }
                }
                self.viewModel = vm
                self.state = vm.state
            }
        }
    }
}

// MARK: - Backup Screen

public struct BackupView: View {
    @EnvironmentObject private var appEnv: AppEnvironment
    public let onBack: () -> Void

    @State private var viewModel: BackupViewModel?
    @State private var state = BackupScreenState()
    @State private var showExportPicker = false
    @State private var showImportPicker = false

    public init(onBack: @escaping () -> Void) {
        self.onBack = onBack
    }

    public var body: some View {
        let isInProgress = state.isBackupInProgress || state.isImportInProgress
        ZStack {
            QRAlarmGradientBackground(theme: appEnv.theme)
            VStack(spacing: 0) {
                TopBarView(title: "Backup", leadingAction: onBack)

                ScrollView {
                    VStack(spacing: QRAlarmSpace.medium) {
                        // Export card
                        VStack(alignment: .leading, spacing: QRAlarmSpace.smallMedium) {
                            Label("Export backup", systemImage: "square.and.arrow.up")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(.white)
                            Text("Save your alarms, codes and ringtones to a file.")
                                .font(.system(size: 14))
                                .foregroundColor(QRAlarmColors.nobel)

                            Button {
                                viewModel?.onEvent(.onExportBackupClicked)
                                showExportPicker = true
                            } label: {
                                if state.isBackupInProgress {
                                    ProgressView().tint(.white)
                                } else {
                                    Text("Export backup")
                                }
                            }
                            .disabled(isInProgress)
                            .qrAlarmPrimaryButtonStyle()
                            .accessibilityIdentifier("backup_export_button")

                            if let msg = state.exportMessage {
                                Text(msg.text)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(msg.isSuccess ? QRAlarmColors.gold : QRAlarmColors.monza)
                                    .frame(maxWidth: .infinity, alignment: .center)
                                    .accessibilityIdentifier("backup_export_message")
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .qrAlarmCard(theme: appEnv.theme)

                        // Import card
                        VStack(alignment: .leading, spacing: QRAlarmSpace.smallMedium) {
                            Label("Import backup", systemImage: "square.and.arrow.down")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(.white)
                            Text("Bring back your alarms, codes, and ringtones from a previous backup file.")
                                .font(.system(size: 14))
                                .foregroundColor(QRAlarmColors.nobel)
                            Label("Replaces all current data", systemImage: "exclamationmark.triangle.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(QRAlarmColors.monza)

                            Button {
                                viewModel?.onEvent(.onImportBackupClicked)
                            } label: {
                                if state.isImportInProgress {
                                    ProgressView().tint(.white)
                                } else {
                                    Text("Import backup")
                                }
                            }
                            .disabled(isInProgress)
                            .qrAlarmPrimaryButtonStyle()
                            .accessibilityIdentifier("backup_import_button")

                            if let msg = state.importMessage {
                                Text(msg.text)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(msg.isSuccess ? QRAlarmColors.gold : QRAlarmColors.monza)
                                    .frame(maxWidth: .infinity, alignment: .center)
                                    .accessibilityIdentifier("backup_import_message")
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .qrAlarmCard(theme: appEnv.theme)
                    }
                    .padding(QRAlarmSpace.medium)
                }
            }

            if state.isImportConfirmationDialogVisible {
                QRAlarmDialogView(
                    title: "Import a backup?",
                    message: "All of your current alarms, codes and settings will be replaced with the ones from the backup. The restored alarms will be switched off.",
                    positiveButtonText: "Import backup",
                    negativeButtonText: "Cancel",
                    onPositiveClick: {
                        viewModel?.onEvent(.onImportBackupConfirmed)
                        showImportPicker = true
                    },
                    onNegativeClick: {
                        viewModel?.onEvent(.importConfirmationDialogVisible(isVisible: false))
                    }
                )
            }
        }
        .sheet(isPresented: $showExportPicker) {
            BackupDocumentExporter(
                defaultFileName: TimeFormatting.defaultBackupFileName(),
                onPicked: { url in
                    showExportPicker = false
                    viewModel?.onEvent(.backupDestinationPicked(destinationUriString: url.absoluteString))
                },
                onCancelled: { showExportPicker = false }
            )
        }
        .sheet(isPresented: $showImportPicker) {
            BackupDocumentImporter(
                onPicked: { url in
                    showImportPicker = false
                    viewModel?.onEvent(.backupSourcePicked(sourceUriString: url.absoluteString))
                },
                onCancelled: { showImportPicker = false }
            )
        }
        .onAppear {
            if viewModel == nil {
                let vm = BackupViewModel(
                    createBackup: appEnv.container.createBackup,
                    restoreBackup: appEnv.container.restoreBackup
                )
                self.viewModel = vm
                self.state = vm.state
            }
        }
    }
}

public struct BackupDocumentExporter: UIViewControllerRepresentable {
    public let defaultFileName: String
    public let onPicked: (URL) -> Void
    public let onCancelled: () -> Void

    public func makeCoordinator() -> Coordinator { Coordinator(self) }

    public func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(defaultFileName)
        if !FileManager.default.fileExists(atPath: tempURL.path) {
            FileManager.default.createFile(atPath: tempURL.path, contents: Data())
        }
        let picker = UIDocumentPickerViewController(forExporting: [tempURL], asCopy: true)
        picker.delegate = context.coordinator
        return picker
    }

    public func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    public final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let parent: BackupDocumentExporter
        init(_ parent: BackupDocumentExporter) { self.parent = parent }

        public func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let url = urls.first { parent.onPicked(url) } else { parent.onCancelled() }
        }

        public func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            parent.onCancelled()
        }
    }
}

public struct BackupDocumentImporter: UIViewControllerRepresentable {
    public let onPicked: (URL) -> Void
    public let onCancelled: () -> Void

    public func makeCoordinator() -> Coordinator { Coordinator(self) }

    public func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        picker.delegate = context.coordinator
        return picker
    }

    public func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    public final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let parent: BackupDocumentImporter
        init(_ parent: BackupDocumentImporter) { self.parent = parent }

        public func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let url = urls.first { parent.onPicked(url) } else { parent.onCancelled() }
        }

        public func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            parent.onCancelled()
        }
    }
}

// MARK: - QRAlarm PRO Screen

public struct QRAlarmProView: View {
    @EnvironmentObject private var appEnv: AppEnvironment
    public let onBack: () -> Void

    private struct ProFeature: Identifiable {
        let id: Int
        let symbol: String
        let title: String
        let subtitle: String
    }

    private let features: [ProFeature] = [
        ProFeature(id: 1, symbol: "paintpalette.fill", title: "Custom Themes", subtitle: "Unlock custom color palettes and widgets."),
        ProFeature(id: 2, symbol: "waveform.path.ecg", title: "Unlimited Alarm Chains", subtitle: "Create multi-zone morning routines."),
        ProFeature(id: 3, symbol: "chart.bar.fill", title: "Wake-up Insights", subtitle: "Track your streak of scanning on time.")
    ]

    public var body: some View {
        ZStack {
            QRAlarmGradientBackground(theme: appEnv.theme)
            VStack(spacing: 0) {
                TopBarView(title: "QRAlarm PRO", leadingAction: onBack)

                ScrollView {
                    VStack(spacing: QRAlarmSpace.medium) {
                        Text("Upgrade QRAlarm PRO")
                            .font(.system(size: 26, weight: .heavy, design: .rounded))
                            .foregroundColor(QRAlarmColors.gold)
                            .padding(.top, QRAlarmSpace.medium)

                        Text("All core alarm, QR code scanning, emergency task, and backup features remain free and open source forever.")
                            .font(.system(size: 15))
                            .foregroundColor(QRAlarmColors.nobel)
                            .multilineTextAlignment(.center)

                        ForEach(features) { feature in
                            HStack(spacing: QRAlarmSpace.medium) {
                                Image(systemName: feature.symbol)
                                    .font(.system(size: 24))
                                    .foregroundColor(QRAlarmColors.gold)
                                    .frame(width: 36)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(feature.title)
                                        .font(.system(size: 17, weight: .bold))
                                        .foregroundColor(.white)
                                    Text(feature.subtitle)
                                        .font(.system(size: 13))
                                        .foregroundColor(QRAlarmColors.nobel)
                                }
                                Spacer()
                            }
                            .qrAlarmCard(theme: appEnv.theme)
                        }

                        Button("Continue with Free Version") {
                            onBack()
                        }
                        .qrAlarmPrimaryButtonStyle()
                        .padding(.top, QRAlarmSpace.small)
                    }
                    .padding(QRAlarmSpace.medium)
                }
            }
        }
    }
}

// MARK: - What's New Dialog

public struct WhatsNewDialogView: View {
    public let onDismiss: () -> Void

    public var body: some View {
        QRAlarmDialogView(
            title: "What's new in QRAlarm 2.11.10",
            message: "• Backup & Restore now preserves alarms, codes, ringtones, and settings.\n• Codes Management lets you set and rename your default alarm QR code.\n• Cancellation Lock and Emergency Task give you extra protection when you need it.",
            positiveButtonText: "Got it",
            onPositiveClick: onDismiss
        )
    }
}
