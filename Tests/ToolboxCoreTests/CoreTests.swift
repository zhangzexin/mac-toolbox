import Foundation
import Darwin
import ToolboxCore

@MainActor final class CoreTests {
    private let usb = "PHONE device usb:1-1.2 product:CDY-AN00 model:CDY_AN00 device:HWCDY transport_id:1\n"
    private func devices(_ value: String) -> [ADBDevice] { ADBDevice.parseList(value) }

    // A missing USB check would launch Wi-Fi phones and emulator sessions.
    func testOnlyUSBDevicesAreEligible() {
        let parsed = devices("List of devices attached\n" + usb +
            "192.168.1.3:5555 device product:pixel model:Pixel_9 transport_id:2\n" +
            "emulator-5554 device product:sdk model:Virtual transport_id:3\n")
        expectEqual(parsed.count, 3)
        expectEqual(parsed.filter(\.isUSB).map(\.serial), ["PHONE"])
        expectEqual(parsed[0].name, "CDY AN00")
    }

    func testAuthorizationStateIsPreservedAndNoiseIgnored() {
        let parsed = devices("* daemon started successfully *\n\nLOCKED unauthorized usb:1-2 transport_id:1\nGONE offline usb:1-3\nnot-a-device\n")
        expectEqual(parsed.map(\.state), [.unauthorized, .offline])
        expect(parsed.allSatisfy(\.isUSB))
    }

    // FileHandle chunks can split the length prefix or the payload arbitrarily.
    func testFragmentedFramesAndEmptyDisconnectAreDecodedInOrder() throws {
        var decoder = ADBFrameDecoder()
        expectEqual(try decoder.append(Data("00".utf8)), [])
        expectEqual(try decoder.append(Data("0aUSB dev".utf8)), [])
        expectEqual(try decoder.append(Data("ice0000000aUSB device".utf8)), ["USB device", "", "USB device"])
    }

    func testFrameLengthUsesBytesAndInvalidPrefixIsRejected() throws {
        var decoder = ADBFrameDecoder()
        expectEqual(try decoder.append(Data("0006手机".utf8)), ["手机"])
        expectThrowsError(try decoder.append(Data("zzzz".utf8)))
    }

    func testDisabledSwitchIgnoresConnectionsThenEnablingHandlesCurrentPhone() {
        var policy = MirrorPolicy()
        expect(policy.update(devices: devices(usb), enabled: false, occupied: []).isEmpty)
        expectEqual(policy.update(devices: devices(usb), enabled: true, occupied: []).map(\.serial), ["PHONE"])
    }

    // Removing the attempted set would reopen a manually closed window every event.
    func testManualClosureDoesNotReopenUntilDisconnect() {
        var policy = MirrorPolicy()
        expectEqual(policy.update(devices: devices(usb), enabled: true, occupied: []).count, 1)
        expect(policy.update(devices: devices(usb), enabled: true, occupied: []).isEmpty)
        expect(policy.update(devices: [], enabled: true, occupied: []).isEmpty)
        expectEqual(policy.update(devices: devices(usb), enabled: true, occupied: []).count, 1)
    }

    func testUnauthorizedThenAuthorizedLaunchesOnlyOnce() {
        var policy = MirrorPolicy()
        expect(policy.update(devices: devices("PHONE unauthorized usb:1-1\n"), enabled: true, occupied: []).isEmpty)
        expectEqual(policy.update(devices: devices(usb), enabled: true, occupied: []).count, 1)
        expect(policy.update(devices: devices("PHONE offline usb:1-1\n"), enabled: true, occupied: []).isEmpty)
        expect(policy.update(devices: devices(usb), enabled: true, occupied: []).isEmpty)
    }

    func testOccupiedPhoneIsNotReopenedWhenExternalScrcpyCloses() {
        var policy = MirrorPolicy()
        expect(policy.update(devices: devices(usb), enabled: true, occupied: ["PHONE"]).isEmpty)
        expect(policy.update(devices: devices(usb), enabled: true, occupied: []).isEmpty)
    }

    func testMultipleDevicesAreIndependentAndWirelessNeverLaunches() {
        var policy = MirrorPolicy()
        let snapshot = devices(usb + "OTHER device usb:1-3 model:Pixel_9\n192.168.1.2:5555 device model:Wireless\n")
        expectEqual(policy.update(devices: snapshot, enabled: true, occupied: ["PHONE"]).map(\.serial), ["OTHER"])
    }

    func testArgumentsPassSerialAsOneLiteralArgument() {
        let device = ADBDevice(serial: "phone; touch /tmp/never", state: .device, usbPath: "1-1", model: "Test_Phone")
        let args = ScrcpyCommand.arguments(for: device)
        expectEqual(Array(args.prefix(2)), ["--serial", "phone; touch /tmp/never"])
        expect(args.contains("--window-title"))
    }

    func testExistingMirrorDetectionHonorsExplicitSerialAndUSBSelection() {
        let snapshot = devices(usb + "OTHER device usb:1-3\n")
        expectEqual(ExistingMirror.parse(commandLines: ["/opt/homebrew/bin/scrcpy --serial=PHONE"], devices: snapshot), ["PHONE"])
        expectEqual(ExistingMirror.parse(commandLines: ["/opt/homebrew/bin/scrcpy -s OTHER --window-title Android"], devices: snapshot), ["OTHER"])
        expectEqual(ExistingMirror.parse(commandLines: ["/opt/homebrew/bin/scrcpy --select-usb"], devices: snapshot), [])
        expect(ExistingMirror.parse(commandLines: ["/usr/bin/echo scrcpy --serial PHONE"], devices: snapshot).isEmpty)
    }

