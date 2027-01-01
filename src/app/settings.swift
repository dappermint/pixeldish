import ServiceManagement
import SwiftUI

private typealias ViewState<Value> = State<Value>

struct SettingsView: View {
    @AppStorage("animate") private var animate = true
    @AppStorage("hyper") private var hyper = false
    @AppStorage("fps") private var fps = 60.0
    @AppStorage("scaleWallpaperDetail") private var scaleDetail = false
    @AppStorage("autoShuffle") private var autoShuffle = false
    @AppStorage("shuffleSavedOnly") private var savedOnly = false
    @ViewState private var login = SMAppService.mainApp.status
    @ViewState private var error: String?

    var body: some View {
        Form {
            Section {
                Toggle("Open at Login", isOn: Binding(
                    get: { login == .enabled || login == .requiresApproval },
                    set: setLogin
                ))
                if login == .requiresApproval {
                    Button("Allow Pixeldish in Login Items…") { SMAppService.openSystemSettingsLoginItems() }
                }
                if let error { Text(error).foregroundStyle(.secondary) }
            }
            Section("Wallpaper") {
                Toggle("Animate Wallpapers", isOn: $animate)
                Toggle("Scale Detail with Pixel Size", isOn: $scaleDetail)
                    .help("Larger pixels soften wallpaper detail to save GPU time. Exports stay full resolution.")
                Toggle("Use Maximum Refresh Rate", isOn: $hyper)
                    .help("Draw at the display’s highest refresh rate. This uses more power.")
                    .disabled(!animate)
                LabeledContent("Simulation Frame Rate") {
                    Slider(value: $fps, in: 15 ... 120, step: 5) { Text("Frames per second") }
                        .labelsHidden()
                    Text("\(Int(fps)) fps").monospacedDigit().frame(width: 64, alignment: .trailing)
                }
                .disabled(hyper || !animate)
                Text("Applies to Pipes, Protodisk, Magnetar and Wake. Low Power Mode pauses animation.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section("Shuffle") {
                Toggle("Shuffle Every Hour", isOn: $autoShuffle)
                Picker("Choose From", selection: $savedOnly) {
                    Text("Generated Patterns").tag(false)
                    Text("Library").tag(true)
                }
                Text("Each display shuffles independently unless it mirrors the main display.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 540)
        .onChange(of: [animate, hyper, autoShuffle, savedOnly]) { _, _ in
            Config.save()
            error = Config.lastError
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            login = SMAppService.mainApp.status
        }
    }

    private func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            error = nil
        } catch {
            self.error = "Couldn’t update Login Items. \(error.localizedDescription)"
        }
        login = SMAppService.mainApp.status
    }
}
