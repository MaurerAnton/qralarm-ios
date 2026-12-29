// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import Combine
import AVFoundation
import UserNotifications
import QRAlarmCore

// MARK: - Onboarding Container (5 Pages: Welcome, Oversleeping, HowItWorks, SocialProof, Permissions)

public enum OnboardingPage: Int, CaseIterable {
    case welcome = 0
    case oversleepingProblem = 1
    case howItWorks = 2
    case socialProof = 3
    case permissions = 4

    public var buttonTitle: String {
        switch self {
        case .welcome: return "Get started"
        case .permissions: return "Let's go!"
        default: return "Next step"
        }
    }
}

public struct OnboardingView: View {
    @EnvironmentObject private var appEnv: AppEnvironment
    public let onFinished: () -> Void

    @State private var currentPage: Int = 0
    @State private var permissionsViewModel: PermissionsViewModel?
    @State private var areAllRequiredPermissionsHandled: Bool = false
    @State private var cancellables = Set<AnyCancellable>()

    public init(onFinished: @escaping () -> Void) {
        self.onFinished = onFinished
    }

    public var body: some View {
        ZStack {
            QRAlarmGradientBackground(theme: .default)

            VStack(spacing: 0) {
                TabView(selection: $currentPage) {
                    WelcomePageView()
                        .tag(OnboardingPage.welcome.rawValue)

                    OversleepingProblemPageView()
                        .tag(OnboardingPage.oversleepingProblem.rawValue)

                    HowItWorksPageView()
                        .tag(OnboardingPage.howItWorks.rawValue)

                    SocialProofPageView()
                        .tag(OnboardingPage.socialProof.rawValue)

                    if let vm = permissionsViewModel {
                        PermissionsPageView(
                            viewModel: vm,
                            onLetsGo: {
                                appEnv.container.userDataRepository.setIntroductionFinished(finished: true)
                                onFinished()
                            }
                        )
                        .tag(OnboardingPage.permissions.rawValue)
                    } else {
                        ProgressView()
                            .tint(.white)
                            .tag(OnboardingPage.permissions.rawValue)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(.easeInOut(duration: 0.25), value: currentPage)

                // Dots indicator
                HStack(spacing: QRAlarmSpace.small) {
                    ForEach(0..<OnboardingPage.allCases.count, id: \.self) { index in
                        Circle()
                            .fill(index == currentPage ? Color.white : Color.white.opacity(0.4))
                            .frame(width: 8, height: 8)
                    }
                }
                .padding(.vertical, QRAlarmSpace.medium)

                let page = OnboardingPage(rawValue: currentPage) ?? .welcome
                let isLetsGoDisabled = page == .permissions && !areAllRequiredPermissionsHandled

                Button(page.buttonTitle) {
                    if page == .permissions {
                        permissionsViewModel?.onEvent(.letsGoClicked)
                    } else if currentPage + 1 < OnboardingPage.allCases.count {
                        currentPage += 1
                    }
                }
                .disabled(isLetsGoDisabled)
                .qrAlarmPrimaryButtonStyle()
                .padding(.horizontal, QRAlarmSpace.mediumLarge)
                .padding(.bottom, QRAlarmSpace.mediumLarge)
                .accessibilityIdentifier("onboarding_primary_button")
            }

            if currentPage > 0 {
                VStack {
                    HStack {
                        Button {
                            currentPage = max(0, currentPage - 1)
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityIdentifier("onboarding_back_button")
                        Spacer()
                    }
                    Spacer()
                }
                .padding(.horizontal, QRAlarmSpace.small)
            }
        }
        .onAppear {
            ensurePermissionsViewModel()
        }
    }

    private func ensurePermissionsViewModel() {
        if permissionsViewModel == nil {
            let vm = PermissionsViewModel(
                alarmScheduler: appEnv.container.alarmScheduler,
                userDataRepository: appEnv.container.userDataRepository,
                checkBackgroundWorkPermission: { true }
            )
            self.permissionsViewModel = vm
            self.areAllRequiredPermissionsHandled = vm.state.areAllRequiredPermissionsHandled
            vm.stateBox.publisher
                .sink { [self] newState in
                    self.areAllRequiredPermissionsHandled = newState.areAllRequiredPermissionsHandled
                }
                .store(in: &cancellables)
        }
    }
}

// MARK: - Page 1: Welcome

public struct WelcomePageView: View {
    public var body: some View {
        ScrollView {
            VStack(spacing: QRAlarmSpace.mediumLarge) {
                Spacer().frame(height: 32)

                ZStack {
                    Circle()
                        .fill(QRAlarmColors.butterflyBush.opacity(0.35))
                        .frame(width: 180, height: 180)
                    Image(systemName: "alarm.waves.left.and.right.fill")
                        .font(.system(size: 72))
                        .foregroundColor(QRAlarmColors.gold)
                }

                Text("Tomorrow's alarm shouldn't lose to last night.")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, QRAlarmSpace.medium)

                Text("Most alarms only ask you to tap.\nQRAlarm makes you get up.")
                    .font(.system(size: 17, weight: .regular))
                    .foregroundColor(QRAlarmColors.nobel)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, QRAlarmSpace.mediumLarge)

                Spacer().frame(height: 24)
            }
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("onboarding_welcome_page")
    }
}

// MARK: - Page 2: Oversleeping Problem

public struct OversleepingProblemPageView: View {
    public var body: some View {
        ScrollView {
            VStack(spacing: QRAlarmSpace.mediumLarge) {
                Spacer().frame(height: 28)

                Text("85%")
                    .font(.system(size: 64, weight: .heavy, design: .rounded))
                    .foregroundColor(QRAlarmColors.gold)

                Text("of people oversleep at least once a week")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, QRAlarmSpace.medium)

                Text("Survey 2019, 1,000+ respondents")
                    .font(.system(size: 13))
                    .foregroundColor(QRAlarmColors.nobel)

                VStack(alignment: .leading, spacing: QRAlarmSpace.smallMedium) {
                    Text("Sounds familiar?")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundColor(.white)

                    Text("You set the alarm with good intentions. Then the morning comes and your half-asleep hand finds the snooze before your brain even wakes up. Another rushed morning. Again.")
                        .font(.system(size: 16))
                        .foregroundColor(QRAlarmColors.nobel)
                }
                .qrAlarmCard(theme: .default)
                .padding(.horizontal, QRAlarmSpace.medium)

                VStack(alignment: .leading, spacing: QRAlarmSpace.small) {
                    Text("The cure isn't louder.")
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundColor(QRAlarmColors.gold)
                    Text("It's further away.")
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                }
                .qrAlarmCard(theme: .default)
                .padding(.horizontal, QRAlarmSpace.medium)

                Spacer().frame(height: 16)
            }
        }
        .accessibilityIdentifier("onboarding_oversleeping_page")
    }
}

// MARK: - Page 3: How It Works

public struct HowItWorksPageView: View {
    private struct Step: Identifiable {
        let id: Int
        let symbol: String
        let title: String
        let description: String
    }

