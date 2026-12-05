import AppKit
import ToolboxCore

@MainActor final class AndroidMirrorModule: NSObject, ToolModule {
    var title: String { L10n.text("Android Mirroring") }
    var onChange: (() -> Void)?
    private let defaults: UserDefaults
    private let placements: WindowPlacementObserver
    private let watcher = ADBWatcher()
    private var paths = ToolPaths.discover()
    private var policy = MirrorPolicy()
    private var externalMirrors = ExistingMirror()
    private var externalLifecycle = ExternalMirrorLifecycle()
    private let screenPower: PhoneScreenController
    private let recorder: RecordingController
    private let pinning: WindowPinController
    private let bridge: URL?
    private var quitting = false
    private var externalExits: [Int32: (id: UUID, source: DispatchSourceProcess)] = [:]
    private var devices: [ADBDevice] = []
    private var mirrors: [String: Process] = [:]
    private var retiring: Set<String> = []
    private var snapshotIsCurrent = false
    private var occupied: Set<String> = []
    private var monitorMessage: String?
    private var launchMessage: String?
    private weak var toggleView: SwitchMenuView?
    private weak var screenToggleView: SwitchMenuView?
    private weak var pinToggleView: SwitchMenuView?
    private weak var recordItem: NSMenuItem?
    private weak var lastRecordingItem: NSMenuItem?
    private weak var stateItem: NSMenuItem?
    private weak var launchItem: NSMenuItem?

    private var autoEnabled: Bool { defaults.bool(forKey: "android.autoMirrorEnabled") }
    var hasPendingAction: Bool { screenPower.isBusy || recorder.isActive || pinning.isBusy }
    var isRecording: Bool { recorder.isActive }
    private var turnScreenOff: Bool { defaults.bool(forKey: "android.turnScreenOff") }
    private var alwaysOnTop: Bool { defaults.bool(forKey: "android.alwaysOnTop") }
    private var usbDevices: [ADBDevice] { devices.filter(\.isUSB) }
    private var readyDevices: [ADBDevice] { snapshotIsCurrent ? usbDevices.filter { $0.state == .device } : [] }
    private var launchableDevices: [ADBDevice] { readyDevices.filter { !occupied.contains($0.serial) && !retiring.contains($0.serial) } }

    var summary: String {
        if paths.adb == nil { return L10n.text("Android tools not found") }
        if paths.scrcpy == nil { return L10n.text("scrcpy not found. Please install it first.") }
        if let monitorMessage { return L10n.text(monitorMessage) }
        if let launchMessage { return L10n.text(launchMessage) }
        if let message = recorder.errorMessage { return message }
        if let message = pinning.errorMessage { return message }
        if let message = screenPower.errorMessage { return message }
        if screenPower.isApplyingPower { return L10n.text("Changing phone screen power…") }
        if usbDevices.contains(where: { $0.state == .unauthorized }) { return L10n.text("Allow USB debugging on your phone") }
        if readyDevices.contains(where: { retiring.contains($0.serial) }) { return L10n.text("Waiting for the previous mirror to close…") }
        if let active = readyDevices.first(where: { occupied.contains($0.serial) }) { return L10n.format("Mirroring · %@", L10n.deviceName(active)) }
        if let ready = readyDevices.first { return L10n.format("Connected · %@", L10n.deviceName(ready)) }
        if !usbDevices.isEmpty { return L10n.text("Phone not ready. Check the connection.") }
        return L10n.text("Waiting for a USB phone")
    }

    init(defaults: UserDefaults = .standard, screenPower: PhoneScreenController? = nil, recorder: RecordingController? = nil, pinning: WindowPinController? = nil, bridge: URL? = Bundle.main.url(forResource: "WindowBridge", withExtension: "dylib")) {
        self.defaults = defaults
        self.screenPower = screenPower ?? PhoneScreenController()
        self.recorder = recorder ?? RecordingController()
        self.pinning = pinning ?? WindowPinController()
        self.bridge = bridge
        placements = WindowPlacementObserver(defaults: defaults)
        super.init()
        self.screenPower.onChange = { [weak self] in self?.updatePresentation() }
        self.recorder.onChange = { [weak self] in self?.updatePresentation() }
        self.pinning.onChange = { [weak self] in self?.updatePresentation() }
        defaults.register(defaults: ["android.autoMirrorEnabled": true, "android.turnScreenOff": false, "android.alwaysOnTop": false])
        watcher.onSnapshot = { [weak self] devices in
            guard let self else { return }
            let present = Set(devices.filter(\.isUSB).map(\.serial))
            self.retiring.formUnion(self.mirrors.keys.filter { !present.contains($0) })
            self.devices = devices
            self.snapshotIsCurrent = true
            self.monitorMessage = nil
            self.launchMessage = nil
            self.evaluate()
        }
        watcher.onError = { [weak self] message in
            self?.snapshotIsCurrent = false
            self?.monitorMessage = message
            self?.screenPower.suspendActivity()
            self?.updatePresentation()
        }
    }

