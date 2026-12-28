// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI
import UIKit

struct CameraTorchView: View {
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
                        Text("Press Camera Control to toggle the native flashlight, even while locked. Camera and Shortcuts stay closed.")
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 12)
                }

                Section {
                    Label("Set Camera Control to None and Single Click in Settings", systemImage: "gearshape.fill")
                } header: {
                    Text("Before activating")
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