    private let steps: [Step] = [
        Step(
            id: 1,
            symbol: "alarm",
            title: "Set your alarm",
            description: "Pick a time, a sound, and the days. Just like always."
        ),
        Step(
            id: 2,
            symbol: "qrcode",
            title: "Pin a QR code somewhere",
            description: "Kitchen, bathroom, front door — wherever you need to be."
        ),
        Step(
            id: 3,
            symbol: "camera.viewfinder",
            title: "Scan in the morning",
            description: "Walk over, scan, alarm stops. You're vertical."
        )
    ]

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: QRAlarmSpace.mediumLarge) {
                Spacer().frame(height: 24)

                Text("The cure isn't louder. It's further away.")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundColor(.white)

                Text("Place a QR code where you actually need to be in the morning. The alarm only stops when you scan it — so you're already up.")
                    .font(.system(size: 16))
                    .foregroundColor(QRAlarmColors.nobel)

                ForEach(steps) { step in
                    HStack(alignment: .top, spacing: QRAlarmSpace.medium) {
                        ZStack {
                            Circle()
                                .fill(QRAlarmColors.butterflyBush)
                                .frame(width: 46, height: 46)
                            Image(systemName: step.symbol)
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundColor(QRAlarmColors.gold)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(step.id). \(step.title)")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundColor(.white)
                            Text(step.description)
                                .font(.system(size: 14))
                                .foregroundColor(QRAlarmColors.nobel)
                        }
                    }
                    .qrAlarmCard(theme: .default)
                }

                Spacer().frame(height: 16)
            }
            .padding(.horizontal, QRAlarmSpace.medium)
        }
        .accessibilityIdentifier("onboarding_how_it_works_page")
    }
}