    func start() {
        snapshotIsCurrent = false
        paths = .discover()
        if let adb = paths.adb { watcher.start(adb: adb, environment: ToolPaths.environment(adb: adb)) }
        updatePresentation()
    }

    func stop() {
        recorder.stop()
        pinning.stop()
        screenPower.stop()
        placements.stop()
        for watch in externalExits.values { watch.source.cancel() }
        externalExits = [:]
        watcher.stop()
        // Exiting the toolbox must not close a phone window the user is using.
        for mirror in mirrors.values { mirror.terminationHandler = nil }
    }

    func refresh() {
        let previousADB = paths.adb
        paths = .discover()
        if previousADB != paths.adb, let adb = paths.adb {
            snapshotIsCurrent = false
            watcher.start(adb: adb, environment: ToolPaths.environment(adb: adb))
        }
        evaluate()
    }

    private func evaluate() {
        guard !quitting else { updatePresentation(); return }
        let external = externalMirrors.inspect(commandLines: mirrorCommands(), devices: devices)
        syncExternalSessions(external.sessions)
        syncWindowBindings(external.bindings)
        occupied = external.occupied.union(mirrors.filter { $0.value.isRunning }.map(\.key))
        syncScreenPower(external.bindings)
        if snapshotIsCurrent, let serial = recorder.serial, !readyDevices.contains(where: { $0.serial == serial }) { recorder.stopRecording(unexpected: true) }
        let automaticOccupancy = occupied.union(external.ambiguousUSB ? Set(readyDevices.map(\.serial)) : [])
        let candidates = policy.update(devices: devices, enabled: autoEnabled && paths.adb != nil && paths.scrcpy != nil, occupied: automaticOccupancy, deferred: retiring.union(externalLifecycle.deferredSerials), snapshotIsCurrent: snapshotIsCurrent)
        for candidate in candidates { launch(candidate) }
        updatePresentation()
    }

    private func launch(_ device: ADBDevice) {
        guard let scrcpy = paths.scrcpy, let adb = paths.adb else { return }
        guard snapshotIsCurrent, !occupied.contains(device.serial), !retiring.contains(device.serial) else { return }
        policy.recordManualAttempt(serial: device.serial)
        let process = Process()
        process.executableURL = scrcpy
        let placement = placements.restoredPlacement(for: device.serial)
        process.arguments = ScrcpyCommand.arguments(for: device, placement: placement, windowTitle: L10n.format("Android Mirror · %@", L10n.deviceName(device)))
        process.environment = WindowBridgeEnvironment.applying(to: ToolPaths.environment(adb: adb), bridge: bridge, pin: alwaysOnTop)
        // No terminal session or retained device logs. The mirror survives the
        // menu app quitting because its output is not attached to an app pipe.
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let serial = device.serial
        process.terminationHandler = { [weak self] child in
            let pid = child.processIdentifier
            let code = child.terminationStatus
            DispatchQueue.main.async { [weak self] in
                guard let self, self.mirrors[serial]?.processIdentifier == pid else { return }
                self.mirrors.removeValue(forKey: serial)
                self.occupied.remove(serial)
                let wasRetiring = self.retiring.remove(serial) != nil
                if code != 0 && !wasRetiring && self.snapshotIsCurrent && self.devices.contains(where: { $0.serial == serial && $0.state == .device }) {
                    self.launchMessage = "Mirror ended. Choose Mirror Now to retry."
                }
                self.evaluate()
            }
        }
        do {
            try process.run()
            mirrors[serial] = process
            occupied.insert(serial)
            let external = externalMirrors.inspect(commandLines: mirrorCommands(), devices: devices)
            syncWindowBindings(external.bindings)
            syncScreenPower(external.bindings)
            launchMessage = nil
        } catch { launchMessage = "Could not start mirroring. Choose Mirror Now to retry." }
    }

