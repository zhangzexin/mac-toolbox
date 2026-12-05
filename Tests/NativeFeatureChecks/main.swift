import AppKit
import ToolboxCore

@main struct FeatureChecks {
    enum Failure: Error { case check(String) }
    @MainActor static var fixture: Process?
    @MainActor static var recorder: RecordingController?
    @MainActor static var pin: WindowPinController?
    static func expect(_ value: Bool,_ text: String) throws { if !value { throw Failure.check(text) } }
    @MainActor static func wait(_ condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(8)
        while Date()<deadline {
            try? await Task.sleep(for:.milliseconds(80))
            if condition() { return true }
        }
        return false
    }
    @MainActor static func main() {
        setbuf(stdout,nil)
        NSApplication.shared.setActivationPolicy(.accessory)
        Task { @MainActor in
            do { try await verify(); print("13 native media/window checks passed"); fixture?.interrupt(); pin?.stop(); exit(0) }
            catch { print("FAIL",error); recorder?.stop(); pin?.stop(); fixture?.interrupt(); exit(1) }
        }
        NSApplication.shared.run()
    }
    @MainActor static func verify() async throws {
        let domain = "MacToolboxFeatureLanguage." + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        L10n.defaults = defaults
        L10n.resourceDirectory = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources")
        let root = URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        let bridge = root.appendingPathComponent("WindowBridge.dylib")
        let sourceCopy = root.appendingPathComponent("bridge-update-source.dylib")
        try? FileManager.default.removeItem(at: sourceCopy)
        try FileManager.default.copyItem(at: bridge, to: sourceCopy)
        let oldImage = try Data(contentsOf: sourceCopy)
        let protectedEnvironment = WindowBridgeEnvironment.applying(to: ProcessInfo.processInfo.environment, bridge: sourceCopy, pin: false)
        let loadedImage = URL(fileURLWithPath: protectedEnvironment["MAC_TOOLBOX_BRIDGE_PATH"]!)
        try Data("updated app resource".utf8).write(to: sourceCopy)
        try expect(try Data(contentsOf: loadedImage) == oldImage, "App update changed a bridge image already prepared for a running window")
        try? FileManager.default.removeItem(at: sourceCopy)
        print("PASS bridge image survives app resource replacement")
        let state = root.appendingPathComponent("window-state.json")
        try? FileManager.default.removeItem(at:state)
        let child = Process()
        fixture = child
        child.executableURL = root.appendingPathComponent("PinFixture")
        child.arguments = [state.path]
        child.environment = WindowBridgeEnvironment.applying(to:ProcessInfo.processInfo.environment,bridge:bridge,pin:false)
        child.standardOutput = FileHandle.nullDevice; child.standardError = FileHandle.nullDevice
        try child.run()
        func windowState() -> [String:Any]? {
            guard let data = try? Data(contentsOf:state) else { return nil }
            return (try? JSONSerialization.jsonObject(with:data)) as? [String:Any]
        }
        let ready = await wait { windowState() != nil }
        try expect(ready,"Native fixture not started")
        let frame = windowState()!["frame"] as! [Double]
        let p = WindowPinController(); pin = p
        let sessions: [Int32:String] = [child.processIdentifier:"TEST"]
        for desired in [true,false] {
            p.update(sessions:sessions,enabled:desired)
            let settled = await wait { !p.isBusy && (windowState()?["level"] as? Int)==(desired ? 3:0) }
            try expect(settled,"Pin bridge failed to set actual window level")
            try expect(windowState()?["frame"] as? [Double] == frame,"Pin changed window geometry")
            print("PASS native window level \(desired ? "floating":"normal"), same frame")
        }
        for desired in [true,false,true,false] { p.update(sessions:sessions,enabled:desired) }
        let settled = await wait { !p.isBusy && (windowState()?["level"] as? Int)==0 }
        try expect(settled,"Rapid pin toggles ignored latest state")
        try expect(windowState()?["sanitized"] as? Bool == true,"Bridge leaked its injection environment")
        print("PASS rapid pin changes and sanitized child environment")

        p.update(sessions:[Int32.max:"GONE"],enabled:true)
        p.update(sessions:[:],enabled:true)
        let gone = await wait { !p.isBusy }
        try expect(gone && p.unsupportedPIDs.isEmpty,"Closed window left stale unsupported state")
        print("PASS closed window does not leave stale pin errors")
        child.interrupt()
        let late = Process(); fixture = late
        let lateState = root.appendingPathComponent("window-late-state.json")
        try? FileManager.default.removeItem(at:lateState)
        late.executableURL = root.appendingPathComponent("PinFixture")
        late.arguments = [lateState.path,bridge.path]
        late.standardOutput = FileHandle.nullDevice; late.standardError = FileHandle.nullDevice
        try late.run()
        p.update(sessions:[late.processIdentifier:"LATE"],enabled:true)
        let lateReady = await wait {
            let data = try? Data(contentsOf:lateState)
            let value = data.flatMap { try? JSONSerialization.jsonObject(with:$0) } as? [String:Any]
            return !p.isBusy && (value?["level"] as? Int)==3
        }
        try expect(lateReady && p.unsupportedPIDs.isEmpty,"Bridge Ready during pending request was lost")
        print("PASS delayed bridge Ready retries the pending pin request")

        let fake = root.appendingPathComponent("fake-scrcpy.py")
        let script = """
#!/usr/bin/python3
import os,sys,shutil,signal,time
signal.signal(signal.SIGINT,lambda *_:sys.exit(0))
file=sys.argv[sys.argv.index('--record')+1]
shutil.copyfile(os.path.join(os.path.dirname(__file__),'fixture.mp4'),file)
print('INFO: Recording started to mp4 file',flush=True)
while True: time.sleep(0.1)
"""
        try script.write(to:fake,atomically:true,encoding:.utf8)
        try FileManager.default.setAttributes([.posixPermissions:0o755],ofItemAtPath:fake.path)
        let failure = root.appendingPathComponent("fake-failure.sh")
        try "#!/bin/sh\nexit 1\n".write(to:failure,atomically:true,encoding:.utf8)
        try FileManager.default.setAttributes([.posixPermissions:0o755],ofItemAtPath:failure.path)
        let r = RecordingController(directory:root.appendingPathComponent("recordings"),bridge:bridge); recorder = r
        let phone = ADBDevice(serial:"TEST",state:.device,usbPath:"1",model:"Test")
        let adb = URL(fileURLWithPath:"/usr/bin/true")
        try expect(r.start(device:phone,scrcpy:fake,adb:adb),"Recording did not start")
        try expect(!r.start(device:phone,scrcpy:fake,adb:adb),"Duplicate recording was allowed")
        let recording = await wait { r.phase == .recording }
        try expect(recording,"Recording readiness not parsed")
        print("PASS recorder rejects duplicate start and parses ready output")
        let recordingPID = r.processID
        L10n.selection = .english
        try expect(r.actionTitle.hasPrefix("Stop Recording · "), "English recording title was not applied")
        L10n.selection = .simplifiedChinese
        try expect(r.actionTitle.hasPrefix("停止录像 · ") && r.processID == recordingPID && r.phase == .recording, "Language change interrupted the recording")
        print("PASS language changes update recording text without restarting its process")
        r.stopRecording(); r.stopRecording()
        let stopped = await wait { !r.isActive }
        try expect(stopped && r.lastRecording != nil && r.errorMessage == nil,"Recording did not finalize valid video")
        print("PASS repeated stop finalizes playable MP4")
        try expect(r.start(device:phone,scrcpy:failure,adb:adb),"Failure fixture not launched")
        let failed = await wait { !r.isActive }
        try expect(failed && r.errorMessage != nil,"Recorder startup failure was hidden")
        print("PASS failed recording returns idle with an error")
        L10n.selection = .english
        try expect(r.errorMessage == "Recording was not saved completely. Check the recordings folder.", "Stored recording error did not switch to English")
        L10n.selection = .simplifiedChinese
        try expect(r.errorMessage == "录像未完整保存，请打开录像文件夹查看", "Stored recording error did not switch to Chinese")
        print("PASS cached recording errors follow the current language")
        let partial = root.appendingPathComponent("fake-partial.py")
        try script.replacingOccurrences(of:"while True: time.sleep(0.1)",with:"sys.exit(1)").write(to:partial,atomically:true,encoding:.utf8)
        try FileManager.default.setAttributes([.posixPermissions:0o755],ofItemAtPath:partial.path)
        try expect(r.start(device:phone,scrcpy:partial,adb:adb),"Partial fixture not started")
        let partialEnded = await wait { !r.isActive }
        try expect(partialEnded && r.lastRecording != nil && r.errorMessage != nil,"Playable partial recording failure was hidden")
        print("PASS abnormal recording preserves usable video and reports interruption")
        try expect(r.start(device:phone,scrcpy:fake,adb:adb),"Recorder did not recover after failure")
        let again = await wait { r.phase == .recording }
        try expect(again,"Second recording did not start")
        r.prepareToQuit()
        let finalized = await wait { !r.isActive }
        try expect(finalized && r.errorMessage == nil,"Quit did not finish recording")
        try expect(!r.start(device:phone,scrcpy:fake,adb:adb),"Recorder restarted after quit request")
        print("PASS quit preparation finalizes recording and prevents new starts")
    }
}
