import AppKit
import SwiftUI
import SpeakerrAudio
import SpeakerrPresentation

@MainActor
final class TrayController: NSObject {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var advancedWindow: NSWindow?
    private let deviceManager = AudioDeviceManager()

    private let audioEngine: AudioEngine
    private let eqModel: EQModel
    private let updateChecker: UpdateChecker

    init(audioEngine: AudioEngine, eqModel: EQModel, updateChecker: UpdateChecker) {
        self.audioEngine = audioEngine
        self.eqModel = eqModel
        self.updateChecker = updateChecker
        super.init()
        setupStatusItem()
        setupPopover()
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = statusItem.button else { return }
        button.image = NSImage(systemSymbolName: "slider.horizontal.3", accessibilityDescription: "speakerr EQ")
        button.action = #selector(buttonClicked)
        button.target = self
        button.sendAction(on: [.leftMouseDown, .rightMouseDown])
    }

    private func setupPopover() {
        let rootView = ContentView(layout: .compact, onOpenAdvancedWindow: { [weak self] in
            self?.openAdvancedWindow()
        })
        .environmentObject(audioEngine)
        .environmentObject(eqModel)
        .environmentObject(updateChecker)
        // Force active appearance so controls never dim when another app is in focus
        .environment(\.controlActiveState, .active)

        let controller = NSHostingController(rootView: rootView)
        popover = NSPopover()
        popover.contentViewController = controller
        // applicationDefined: we control open/close exclusively — no macOS auto-dismiss
        // that would race with our button action and cause the re-open loop
        popover.behavior = .applicationDefined
        popover.animates = false
    }

    @objc private func buttonClicked() {
        guard let event = NSApp.currentEvent else { return }
        if event.type == .rightMouseDown {
            showContextMenu()
        } else {
            togglePopover()
        }
    }