// MARK: - Page 4: Social Proof

public struct SocialProofPageView: View {
    private struct ReviewItem: Identifiable {
        let id: Int
        let author: String
        let quote: String
    }

    private let reviews: [ReviewItem] = [
        ReviewItem(
            id: 1,
            author: "Stuart",
            quote: "Changed my life! I get up, in time, every time thanks to this! I put the QR code in a different room, so I have to get out of bed to turn the alarm off, works wonders!"
        ),
        ReviewItem(
            id: 2,
            author: "Joey",
            quote: "A simple and functional solution for people who habitually sleep through their alarms. Mornings are no longer a panicked scramble, I've freed up enough time to where I can enjoy my morning shower, breakfast, and still show up to work early."
        ),
        ReviewItem(
            id: 3,
            author: "Deni",
            quote: "Simple but effective, makes it impossible for me to stay in bed when it rings. Instead of having 20 alarms every 5 minutes that I turn off half sleeping anyway, this app forces me to get out of bed and scan a barcode in another room."
        ),
        ReviewItem(
            id: 4,
            author: "Nathan",
            quote: "This Alarm is a life/job saver, this is literally the only way to get me out of bed by scanning a QR code to deactivate the alarm!"
        ),
        ReviewItem(
            id: 5,
            author: "Pauloux",
            quote: "Excellent app with regular updates that bring tons of new features! It's very easy to use and a huge time saver for me."
        )
    ]

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: QRAlarmSpace.medium) {
                Spacer().frame(height: 20)

                Text("Thousands of mornings, changed.")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .padding(.horizontal, QRAlarmSpace.xSmall)

                ForEach(reviews) { review in
                    VStack(alignment: .leading, spacing: QRAlarmSpace.small) {
                        HStack(spacing: 4) {
                            ForEach(0..<5, id: \.self) { _ in
                                Image(systemName: "star.fill")
                                    .font(.system(size: 13))
                                    .foregroundColor(QRAlarmColors.gold)
                            }
                            Spacer()
                            Text("Verified user")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(QRAlarmColors.azureRadiance)
                        }

                        Text("\"\(review.quote)\"")
                            .font(.system(size: 15))
                            .foregroundColor(.white.opacity(0.92))
                            .fixedSize(horizontal: false, vertical: true)

                        Text("— \(review.author)")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(QRAlarmColors.gold)
                    }
                    .qrAlarmCard(theme: .default)
                }

                Spacer().frame(height: 16)
            }
            .padding(.horizontal, QRAlarmSpace.medium)
        }
        .accessibilityIdentifier("onboarding_social_proof_page")
    }
}

// MARK: - Page 5: Permissions

public struct PermissionsPageView: View {
    @ObservedObject private var viewModelBox: PermissionsPageObservable
    public let onLetsGo: () -> Void

    public init(viewModel: PermissionsViewModel, onLetsGo: @escaping () -> Void) {
        self.viewModelBox = PermissionsPageObservable(viewModel: viewModel)
        self.onLetsGo = onLetsGo
    }

    public var body: some View {
        let state = viewModelBox.state
        ScrollView {
            VStack(alignment: .leading, spacing: QRAlarmSpace.medium) {
                Spacer().frame(height: 20)

                Text("Almost ready.")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(.white)

                Text("To get you out of bed, QRAlarm needs a few permissions. We only use them to make sure your alarm always works.")
                    .font(.system(size: 15))
                    .foregroundColor(QRAlarmColors.nobel)

                PermissionCardView(
                    title: "Camera",
                    description: "Used for scanning the QR/Bar codes.",
                    symbol: "camera.fill",
                    isGranted: state.cameraPermissionGranted,
                    isInteracted: state.interactedPermissions.contains(.camera),
                    onRequest: {
                        requestCameraPermission()
                        viewModelBox.viewModel.onEvent(.cameraPermissionClicked)
                    }
                )

                PermissionCardView(
                    title: "Notifications",
                    description: "Used to accompany the alarm with a visible notification.",
                    symbol: "bell.badge.fill",
                    isGranted: state.notificationsPermissionGranted,
                    isInteracted: state.interactedPermissions.contains(.notifications),
                    onRequest: {
                        requestNotificationPermission()
                        viewModelBox.viewModel.onEvent(.notificationsPermissionClicked)
                    }
                )

                Spacer().frame(height: 16)
            }
            .padding(.horizontal, QRAlarmSpace.medium)
        }
        .accessibilityIdentifier("onboarding_permissions_page")
    }

