import ToolboxCore

@MainActor enum ScreenPreferenceChecks {
    static var cases: [(String, () throws -> Void)] { [
        ("testNormalStartupDoesNotWakeUnrelatedPhones", {
            var policy = ScreenPowerPolicy()
            expect(policy.update(sessions: [10: "PHONE"], readySerials: ["PHONE", "OTHER"], turnScreenOff: false).isEmpty)
        }),
        ("testLiveScreenSwitchTargetsActivePhonesWithoutRestart", {
            var policy = ScreenPowerPolicy()
            _ = policy.update(sessions: [10: "PHONE"], readySerials: ["PHONE", "OTHER"], turnScreenOff: false)
            expectEqual(policy.update(sessions: [10: "PHONE"], readySerials: ["PHONE", "OTHER"], turnScreenOff: true), ["PHONE": true])
            policy.completed(serial: "PHONE", turnScreenOff: true, success: true)
            expect(policy.update(sessions: [10: "PHONE"], readySerials: ["PHONE"], turnScreenOff: true).isEmpty)
            expectEqual(policy.update(sessions: [10: "PHONE"], readySerials: ["PHONE"], turnScreenOff: false), ["PHONE": false])
        }),
        ("testLastMirrorClosureRestoresScreenIncludingLateOffCompletion", {
            var policy = ScreenPowerPolicy()
            _ = policy.update(sessions: [10: "PHONE", 11: "PHONE"], readySerials: ["PHONE"], turnScreenOff: true)
            expect(policy.update(sessions: [11: "PHONE"], readySerials: ["PHONE"], turnScreenOff: true).isEmpty)
            expectEqual(policy.update(sessions: [:], readySerials: ["PHONE"], turnScreenOff: true), ["PHONE": false])
            policy.completed(serial: "PHONE", turnScreenOff: true, success: true)
            expect(policy.update(sessions: [:], readySerials: ["PHONE"], turnScreenOff: true).isEmpty)
        }),
        ("testDisconnectDefersRestorationUntilPhoneReconnects", {
            var policy = ScreenPowerPolicy()
            _ = policy.update(sessions: [10: "PHONE"], readySerials: ["PHONE"], turnScreenOff: true)
            policy.completed(serial: "PHONE", turnScreenOff: true, success: true)
            expect(policy.update(sessions: [:], readySerials: [], turnScreenOff: false).isEmpty)
            expectEqual(policy.update(sessions: [:], readySerials: ["PHONE"], turnScreenOff: false), ["PHONE": false])
        }),
        ("testQuitRestoresAppliedAndPendingOffWithoutTouchingOthers", {
            var policy = ScreenPowerPolicy()
            _ = policy.update(sessions: [10: "PHONE"], readySerials: ["PHONE", "OTHER"], turnScreenOff: true)
            expectEqual(policy.restoreAll(), ["PHONE": false])
            policy.completed(serial: "PHONE", turnScreenOff: true, success: true)
            expectEqual(policy.restoreAll(), ["PHONE": false])
        }),
        ("testReopenedSessionReappliesScreenPreference", {
            var policy = ScreenPowerPolicy()
            _ = policy.update(sessions: [10: "PHONE"], readySerials: ["PHONE"], turnScreenOff: true)
            expectEqual(policy.update(sessions: [11: "PHONE"], readySerials: ["PHONE"], turnScreenOff: true), ["PHONE": true])
        }),
        ("testFailedOffStillRestoresPossiblyDarkPhone", {
            var policy = ScreenPowerPolicy()
            _ = policy.update(sessions: [10: "PHONE"], readySerials: ["PHONE"], turnScreenOff: true)
            policy.completed(serial: "PHONE", turnScreenOff: true, success: false)
            expectEqual(policy.update(sessions: [:], readySerials: ["PHONE"], turnScreenOff: true), ["PHONE": false])
        }),
        ("testOlderOnCompletionCannotClearNewerOffRestoration", {
            var policy = ScreenPowerPolicy()
            _ = policy.update(sessions: [10: "PHONE"], readySerials: ["PHONE"], turnScreenOff: true)
            policy.completed(serial: "PHONE", turnScreenOff: true, success: true)
            _ = policy.update(sessions: [10: "PHONE"], readySerials: ["PHONE"], turnScreenOff: false)
            _ = policy.update(sessions: [10: "PHONE"], readySerials: ["PHONE"], turnScreenOff: true)
            policy.completed(serial: "PHONE", turnScreenOff: false, success: true)
            policy.completed(serial: "PHONE", turnScreenOff: true, success: false)
            expectEqual(policy.update(sessions: [:], readySerials: ["PHONE"], turnScreenOff: true), ["PHONE": false])
        }),
        ("testLiveScreenControlDoesNotLeavePowerFlagsInClient", {
            let device = ADBDevice(serial: "PHONE", state: .device, usbPath: "1", model: "Phone")
            let args = ScrcpyCommand.arguments(for: device)
            expect(!args.contains("--turn-screen-off"))
            expect(!args.contains("--stay-awake"))
        })
    ] }
}