    @objc private func toggleAuto(_ sender: IOSStyleSwitch) {
        defaults.set(sender.state == .on, forKey: "android.autoMirrorEnabled")
        evaluate()
    }

    @objc private func toggleScreenOff(_ sender: IOSStyleSwitch) {
        defaults.set(sender.state == .on, forKey: "android.turnScreenOff")
        evaluate()
    }

    @objc private func togglePin(_ sender: IOSStyleSwitch) {
        defaults.set(sender.state == .on, forKey: "android.alwaysOnTop")
        evaluate()
    }

    @objc private func toggleRecording(_ sender: NSMenuItem) {
        if recorder.isActive { recorder.stopRecording(); return }
        evaluate()
        guard let adb = paths.adb, let scrcpy = paths.scrcpy, !readyDevices.isEmpty else { return }
        let candidates = readyDevices
        var index = 0
        if candidates.count > 1 {
            let alert = NSAlert()
            alert.messageText = L10n.text("Choose a phone to record")
            let picker = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 260, height: 28))
            picker.addItems(withTitles: candidates.map { L10n.deviceName($0) })
            alert.accessoryView = picker
            alert.addButton(withTitle: L10n.text("Start Recording"))
            alert.addButton(withTitle: L10n.text("Cancel"))
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            index = picker.indexOfSelectedItem
        }
        let selected = candidates[index]
        guard readyDevices.contains(where: { $0.serial == selected.serial }) else { return }
        _ = recorder.start(device: selected, scrcpy: scrcpy, adb: adb)
    }

    @objc private func openRecordings(_ sender: Any?) { recorder.showDirectory() }
    @objc private func revealLastRecording(_ sender: Any?) {
        if let url = recorder.lastRecording { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    }

    private func mirrorCommands() -> [Int32: String] {
        ProcessSupport.mirrorCommands().filter { $0.key != recorder.processID }
    }

    func prepareToQuit() { quitting = true; recorder.prepareToQuit(); screenPower.prepareToQuit() }

    private func syncScreenPower(_ external: [Int32: String]) {
        // A stale transport snapshot must not restore power under an active mirror.
        guard snapshotIsCurrent else { return }
        let ready = Set(readyDevices.map(\.serial))
        var sessions = external.filter { ready.contains($0.value) }
        for (serial, process) in mirrors where process.isRunning && ready.contains(serial) {
            sessions[process.processIdentifier] = serial
        }
        screenPower.update(sessions: sessions, readySerials: ready, turnScreenOff: turnScreenOff, adb: paths.adb, scrcpy: paths.scrcpy)
    }

    private func syncWindowBindings(_ external: [Int32: String]) {
        let usbSerials = Set(devices.filter(\.isUSB).map(\.serial))
        var windowBindings = external.filter { usbSerials.contains($0.value) }
        for (serial, process) in mirrors where process.isRunning { windowBindings[process.processIdentifier] = serial }
        placements.updateBindings(windowBindings)
        pinning.update(sessions: windowBindings, enabled: alwaysOnTop)
    }

    private func syncExternalSessions(_ sessions: [Int32: String]) {
        let owned = Set(mirrors.values.map(\.processIdentifier))
        externalLifecycle.update(usbSerials: Set(devices.filter(\.isUSB).map(\.serial)), sessions: sessions.filter { !owned.contains($0.key) })
        let desired = externalLifecycle.processIDs
        for pid in externalExits.keys.filter({ !desired.contains($0) }) {
            externalExits.removeValue(forKey: pid)?.source.cancel()
        }
        for pid in desired where externalExits[pid] == nil {
            let token = UUID()
            let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
            externalExits[pid] = (token, source)
            source.setEventHandler { [weak self] in
                Task { @MainActor [weak self] in
                    guard let self, self.externalExits[pid]?.id == token else { return }
                    self.externalExits.removeValue(forKey: pid)?.source.cancel()
                    self.externalLifecycle.exited(pid: pid)
                    self.evaluate()
                }
            }
            source.resume()
        }
    }

    @objc private func launchManually(_ sender: NSMenuItem) {
        evaluate()
        let candidates = launchableDevices
        guard !candidates.isEmpty else { return }
        var selection = 0
        if candidates.count > 1 {
            let alert = NSAlert()
            alert.messageText = L10n.text("Choose a phone to mirror")
            let picker = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 260, height: 28))
            picker.addItems(withTitles: candidates.map { L10n.deviceName($0) })
            alert.accessoryView = picker
            alert.addButton(withTitle: L10n.text("Mirror"))
            alert.addButton(withTitle: L10n.text("Cancel"))
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            selection = picker.indexOfSelectedItem
        }
        let selected = candidates[selection]
        if readyDevices.contains(where: { $0.serial == selected.serial }) { launch(selected) }
        updatePresentation()
    }

    @objc private func reconnect(_ sender: Any?) {
        monitorMessage = nil
        snapshotIsCurrent = false
        paths = .discover()
        if let adb = paths.adb { watcher.start(adb: adb, environment: ToolPaths.environment(adb: adb)) }
        evaluate()
    }

    func makeMenuItems() -> [NSMenuItem] {
        let switchView = SwitchMenuView(title: L10n.text("USB auto mirroring"), isOn: autoEnabled, identifier: "android.autoMirror", target: self, action: #selector(toggleAuto(_:)))
        toggleView = switchView
        let switchItem = NSMenuItem()
        switchItem.view = switchView
        let screenView = SwitchMenuView(title: L10n.text("Turn off phone screen"), isOn: turnScreenOff, identifier: "android.screenOff", target: self, action: #selector(toggleScreenOff(_:)))
        screenToggleView = screenView
        let screenItem = NSMenuItem()
        screenItem.view = screenView
        let pinView = SwitchMenuView(title: L10n.text("Keep mirror window on top"), isOn: alwaysOnTop, identifier: "android.alwaysOnTop", target: self, action: #selector(togglePin(_:)))
        pinToggleView = pinView
        let pinItem = NSMenuItem()
        pinItem.view = pinView
        let state = NSMenuItem(title: summary, action: nil, keyEquivalent: "")
        state.isEnabled = false
        stateItem = state
        var items = [switchItem, screenItem, pinItem, state]
        let record = NSMenuItem(title: recorder.actionTitle, action: #selector(toggleRecording(_:)), keyEquivalent: "")
        record.identifier = .init("android.record")
        record.target = self
        recordItem = record
        items.append(record)
        let folder = NSMenuItem(title: L10n.text("Open Recordings Folder"), action: #selector(openRecordings(_:)), keyEquivalent: "")
        folder.target = self
        folder.image = NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
        items.append(folder)
        let recent = NSMenuItem(title: L10n.text("Show Last Recording"), action: #selector(revealLastRecording(_:)), keyEquivalent: "")
        recent.target = self
        lastRecordingItem = recent
        items.append(recent)
        let launch = NSMenuItem(title: L10n.text("Mirror Now"), action: #selector(launchManually(_:)), keyEquivalent: "")
        launch.target = self
        launch.image = NSImage(systemSymbolName: "iphone", accessibilityDescription: nil)
        launchItem = launch
        items.append(launch)
        let reconnectItem = NSMenuItem(title: L10n.text("Detect Connection Again"), action: #selector(reconnect(_:)), keyEquivalent: "")
        reconnectItem.target = self
        items.append(reconnectItem)
        updatePresentation()
        return items
    }

    private func updatePresentation() {
        toggleView?.setState(isOn: autoEnabled)
        screenToggleView?.setState(isOn: turnScreenOff)
        pinToggleView?.setState(isOn: alwaysOnTop)
        recordItem?.title = recorder.actionTitle
        recordItem?.isEnabled = !quitting && recorder.phase != .stopping && (recorder.isActive || (!readyDevices.isEmpty && paths.adb != nil && paths.scrcpy != nil))
        recordItem?.image = NSImage(systemSymbolName: recorder.isActive ? "stop.circle.fill" : "record.circle", accessibilityDescription: nil)?.withSymbolConfiguration(.init(paletteColors: [.systemRed]))
        lastRecordingItem?.isHidden = recorder.lastRecording == nil
        stateItem?.title = summary
        launchItem?.title = launchableDevices.count > 1 ? L10n.text("Mirror Now…") : L10n.text("Mirror Now")
        launchItem?.isEnabled = paths.scrcpy != nil && paths.adb != nil && !launchableDevices.isEmpty
        onChange?()
    }
}