    func testRapidReconnectWaitsForPreviousProcessToExit() {
        var policy = MirrorPolicy()
        expectEqual(policy.update(devices: devices(usb), enabled: true, occupied: []).count, 1)
        _ = policy.update(devices: [], enabled: true, occupied: [])
        expect(policy.update(devices: devices(usb), enabled: true, occupied: ["PHONE"], deferred: ["PHONE"]).isEmpty)
        expectEqual(policy.update(devices: devices(usb), enabled: true, occupied: []).map(\.serial), ["PHONE"])
        expect(policy.update(devices: devices(usb), enabled: true, occupied: []).isEmpty)
    }

    func testStaleSnapshotCannotConsumeAnAttemptOrClearHistory() {
        var policy = MirrorPolicy()
        expect(policy.update(devices: devices(usb), enabled: true, occupied: [], snapshotIsCurrent: false).isEmpty)
        expectEqual(policy.update(devices: devices(usb), enabled: true, occupied: []).count, 1)
        _ = policy.update(devices: [], enabled: true, occupied: [], snapshotIsCurrent: false)
        expect(policy.update(devices: devices(usb), enabled: true, occupied: []).isEmpty)
    }

    func testExternalUnscopedProcessKeepsItsOriginalPhoneBinding() {
        var tracker = ExistingMirror()
        let initial = tracker.inspect(commandLines: [42: "/opt/homebrew/bin/scrcpy -d"], devices: devices(usb))
        expectEqual(initial.occupied, ["PHONE"])
        let twoPhones = devices(usb + "OTHER device usb:1-3\n")
        let later = tracker.inspect(commandLines: [42: "/opt/homebrew/bin/scrcpy -d"], devices: twoPhones)
        expectEqual(later.occupied, ["PHONE"])
        expect(!later.ambiguousUSB)
        var policy = MirrorPolicy()
        expectEqual(policy.update(devices: twoPhones, enabled: true, occupied: later.occupied).map(\.serial), ["OTHER"])
    }

    func testAmbiguousExternalProcessDoesNotDisableManualDeviceChoices() {
        var tracker = ExistingMirror()
        let result = tracker.inspect(commandLines: [42: "/opt/homebrew/bin/scrcpy"], devices: devices(usb + "OTHER device usb:1-3\n"))
        expect(result.ambiguousUSB)
        expect(result.occupied.isEmpty)
    }
}

@main struct CoreCheckRunner {
    @MainActor static func main() async {
        let suite = CoreTests()
        let checks: [(String, () throws -> Void)] = [
            ("testOnlyUSBDevicesAreEligible", suite.testOnlyUSBDevicesAreEligible),
            ("testAuthorizationStateIsPreservedAndNoiseIgnored", suite.testAuthorizationStateIsPreservedAndNoiseIgnored),
            ("testFragmentedFramesAndEmptyDisconnectAreDecodedInOrder", suite.testFragmentedFramesAndEmptyDisconnectAreDecodedInOrder),
            ("testFrameLengthUsesBytesAndInvalidPrefixIsRejected", suite.testFrameLengthUsesBytesAndInvalidPrefixIsRejected),
            ("testDisabledSwitchIgnoresConnectionsThenEnablingHandlesCurrentPhone", suite.testDisabledSwitchIgnoresConnectionsThenEnablingHandlesCurrentPhone),
            ("testManualClosureDoesNotReopenUntilDisconnect", suite.testManualClosureDoesNotReopenUntilDisconnect),
            ("testUnauthorizedThenAuthorizedLaunchesOnlyOnce", suite.testUnauthorizedThenAuthorizedLaunchesOnlyOnce),
            ("testOccupiedPhoneIsNotReopenedWhenExternalScrcpyCloses", suite.testOccupiedPhoneIsNotReopenedWhenExternalScrcpyCloses),
            ("testMultipleDevicesAreIndependentAndWirelessNeverLaunches", suite.testMultipleDevicesAreIndependentAndWirelessNeverLaunches),
            ("testArgumentsPassSerialAsOneLiteralArgument", suite.testArgumentsPassSerialAsOneLiteralArgument),
            ("testExistingMirrorDetectionHonorsExplicitSerialAndUSBSelection", suite.testExistingMirrorDetectionHonorsExplicitSerialAndUSBSelection),
            ("testRapidReconnectWaitsForPreviousProcessToExit", suite.testRapidReconnectWaitsForPreviousProcessToExit),
            ("testStaleSnapshotCannotConsumeAnAttemptOrClearHistory", suite.testStaleSnapshotCannotConsumeAnAttemptOrClearHistory),
            ("testExternalUnscopedProcessKeepsItsOriginalPhoneBinding", suite.testExternalUnscopedProcessKeepsItsOriginalPhoneBinding),
            ("testAmbiguousExternalProcessDoesNotDisableManualDeviceChoices", suite.testAmbiguousExternalProcessDoesNotDisableManualDeviceChoices)
        ] + PlacementChecks.cases + ExternalSessionChecks.cases + ScreenPreferenceChecks.cases + RecordingChecks.cases + LocalizationChecks.cases
        for (name, check) in checks {
            let before = CheckState.failures
            do { try check() } catch { CheckState.failures += 1; print("FAIL \(name): \(error)") }
            if before == CheckState.failures { print("PASS \(name)") }
        }
        let beforeWatcher = CheckState.failures
        do { try await WatcherChecks.drainsFinalDisconnectBeforeRetry() }
        catch { CheckState.failures += 1; print("FAIL watcher: \(error)") }
        if beforeWatcher == CheckState.failures { print("PASS testWatcherDrainsFinalDisconnectBeforeRetry") }
        print("\(checks.count + 1) checks, \(CheckState.failures) failures")
        exit(CheckState.failures == 0 ? 0 : 1)
    }
}
