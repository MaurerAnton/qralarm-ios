// SPDX-License-Identifier: GPL-3.0-only
import XCTest

final class QRAlarmUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launchSkippingOnboarding() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-uitest-skip-onboarding"]
        app.launch()
        return app
    }

    func testOnboardingWalkthrough() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-uitest-fresh-onboarding"]
        app.launch()

        XCTAssertTrue(app.buttons["onboarding_primary_button"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons["onboarding_primary_button"].label, "Get started")

        // Page 1 -> Page 2 (Oversleeping)
        app.buttons["onboarding_primary_button"].tap()
        XCTAssertTrue(app.otherElements["onboarding_oversleeping_page"].waitForExistence(timeout: 5))

        // Page 2 -> Page 3 (How It Works)
        app.buttons["onboarding_primary_button"].tap()
        XCTAssertTrue(app.otherElements["onboarding_how_it_works_page"].waitForExistence(timeout: 5))

        // Back button returns to Oversleeping page
        XCTAssertTrue(app.buttons["onboarding_back_button"].exists)
        app.buttons["onboarding_back_button"].tap()
        XCTAssertTrue(app.otherElements["onboarding_oversleeping_page"].waitForExistence(timeout: 5))

        // Continue to Page 3 -> Page 4 -> Page 5 (Permissions)
        app.buttons["onboarding_primary_button"].tap()
        XCTAssertTrue(app.otherElements["onboarding_how_it_works_page"].waitForExistence(timeout: 5))
        app.buttons["onboarding_primary_button"].tap()
        XCTAssertTrue(app.otherElements["onboarding_social_proof_page"].waitForExistence(timeout: 5))
        app.buttons["onboarding_primary_button"].tap()
        XCTAssertTrue(app.otherElements["onboarding_permissions_page"].waitForExistence(timeout: 5))

        // Interact with camera & notifications permissions to unlock Let's go!
        app.buttons["permission_allow_camera"].tap()
        app.buttons["permission_allow_notifications"].tap()

        let letsGo = app.buttons["onboarding_primary_button"]
        XCTAssertTrue(letsGo.waitForExistence(timeout: 5))
        letsGo.tap()

        // Arrives on Home
        XCTAssertTrue(app.buttons["home_add_alarm_button"].waitForExistence(timeout: 10))
    }

    func testCreateEditToggleCopySkipAndDeleteAlarm() {
        let app = launchSkippingOnboarding()
        XCTAssertTrue(app.buttons["home_add_alarm_button"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["No alarms"].exists)

        // Open Add Alarm
        app.buttons["home_add_alarm_button"].tap()
        XCTAssertTrue(app.buttons["alarm_time_button"].waitForExistence(timeout: 10))

        // Set label
        let labelField = app.textFields["alarm_label_textfield"]
        XCTAssertTrue(labelField.waitForExistence(timeout: 5))
        labelField.tap()
        labelField.typeText("Morning Standup")

        // Open repeat sheet and choose Everyday
        app.buttons["setting_repeating"].tap()
        XCTAssertTrue(app.buttons["repeat_option_everyday"].waitForExistence(timeout: 5))
        app.buttons["repeat_option_everyday"].tap()
        app.buttons["repeat_sheet_save_button"].tap()

        // Open snooze sheet and choose 2 snoozes
        app.buttons["setting_snooze"].tap()
        XCTAssertTrue(app.buttons["snooze_count_option_2"].waitForExistence(timeout: 5))
        app.buttons["snooze_count_option_2"].tap()
        app.buttons["snooze_sheet_save_button"].tap()

        // Open ringtone sheet and preview + select Kalimba
        app.buttons["setting_ringtone"].tap()
        XCTAssertTrue(app.buttons["ringtone_preview_KALIMBA"].waitForExistence(timeout: 5))
        app.buttons["ringtone_preview_KALIMBA"].tap()
        app.buttons["ringtone_option_KALIMBA"].tap()
        app.buttons["ringtone_sheet_save_button"].tap()

        // Open Advanced settings and toggle open code link
        app.buttons["nav_advanced_settings"].tap()
        XCTAssertTrue(app.switches["advanced_open_link_toggle"].waitForExistence(timeout: 5))
        app.switches["advanced_open_link_toggle"].tap()
        app.buttons["nav_back_button"].tap()

        // Save alarm
        app.buttons["nav_trailing_button"].tap()

        // Back on Home, alarm card exists
        XCTAssertTrue(app.buttons["home_add_alarm_button"].waitForExistence(timeout: 10))
        let card = app.otherElements["alarm_card_1"]
        XCTAssertTrue(card.waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Morning Standup"].exists)

        // Toggle skip next alarm
        let skipButton = app.buttons["alarm_skip_1"]
        XCTAssertTrue(skipButton.waitForExistence(timeout: 5))
        skipButton.tap()
        XCTAssertTrue(app.staticTexts["Skipping next"].waitForExistence(timeout: 5))

        // Copy alarm
        app.buttons["alarm_copy_1"].tap()
        XCTAssertTrue(app.otherElements["alarm_card_2"].waitForExistence(timeout: 5))

        // Disable alarm 2
        app.switches["alarm_toggle_2"].tap()
        XCTAssertTrue(app.staticTexts["Non-active alarms"].waitForExistence(timeout: 5))

        // Delete alarm 2 via confirmation dialog
        app.buttons["alarm_delete_2"].tap()
        XCTAssertTrue(app.buttons["dialog_positive_button"].waitForExistence(timeout: 5))
        app.buttons["dialog_positive_button"].tap()
        XCTAssertFalse(app.otherElements["alarm_card_2"].exists)
    }

    func testMenuSettingsBackupCodesEmergencyAndTheme() {
        let app = launchSkippingOnboarding()
        XCTAssertTrue(app.buttons["nav_back_button"].waitForExistence(timeout: 10))

        // Open Menu via hamburger button inside home_top_bar
        app.buttons["nav_back_button"].tap()
        XCTAssertTrue(app.buttons["menu_codes_management"].waitForExistence(timeout: 5))

        // Codes management
        app.buttons["menu_codes_management"].tap()
        XCTAssertTrue(app.staticTexts["Codes management"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["No default code yet"].exists)
        app.buttons["nav_back_button"].tap()

        // Emergency task settings
        XCTAssertTrue(app.buttons["menu_emergency_settings"].waitForExistence(timeout: 5))
        app.buttons["menu_emergency_settings"].tap()
        XCTAssertTrue(app.buttons["emergency_preview_button"].waitForExistence(timeout: 5))
        app.buttons["emergency_preview_button"].tap()
        XCTAssertTrue(app.buttons["emergency_start_button"].waitForExistence(timeout: 5))
        app.buttons["emergency_start_button"].tap()
        XCTAssertTrue(app.buttons["emergency_match_button"].waitForExistence(timeout: 5))
        app.buttons["emergency_close_button"].tap()
        XCTAssertTrue(app.buttons["emergency_preview_button"].waitForExistence(timeout: 5))
        app.buttons["nav_back_button"].tap()

        // Theme
        XCTAssertTrue(app.buttons["menu_theme"].waitForExistence(timeout: 5))
        app.buttons["menu_theme"].tap()
        XCTAssertTrue(app.switches["theme_dynamic_toggle"].waitForExistence(timeout: 5))
        app.switches["theme_dynamic_toggle"].tap()
        app.buttons["nav_back_button"].tap()

        // Backup
        XCTAssertTrue(app.buttons["menu_backup"].waitForExistence(timeout: 5))
        app.buttons["menu_backup"].tap()
        XCTAssertTrue(app.buttons["backup_export_button"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["backup_import_button"].exists)
        app.buttons["nav_back_button"].tap()

        // QRAlarm PRO
        XCTAssertTrue(app.buttons["menu_qralarm_pro"].waitForExistence(timeout: 5))
        app.buttons["menu_qralarm_pro"].tap()
        XCTAssertTrue(app.staticTexts["Upgrade QRAlarm PRO"].waitForExistence(timeout: 5))
        app.buttons["Continue with Free Version"].tap()

        // Close menu
        app.buttons["nav_back_button"].tap()
        XCTAssertTrue(app.buttons["home_add_alarm_button"].waitForExistence(timeout: 5))
    }

    func testRingingAlarmSnoozeAndScanToStop() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-uitest-skip-onboarding", "-uitest-ringing", "-uitest-simulate-scan", "QRAlarm-Default-Code"]
        app.launch()

        XCTAssertTrue(app.buttons["alarm_ringing_stop_button"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Morning Workout"].exists)
        XCTAssertTrue(app.staticTexts["Kitchen Counter"].exists)

        // Tap STOP -> opens Disable Alarm Scanner
        app.buttons["alarm_ringing_stop_button"].tap()
        XCTAssertTrue(app.buttons["scanner_simulate_scan_button"].waitForExistence(timeout: 8))

        // Simulate scanning matching QR code -> dismisses alarm and returns Home
        app.buttons["scanner_simulate_scan_button"].tap()
        XCTAssertTrue(app.buttons["home_add_alarm_button"].waitForExistence(timeout: 8))
    }

    func testRingingAlarmSnoozeFlow() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-uitest-skip-onboarding", "-uitest-ringing"]
        app.launch()

        XCTAssertTrue(app.buttons["alarm_ringing_snooze_button"].waitForExistence(timeout: 10))
        app.buttons["alarm_ringing_snooze_button"].tap()
        XCTAssertTrue(app.buttons["home_add_alarm_button"].waitForExistence(timeout: 8))
    }
}
