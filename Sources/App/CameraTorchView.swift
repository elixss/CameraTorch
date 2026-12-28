// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI
import UIKit

/// How the user wants Camera Control to behave. iOS itself counts the clicks
/// and launches the app, so the choice takes effect in iOS Settings; the
/// flashlight link is the same for both.
enum ClickSetup: String, CaseIterable, Identifiable {
    case flashlightOnly
    case flashlightAndApp

    var id: Self { self }

    var title: String {
        switch self {
        case .flashlightOnly: return "Flashlight only"
        case .flashlightAndApp: return "Flashlight + app"
        }
    }
}

struct CameraTorchView: View {
    @Environment(\.openURL) private var openURL
    @AppStorage("clickSetup") private var setup = ClickSetup.flashlightOnly
    @State private var activating = false
    @State private var linked = false
    @State private var needsRestart = false
    @State private var message: String?

    private var supported: Bool { camera_torch_supported() }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 14) {
                        Image(systemName: "flashlight.on.fill")
                            .font(.system(size: 36, weight: .medium))
                            .foregroundStyle(.yellow)
                            .frame(width: 68, height: 68)
                            .background(.secondary.opacity(0.13), in: RoundedRectangle(cornerRadius: 18))
                        Text("Camera Control, meet Flashlight.")
                            .font(.title2.bold())
                        Text("Press Camera Control to toggle the native flashlight, even while locked. A double click can still open an app.")
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 12)
                }

                Section {
                    Picker("Behavior", selection: $setup) {
                        ForEach(ClickSetup.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    LabeledContent("Single click", value: "Flashlight")
                    if setup == .flashlightAndApp {
                        LabeledContent("Double click", value: "App from Settings")
                    }
                } header: {
                    Text("Camera Control")
                } footer: {
                    if setup == .flashlightAndApp {
                        Text("The flashlight waits about half a second for a second click. A double click leaves it unchanged.")
                    }
                }

                Section {
                    Label("Go to Camera, then Camera Control", systemImage: "1.circle.fill")
                    Label(setup == .flashlightAndApp
                          ? "Under Launch Camera, choose the app to open"
                          : "Under Launch Camera, choose None", systemImage: "2.circle.fill")
                    Label(setup == .flashlightAndApp ? "Select Double Click" : "Select Single Click",
                          systemImage: "3.circle.fill")
                    Button(action: openCameraControlSettings) {
                        Label("Open Settings", systemImage: "gearshape.fill")
                    }
                } header: {
                    Text("Set once in iOS Settings")
                } footer: {
                    Text("iOS applies this choice. You can change it at any time without activating again.")
                }

                Section {
                    Button(action: activate) {
                        HStack {
                            Label(buttonTitle, systemImage: linked ? "checkmark.circle.fill" : "bolt.fill")
                                .fontWeight(.semibold)
                            Spacer()
                            if activating { ProgressView() }
                        }
                        .frame(maxWidth: .infinity, minHeight: 34)
                    }
                    .disabled(activating || linked || needsRestart || !supported)
                } header: {
                    Text("Camera Torch")
                } footer: {
                    Text(statusDetail)
                }

            }
            .navigationTitle("Camera Torch")
            .navigationBarTitleDisplayMode(.large)
            .onAppear(perform: refresh)
            .alert("Camera Torch", isPresented: Binding(
                get: { message != nil },
                set: { if !$0 { message = nil } }
            )) {
                Button("OK") { message = nil }
            } message: {
                Text(message ?? "")
            }
        }
    }

    private var buttonTitle: String {
        if activating { return "Activating…" }
        if linked { return "Active until restart" }
        if needsRestart { return "Restart required" }
        return "Activate Camera Torch"
    }

    private var statusDetail: String {
        if !supported {
            return "Supported builds: iPhone18,2 / 24B156 and iPhone19,4 / 24B91034. Other builds are blocked until their layouts are verified."
        }
        if needsRestart { return "Terminus allows one SpringBoard attempt per boot." }
        return "The link lives only in SpringBoard memory. Activate again after a restart. If another tool already used a SpringBoard RemoteCall this boot, restart first."
    }

    /// The first two links lead straight to the page where iOS allows them.
    /// iOS 27.2 refuses them for ordinary apps. App-prefs links with a path end
    /// in the Apps list there, so the last link opens the Settings start page.
    private func openCameraControlSettings() {
        open(["settings-navigation://com.apple.Settings.Camera/CAMERA_BUTTON_SETTINGS",
              "prefs:root=CAMERA&path=CAMERA_BUTTON_SETTINGS",
              "App-prefs:"][...])
    }

    private func open(_ links: ArraySlice<String>) {
        guard let link = links.first, let url = URL(string: link) else {
            message = "Open Settings, then Camera, then Camera Control."
            return
        }
        openURL(url) { accepted in
            if !accepted { open(links.dropFirst()) }
        }
    }

    private func refresh() {
        linked = camera_torch_linked()
        needsRestart = camera_torch_requires_reboot()
    }

    @MainActor private func activate() {
        refresh()
        guard supported, !activating, !linked, !needsRestart else { return }
        let previousIdleSetting = UIApplication.shared.isIdleTimerDisabled
        UIApplication.shared.isIdleTimerDisabled = true
        activating = true
        Task.detached(priority: .userInitiated) {
            var failure: NSString?
            let success = camera_torch_activate(1.0, &failure)
            let detail = failure as String?
            await MainActor.run {
                UIApplication.shared.isIdleTimerDisabled = previousIdleSetting
                activating = false
                refresh()
                message = success
                    ? "Camera Control now toggles the flashlight. Activate again after a restart."
                    : (detail ?? "Activation could not be confirmed. Restart before retrying.")
            }
        }
    }
}
