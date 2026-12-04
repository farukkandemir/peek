import SwiftUI

struct PreferencesView: View {
    static let windowID = "preferences"

    let model: PermissionsModel
    let launchAtLogin: LaunchAtLoginModel

    var body: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: Binding(
                    get: { launchAtLogin.isOn },
                    set: { launchAtLogin.set($0) }
                ))
                .accessibilityIdentifier("launchAtLogin")
                if launchAtLogin.status == .needsApproval {
                    HStack {
                        Text("Turned off in System Settings. Allow peek under Login Items.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Open Login Items") { launchAtLogin.openLoginItemsSettings() }
                            .accessibilityIdentifier("launchAtLogin.openSettings")
                    }
                }
                if let failure = launchAtLogin.failure {
                    Text(failure)
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .accessibilityIdentifier("launchAtLogin.failure")
                }
            }

            Section {
                ForEach(Permission.allCases) { permission in
                    PermissionRow(
                        permission: permission,
                        isGranted: model.isGranted(permission),
                        grant: { model.request(permission) }
                    )
                }
            } header: {
                Text("Permissions")
            } footer: {
                if !model.allGranted {
                    Text("peek needs both permissions to work. After you allow Screen Recording, macOS may ask to quit and reopen peek.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .task { await model.watch() }
        // Login Items can be changed in System Settings while this window is open.
        .task {
            while !Task.isCancelled {
                launchAtLogin.refresh()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}

private struct PermissionRow: View {
    let permission: Permission
    let isGranted: Bool
    let grant: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: isGranted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(isGranted ? .green : .orange)
                .imageScale(.large)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(permission.title)
                Text(permission.reason)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(isGranted ? "Granted" : "Not granted")
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("permission.\(permission.rawValue).status")
            if !isGranted {
                Button("Grant Access", action: grant)
                    .accessibilityIdentifier("permission.\(permission.rawValue).grant")
            }
        }
    }
}
