import AppKit
import Sparkle
import XCTest
@testable import Scratchpad

extension SPUStandardUpdaterController {
    /// An updater that never starts, so tests make no network requests.
    static func idle() -> SPUStandardUpdaterController {
        SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)
    }
}

final class UpdaterTests: XCTestCase {
    func testUpdateCommandsReachSparkle() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let coordinator = try NoteCoordinator(store: SessionStore(directory: directory))
        let updaterController = SPUStandardUpdaterController.idle()
        let oldMenu = NSApp.mainMenu
        defer { NSApp.mainMenu = oldMenu }

        ApplicationMenu.install(coordinator: coordinator, updaterController: updaterController)
        let command = try XCTUnwrap(NSApp.mainMenu?.items.first?.submenu?.item(withTitle: "Check for Updates…"))
        XCTAssertTrue(command.target === updaterController)
        XCTAssertEqual(command.action, #selector(SPUStandardUpdaterController.checkForUpdates(_:)))

        let status = StatusItemController(coordinator: coordinator, updaterController: updaterController)
        let menu = try XCTUnwrap(status.statusItem.menu)
        status.menuNeedsUpdate(menu)
        let statusCommand = try XCTUnwrap(menu.item(withTitle: "Check for Updates…"))
        XCTAssertTrue(statusCommand.target === status)
        // An updater that hasn't started can't check, so the command must be disabled.
        XCTAssertFalse(status.validateMenuItem(statusCommand))
    }

    func testBundleRequiresSignedUpdatesFromGitHub() throws {
        let info = try XCTUnwrap(Bundle.main.infoDictionary)
        XCTAssertEqual(info["SUFeedURL"] as? String, "https://github.com/nikstar/scratchpad-app/releases/latest/download/appcast.xml")
        let key = try XCTUnwrap(info["SUPublicEDKey"] as? String)
        XCTAssertEqual(Data(base64Encoded: key)?.count, 32)
        XCTAssertEqual(info["SURequireSignedFeed"] as? Bool, true)
        XCTAssertEqual(info["SUVerifyUpdateBeforeExtraction"] as? Bool, true)
        XCTAssertEqual(info["SUEnableAutomaticChecks"] as? Bool, false)
        // The sandboxed app can't launch Sparkle's installer without this service.
        XCTAssertEqual(info["SUEnableInstallerLauncherService"] as? Bool, true)
    }
}
