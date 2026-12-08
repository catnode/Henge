import SwiftUI

struct SettingsView: View {
    @ObservedObject private var jit = JITCoordinator.shared
    @AppStorage(JITCoordinator.autoEnableKey) private var jitAtLaunch = false
    @AppStorage(HardwareMouse.speedKey) private var mouseSpeed = 1.0
    @AppStorage(HardwareMouse.reverseKey) private var reverseScrolling = false
    @AppStorage(HardwareMouse.scrollSpeedKey) private var scrollSpeed = 0.3
    @AppStorage(VolumeClicks.inputModeKey) private var inputMode = VolumeClicks.InputMode.touchscreen
    @AppStorage(VolumeClicks.modeKey) private var volumeMode = VolumeClicks.Mode.delayHold
    @AppStorage(VolumeClicks.swapKey) private var swapButtons = false
    @AppStorage(PhysicalMouseButtons.swapKey) private var swapMouseButtons = false
    @AppStorage(HardwareMouse.followKey) private var followPointer = !Device.isPad
    @AppStorage(Device.followPostureKey) private var screenFollows = false
    @AppStorage(Device.zoomKey) private var screenZoom = 125
    @AppStorage(Device.cornerInsetKey) private var cornerInset = 0
    @AppStorage(MacKeyboard.compactKey) private var compactKeys = true
    @AppStorage(MacKeyboard.hidesKey) private var hidesKeysForKeyboard = false
    @AppStorage(EngineTuning.refreshKey) private var refreshRate = 60
    @AppStorage(EngineTuning.fastFlushKey) private var fastFlush = true
    @AppStorage(EngineTuning.wfiSpinKey) private var wfiSpin = false
    @AppStorage(EngineTuning.superblocksKey) private var superblocks = false
    @AppStorage(EngineTuning.groupsKey) private var groups = false
    @AppStorage(EngineTuning.vblankKey) private var vblank = false
    @AppStorage(Installer.newDiskKey) private var newDiskGB = 64
    @AppStorage(JITBootstrap.codeCacheKey) private var codeCacheMB = JITBootstrap.defaultCodeCacheMB
    @AppStorage(DeskAppearance.key) private var appearance = DeskAppearance.system
    @AppStorage(InstantResume.key) private var instantResume = false
    @AppStorage(MacAppsFeature.key) private var macApps = false