    private func requestCameraPermission() {
        let isUITest = ProcessInfo.processInfo.arguments.contains("-uitest")
        if isUITest {
            viewModelBox.viewModel.onEvent(.permissionsUpdated(
                cameraPermissionGranted: true,
                notificationsPermissionGranted: viewModelBox.state.notificationsPermissionGranted
            ))
            return
        }
        AVCaptureDevice.requestAccess(for: .video) { granted in
            DispatchQueue.main.async {
                viewModelBox.viewModel.onEvent(.permissionsUpdated(
                    cameraPermissionGranted: granted,
                    notificationsPermissionGranted: viewModelBox.state.notificationsPermissionGranted
                ))
            }
        }
    }

    private func requestNotificationPermission() {
        let isUITest = ProcessInfo.processInfo.arguments.contains("-uitest")
        if isUITest {
            viewModelBox.viewModel.onEvent(.permissionsUpdated(
                cameraPermissionGranted: viewModelBox.state.cameraPermissionGranted,
                notificationsPermissionGranted: true
            ))
            return
        }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            DispatchQueue.main.async {
                viewModelBox.viewModel.onEvent(.permissionsUpdated(
                    cameraPermissionGranted: viewModelBox.state.cameraPermissionGranted,
                    notificationsPermissionGranted: granted
                ))
            }
        }
    }
}

public struct PermissionCardView: View {
    public let title: String
    public let description: String
    public let symbol: String
    public let isGranted: Bool
    public let isInteracted: Bool
    public let onRequest: () -> Void

    public var body: some View {
        HStack(spacing: QRAlarmSpace.smallMedium) {
            Image(systemName: symbol)
                .font(.system(size: 22))
                .foregroundColor(QRAlarmColors.gold)
                .frame(width: 34)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                Text(description)
                    .font(.system(size: 13))
                    .foregroundColor(QRAlarmColors.nobel)
            }

            Spacer()

            Button(isGranted || isInteracted ? "Done" : "Allow") {
                onRequest()
            }
            .font(.system(size: 13, weight: .bold))
            .foregroundColor(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isGranted || isInteracted ? Color.green.opacity(0.65) : QRAlarmColors.butterflyBush)
            )
            .accessibilityIdentifier("permission_allow_\(title.lowercased())")
        }
        .qrAlarmCard(theme: .default)
    }
}

public final class PermissionsPageObservable: ObservableObject {
    public let viewModel: PermissionsViewModel
    @Published public var state: PermissionsPageState
    private var cancellable: AnyCancellable?

    public init(viewModel: PermissionsViewModel) {
        self.viewModel = viewModel
        self.state = viewModel.state
        self.cancellable = viewModel.stateBox.publisher.sink { [weak self] newState in
            self?.state = newState
        }
    }
}

// MARK: - Optimization Guide (3 Pages: Background Work, Best Settings, Fully Optimize)

public struct OptimizationGuideView: View {
    @EnvironmentObject private var appEnv: AppEnvironment
    public let isLaunchedFromMenu: Bool
    public let onBack: () -> Void

    @State private var currentPage: Int = 0
    @State private var viewModel: OptimizationViewModel?
    @State private var buttonsDisabledTimeout: Int = 0

    public init(isLaunchedFromMenu: Bool, onBack: @escaping () -> Void) {
        self.isLaunchedFromMenu = isLaunchedFromMenu
        self.onBack = onBack
    }