    private func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    // Set menu temporarily so NSStatusItem shows it, then clear so left-click uses the action again.
    private func showContextMenu() {
        let menu = buildContextMenu()
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    private func buildContextMenu() -> NSMenu {
        let menu = NSMenu()

        let statusTitle = SpeakerrStore.playback?.isRunning == true ? "● Running" : "○ Stopped"
        let statusMenuItem = NSMenuItem(title: statusTitle, action: nil, keyEquivalent: "")
        statusMenuItem.isEnabled = false
        menu.addItem(statusMenuItem)

        menu.addItem(.separator())

        addItem(to: menu,
                title: eqModel.isEnabled ? "Disable Audio Processing" : "Enable Audio Processing",
                action: #selector(toggleEQ))

        let filtersItem = addItem(to: menu,
                                  title: eqModel.isEQFiltersEnabled ? "Disable EQ Filters" : "Enable EQ Filters",
                                  action: #selector(toggleEQFilters))
        filtersItem.isEnabled = eqModel.isEnabled

        let vintageItem = NSMenuItem(title: "Vintage Audio Emulation", action: nil, keyEquivalent: "")
        let vintageSubmenu = NSMenu(title: "Vintage Audio Emulation")

        if eqModel.vintageConfiguration.isConfigured {
            let toggleVintageItem = NSMenuItem(
                title: eqModel.vintageConfiguration.isEnabled ? "Bypass Vintage Emulation" : "Enable Vintage Emulation",
                action: #selector(toggleVintageEnabled),
                keyEquivalent: ""
            )
            toggleVintageItem.target = self
            toggleVintageItem.isEnabled = eqModel.isEnabled
            vintageSubmenu.addItem(toggleVintageItem)
            vintageSubmenu.addItem(.separator())
        }

        for preset in VintagePreset.allCases {
            let item = NSMenuItem(title: preset.rawValue, action: #selector(selectVintagePresetMenuItem(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = preset.rawValue
            if eqModel.selectedVintagePreset == preset && eqModel.vintageConfiguration.isEnabled {
                item.state = .on
            }
            vintageSubmenu.addItem(item)
        }

        vintageSubmenu.addItem(.separator())
        let disableVintageItem = NSMenuItem(title: "Turn Off Vintage Emulation", action: #selector(turnOffVintageAction), keyEquivalent: "")
        disableVintageItem.target = self
        disableVintageItem.isEnabled = eqModel.vintageConfiguration.isConfigured
        vintageSubmenu.addItem(disableVintageItem)

        vintageItem.submenu = vintageSubmenu
        menu.addItem(vintageItem)

        addItem(to: menu, title: "Reset EQ to Flat", action: #selector(resetEQ))

        menu.addItem(.separator())

        addItem(to: menu,
                title: SpeakerrStore.playback?.isRunning == true ? "Stop Audio Engine" : "Start Audio Engine",
                action: #selector(toggleAudio))

        let outputItem = NSMenuItem(title: "Output Speakers", action: nil, keyEquivalent: "")
        let outputSubmenu = NSMenu(title: "Output Speakers")
        deviceManager.refreshDevices()
        let currentUIDs = SpeakerrStore.playback?.selectedOutputUIDs ?? []
        for device in deviceManager.outputDevices {
            let item = NSMenuItem(title: device.name, action: #selector(toggleOutputDeviceMenuItem(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = device.uid
            if currentUIDs.contains(device.uid) {
                item.state = .on
            }
            outputSubmenu.addItem(item)
        }
        if !deviceManager.outputDevices.isEmpty {
            outputSubmenu.addItem(.separator())
        }
        let clearItem = NSMenuItem(title: "Clear Speaker Selection", action: #selector(clearOutputDevicesMenuItem), keyEquivalent: "")
        clearItem.target = self
        clearItem.isEnabled = !currentUIDs.isEmpty
        outputSubmenu.addItem(clearItem)
        outputItem.submenu = outputSubmenu
        menu.addItem(outputItem)

        menu.addItem(.separator())

        addItem(to: menu,
                title: "Speaker Alignment & Calibration…",
                action: #selector(openSpeakerAlignmentAction))

        addItem(to: menu, title: "More Options…", action: #selector(openAdvancedWindowAction), keyEquivalent: ",")

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit speakerr", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quitItem)

        return menu
    }

    @discardableResult
    private func addItem(to menu: NSMenu, title: String, action: Selector, keyEquivalent: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
        item.target = self
        menu.addItem(item)
        return item
    }

    private func syncModelToEngine() {
        audioEngine.setBands(eqModel.parametricBands)
        audioEngine.setBypass(!eqModel.isEnabled)
        audioEngine.setEQFiltersEnabled(eqModel.isEQFiltersEnabled)
        audioEngine.setVintageConfiguration(eqModel.effectiveVintageConfigurationForEngine)
        audioEngine.setPreGain(eqModel.preGain)
        audioEngine.setOutputGain(eqModel.outputGain)

        let selectedUIDs = SpeakerrStore.playback?.selectedOutputUIDs ?? []
        if selectedUIDs.count >= 2 {
            SpeakerrStore.model.updateMasterEQ(bands: eqModel.parametricBands)
            SpeakerrStore.model.updateMasterEQBypass(!eqModel.isEnabled || !eqModel.isEQFiltersEnabled)
            SpeakerrStore.model.updateVintageConfiguration(eqModel.effectiveVintageConfigurationForEngine)
        }
    }

    @objc private func toggleEQ() {
        eqModel.setAudioEnabled(!eqModel.isEnabled)
        syncModelToEngine()
    }

    @objc private func toggleEQFilters() {
        eqModel.setFiltersEnabled(!eqModel.isEQFiltersEnabled)
        syncModelToEngine()
    }

    @objc private func toggleVintageEnabled() {
        eqModel.setVintageEnabled(!eqModel.vintageConfiguration.isEnabled)
        syncModelToEngine()
    }

    @objc private func selectVintagePresetMenuItem(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let preset = VintagePreset(rawValue: raw) else { return }
        eqModel.applyVintagePreset(preset)
        syncModelToEngine()
    }

    @objc private func turnOffVintageAction() {
        eqModel.disableVintageProcessing()
        syncModelToEngine()
    }

    @objc private func resetEQ() {
        eqModel.reset()
        syncModelToEngine()
    }

    @objc private func toggleAudio() {
        SpeakerrStore.playback?.togglePlayback()
    }

    @objc private func toggleOutputDeviceMenuItem(_ sender: NSMenuItem) {
        guard let uid = sender.representedObject as? String else { return }
        var uids = SpeakerrStore.playback?.selectedOutputUIDs ?? []
        if let idx = uids.firstIndex(of: uid) {
            uids.remove(at: idx)
        } else {
            uids.append(uid)
        }
        SpeakerrStore.playback?.selectOutputs(uids)
    }

    @objc private func clearOutputDevicesMenuItem() {
        SpeakerrStore.playback?.selectOutputs([])
    }

    @objc private func cycleOutput() {
        let preferredUIDs = AppSettingsStore.shared.load()?.shortcutOutputDeviceUIDs
        let selectedUID = SpeakerrStore.playback?.selectedOutputUIDs.first
        guard let nextDevice = deviceManager.nextOutputDevice(
            after: deviceManager.outputDevices.first(where: { $0.uid == selectedUID })?.id,
            preferredUIDs: preferredUIDs
        ) else { return }
        SpeakerrStore.playback?.selectOutputs([nextDevice.uid])
    }

    @MainActor @objc private func openSpeakerAlignmentAction() {
        SpeakerrStore.model.presentCalibration()
        MainWindowCoordinator.shared.show()
    }

    @objc private func openAdvancedWindowAction() {
        openAdvancedWindow()
    }

    func openAdvancedWindow() {
        if advancedWindow == nil {
            let rootView = ContentView(layout: .full)
                .environmentObject(audioEngine)
                .environmentObject(eqModel)
                .environmentObject(updateChecker)

            let controller = NSHostingController(rootView: rootView)
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 900, height: 920),
                styleMask: [.titled, .closable, .resizable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.title = "speakerr Advanced"
            window.contentViewController = controller
            window.minSize = NSSize(width: 700, height: 620)
            window.setFrameAutosaveName("speakerrAdvancedWindow")
            window.center()
            advancedWindow = window
        }

        advancedWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