    /// The second footer paragraph: how you click, given the selected input mode.
    private var inputDescription: String {
        if inputMode == .touchscreen {
            return "Tap to click once. Tap then hold to begin dragging. Quickly tap with two fingers to right-click."
        }
        switch volumeMode {
        case .delayHold:
            return "Delay hold waits to see if you're holding or just clicking the volume button, which results in all clicks being ~0.5s long."
        case .tapThenDrag:
            return "Tap then drag waits to see if you're holding or just clicking the volume button, but it unconditionally sends a single click regardless of whether you tap or hold, which results in shorter clicks at the cost of sending a click before holding."
        case .intercept:
            return "Activates the camera in order to intercept volume keys properly. This causes the volume keys to behave in the same way a mouse's buttons do, but it causes higher temperatures, as the camera is always on."
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("JIT") {
                    LabeledContent("Status", value: L(JITBootstrap.ready ? "On" : "Off"))
                    Picker("Method", selection: $jit.method) {
                        ForEach(JITMethod.allCases) { Text(L($0.title)).tag($0) }
                    }
                    Text(L(jit.method == .automatic ? jit.automaticDescription : "Henge uses \(jit.method.title)."))
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Set up JIT") { jit.showSetup = true }
                    Toggle("Turn on JIT when Henge opens", isOn: $jitAtLaunch)
                    if jitAtLaunch {
                        Text("Henge connects LocalDevVPN first when it is off, and comes back.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    LabeledContent("Code region", value: L("\(JITBootstrap.jitBytes >> 20) MB, claimed once per launch"))
                }
                .listRowBackground(Desk.card)
                Section("Memory") {
                    LabeledContent("Extra memory", value: L(Entitlements.increasedMemory ? "On" : "Off"))
                    LabeledContent("Henge's limit", value: ByteText.string(UInt64(Entitlements.memoryLimitAtLaunch)))
                    LabeledContent("Free for Henge", value: ByteText.string(UInt64(henge_available_memory())))
                    Text(L(Entitlements.increasedMemory
                         ? "A Mac's memory is kept out of this limit once JIT is on. If iOS refuses that, it uses free storage instead."
                         : "This install isn't signed with the increased memory limit entitlement. Reinstall Henge with a certificate that has it. Export your Mac first if the reinstall replaces the app's data."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .listRowBackground(Desk.card)
                if Device.isPad || Device.isFoldable {
                    Section(L(Device.isPad ? "Mouse and Trackpad" : "Bluetooth Mouse")) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Pointer speed")
                            Slider(value: $mouseSpeed, in: 0.5...3)
                        }
                        Toggle("Reverse scrolling", isOn: $reverseScrolling)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Scroll speed")
                            Slider(value: $scrollSpeed, in: 0.1...1.5)
                        }
                        if !Device.isPad {
                            Toggle("Mac pointer follows the iPhone's pointer", isOn: $followPointer)
                            Text("The Mac's pointer goes to where the iPhone's own pointer is over the Mac's screen, so there is only one. Turn this off if the pointer jumps or stops. Restart the Mac session to apply.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        Toggle("Swap physical right and middle buttons", isOn: $swapMouseButtons)
                        Text("Only enable this if your physical mouse's right and middle buttons are reversed in the Mac. Touch controls stay unchanged. Restart the Mac session to apply.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Text(L(Device.isPad
                             ? "A Magic Keyboard or a Bluetooth mouse moves the Mac's pointer. Pointer speed changes apply the next time a Mac starts; scroll speed changes apply immediately."
                             : "A Bluetooth keyboard types into the Mac and a Bluetooth mouse moves its pointer while a Mac is running. Pointer speed changes apply the next time a Mac starts; scroll speed changes apply immediately."))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    .listRowBackground(Desk.card)
                }
                if !Device.isPad {
                    Section("Trackpad") {
                        Picker("Input mode", selection: $inputMode) {
                            Text("Touchscreen").tag(VolumeClicks.InputMode.touchscreen)
                            Text("Volume buttons").tag(VolumeClicks.InputMode.volumeButtons)
                        }
                        .pickerStyle(.menu)
                        if inputMode == .volumeButtons {
                            Picker("Button mode", selection: $volumeMode) {
                                Text("Delay hold").tag(VolumeClicks.Mode.delayHold)
                                Text("Tap then drag").tag(VolumeClicks.Mode.tapThenDrag)
                                Text("Camera intercept").tag(VolumeClicks.Mode.intercept)
                            }
                            .pickerStyle(.menu)
                            Toggle("Swap buttons", isOn: $swapButtons)
                        }
                        Text(L("Henge is able to emulate a Magic Trackpad, allowing you to perform native macOS gestures using your device's touchscreen.\n\n\(inputDescription)"))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    .listRowBackground(Desk.card)
                }
                Section("Performance") {
                    Picker("Mac refresh rate", selection: $refreshRate) {
                        Text("30 Hz").tag(30)
                        Text("60 Hz").tag(60)
                        Text("120 Hz").tag(120)
                    }
                    .pickerStyle(.segmented)
                    Toggle("Faster disk writes", isOn: $fastFlush)
                    Toggle("Quicker wake from idle", isOn: $wfiSpin)
                    Toggle("Superblocks (experimental)", isOn: $superblocks)
                    Toggle("Grouped memory accesses (experimental)", isOn: $groups)
                    Toggle("Display refresh events (experimental)", isOn: $vblank)
                    Picker("Code cache", selection: $codeCacheMB) {
                        Text("512 MB").tag(512)
                        Text("1 GB").tag(1024)
                        Text("1.5 GB").tag(1536)
                    }
                    Text("A bigger code cache empties less often and takes more memory (about 1.75 times its size); Henge picks one by its memory limit: 1.5 GB where there is plenty, 512 MB where there is little. Applies the next time Henge opens. If JIT stops turning on, or a Mac closes Henge during setup, choose a smaller one.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text("macOS draws a frame for every refresh: 30 Hz leaves the most of the emulated CPU to apps, at the cost of choppier animation; 60 Hz is smoother. Faster disk writes order them without waiting for a full sync; a sudden power loss could lose the last ones. Quicker wake keeps an idle CPU watching for work for 50 µs, at some battery cost. Superblocks let translated code run past conditional branches. Grouped memory accesses were about 11% faster on an iPad whose Mac kept its CPUs busy. Display refresh events keep animations and video wallpapers from freezing when nothing else draws. Changes apply the next time a Mac starts.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .listRowBackground(Desk.card)
                Section("New Macs") {
                    Picker("Disk size", selection: $newDiskGB) {
                        Text("64 GB").tag(64)
                        Text("128 GB").tag(128)
                        Text("256 GB").tag(256)
                    }
                    Text("The most a newly installed Mac can store. The disk only takes the device's space that the Mac actually fills, so a larger one costs nothing up front. A Mac already installed keeps its size: macOS keeps its recovery system right after its own space, so that space cannot grow in place.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .listRowBackground(Desk.card)
                if Device.isFoldable {
                    Section("Keyboard on the lower half") {
                        Picker("Layout", selection: $compactKeys) {
                            Text("Fits the phone").tag(true)
                            Text("MacBook").tag(false)
                        }
                        .pickerStyle(.segmented)
                        Text("Fits the phone has five rows of larger keys that fill the room, with esc beside the digits. MacBook has a MacBook's six rows and key shapes, with the function keys.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Toggle("Hide it when a real keyboard is connected", isOn: $hidesKeysForKeyboard)
                        Text("Some Bluetooth mice also count as a keyboard: with this on, the drawn keyboard would go while one is connected.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    .listRowBackground(Desk.card)
                    Section("Screen") {
                        Picker("Size of what the Mac shows", selection: $screenZoom) {
                            Text("Standard").tag(100)
                            Text("Larger").tag(125)
                            Text("Large").tag(150)
                            Text("Largest").tag(175)
                        }
                        Text("Larger makes the Mac's text, menus and windows bigger on the phone, with less room on its desktop. It applies the next time a Mac starts.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Picker("Keep clear of the rounded corners", selection: $cornerInset) {
                            Text("Off").tag(0)
                            Text("A little").tag(8)
                            Text("More").tag(14)
                            Text("Fully").tag(20)
                        }
                        Text("The phone's rounded corners cut off the ends of the Mac's menu bar and Dock. This makes the Mac's picture a little smaller so they show, with a thin black edge around it.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Toggle("Screen follows how the phone is held", isOn: $screenFollows)
                        Text("A running Mac's screen changes shape when you turn the phone: it fills the whole phone on its side, and the half above the hinge when upright. Windows may rearrange each time. If the Mac's picture freezes or goes black, turn this off and restart the Mac. Experimental.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    .listRowBackground(Desk.card)
                }
                Section("Instant Resume") {
                    Toggle("Resume where you left off", isOn: $instantResume)
                    Text("When you leave Henge, the running Mac is saved to storage, and opening it again picks up where it was in a few seconds, even after iOS closes Henge. The save is about the size of the Mac's memory in use, compressed. The Mac pauses while Henge is in the background, so its sound stops. Experimental.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .listRowBackground(Desk.card)
                Section("Mac Apps") {
                    Toggle("Mac apps without macOS", isOn: $macApps)
                    Text("Bring in a .dmg or an .app (the + button on Home) and run it inside Henge through its own translation layer, without starting a Mac. Programs without windows run today; apps with windows don't yet. Experimental.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .listRowBackground(Desk.card)
                Section("Appearance") {
                    Picker("Appearance", selection: $appearance) {
                        ForEach(DeskAppearance.allCases) { Text(L($0.title)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Text(L("System follows the \(Device.name)'s Light or Dark setting. Henge stays dark while a Mac is running."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .listRowBackground(Desk.card)
                Section("Log") {
                    ShareLink(item: HengeLog.logFileURL) { Label("Share henge.log", systemImage: "square.and.arrow.up") }
                }
                .listRowBackground(Desk.card)
            }
            .scrollContentBackground(.hidden)
            .background(Desk.page)
            .navigationTitle("Settings")
        }
    }
}