    public var body: some View {
        ZStack {
            QRAlarmGradientBackground(theme: appEnv.theme)

            VStack(spacing: 0) {
                TopBarView(title: "Optimize QRAlarm", leadingAction: onBack)

                VStack(alignment: .leading, spacing: QRAlarmSpace.small) {
                    Text("Ensure the best performance!")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Text("The following settings will help QRAlarm work best in your system to deliver you the best mornings ever!")
                        .font(.system(size: 14))
                        .foregroundColor(QRAlarmColors.nobel)
                }
                .padding(.horizontal, QRAlarmSpace.medium)
                .padding(.top, QRAlarmSpace.medium)

                Divider().background(Color.white.opacity(0.25)).padding(.vertical, QRAlarmSpace.small)

                TabView(selection: $currentPage) {
                    backgroundWorkPage.tag(0)
                    bestSettingsPage.tag(1)
                    fullyOptimizePage.tag(2)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                Divider().background(Color.white.opacity(0.25))

                HStack(spacing: QRAlarmSpace.medium) {
                    Button("Previous") {
                        if currentPage > 0 {
                            currentPage -= 1
                        }
                    }
                    .disabled(currentPage == 0 || buttonsDisabledTimeout > 0)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(currentPage == 0 ? QRAlarmColors.mobster : .white)

                    Button {
                        if currentPage == 2 {
                            onBack()
                        } else {
                            currentPage += 1
                        }
                    } label: {
                        Text(currentPage == 2 ? "Let's go!" : "Next step")
                    }
                    .disabled(buttonsDisabledTimeout > 0)
                    .qrAlarmPrimaryButtonStyle()
                    .accessibilityIdentifier("optimization_next_button")
                }
                .padding(QRAlarmSpace.medium)
            }
        }
        .onAppear {
            if viewModel == nil {
                viewModel = OptimizationViewModel(
                    isLaunchedFromMenu: isLaunchedFromMenu,
                    userDataRepository: appEnv.container.userDataRepository,
                    checkBatteryOptimization: { true }
                )
            }
        }
    }

    private var backgroundWorkPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: QRAlarmSpace.medium) {
                Text("Enable background work")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundColor(.white)
                Text("Do not allow the system to interfere with your alarms and sleep assured!")
                    .font(.system(size: 15))
                    .foregroundColor(QRAlarmColors.nobel)

                Text("Work in background is enabled. Good job!")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(QRAlarmColors.azureRadiance)
                    .padding(.top, 8)

                Button("Open iOS Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .qrAlarmPrimaryButtonStyle()
            }
            .qrAlarmCard(theme: appEnv.theme)
            .padding(QRAlarmSpace.medium)
        }
    }

    private var bestSettingsPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: QRAlarmSpace.smallMedium) {
                Text("Ensure the best settings possible")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundColor(.white)
                Text("Make sure these settings are enabled as well:")
                    .font(.system(size: 14))
                    .foregroundColor(QRAlarmColors.nobel)

                settingHighlightRow(title: "Keep ringer on", detail: "Don't allow silent modes which could disrupt the alarm sound.")
                settingHighlightRow(title: "Display on lock screen", detail: "Alarms will be quickly available when they ring.")
                settingHighlightRow(title: "Non-stop mode", detail: "Keep alarm screen up during snooze and between chained alarms.")
                settingHighlightRow(title: "Allow Notifications & Critical Alerts", detail: "Ensure alarms always alert you on time.")

                Button("Open App Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .qrAlarmPrimaryButtonStyle()
                .padding(.top, 8)
            }
            .qrAlarmCard(theme: appEnv.theme)
            .padding(QRAlarmSpace.medium)
        }
    }

    private func settingHighlightRow(title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
            Text(detail)
                .font(.system(size: 13))
                .foregroundColor(QRAlarmColors.nobel)
        }
        .padding(.vertical, 4)
    }

    private var fullyOptimizePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: QRAlarmSpace.medium) {
                Text("Fully optimize for your system")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundColor(.white)
                Text("Some systems impose restrictions on background apps. Check dontkillmyapp.com and keep battery optimization disabled for QRAlarm.")
                    .font(.system(size: 14))
                    .foregroundColor(QRAlarmColors.nobel)

                Button("Open dontkillmyapp.com") {
                    if let url = URL(string: "https://dontkillmyapp.com/") {
                        UIApplication.shared.open(url)
                    }
                }
                .qrAlarmSecondaryButtonStyle()
            }
            .qrAlarmCard(theme: appEnv.theme)
            .padding(QRAlarmSpace.medium)
        }
    }
}
