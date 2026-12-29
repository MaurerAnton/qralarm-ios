// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import UIKit
import UserNotifications
import QRAlarmCore

@main
public struct QRAlarmApp: App {
    @StateObject private var appEnv: AppEnvironment
    @UIApplicationDelegateAdaptor(QRAlarmAppDelegate.self) private var appDelegate

    public init() {
        let args = ProcessInfo.processInfo.arguments
        let container: AppContainer
        if args.contains("-uitest") {
            container = AppContainer.makeInMemory(clock: FixedClock(date: Date()))
        } else {
            do {
                let db = try QRAlarmDatabase(inMemory: false)
                container = AppContainer(database: db, clock: SystemClock())
            } catch {
                // Fallback to in-memory store if disk database fails to open.
                container = AppContainer.makeInMemory(clock: SystemClock())
            }
        }

        let env = AppEnvironment(container: container)
        self._appEnv = StateObject(wrappedValue: env)
    }

    public var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(appEnv)
                .onAppear {
                    configureNotificationCategoriesAndAuthorization()
                }
        }
    }

    private func configureNotificationCategoriesAndAuthorization() {
        let stopAction = UNNotificationAction(
            identifier: "QRALARM_STOP",
            title: "STOP",
            options: [.foreground]
        )
        let snoozeAction = UNNotificationAction(
            identifier: "QRALARM_SNOOZE",
            title: "SNOOZE",
            options: []
        )
        let category = UNNotificationCategory(
            identifier: "QRALARM_ALARM",
            actions: [stopAction, snoozeAction],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        UNUserNotificationCenter.current().setNotificationCategories([category])
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }
}

public final class QRAlarmAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    public func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .badge])
    }
}
