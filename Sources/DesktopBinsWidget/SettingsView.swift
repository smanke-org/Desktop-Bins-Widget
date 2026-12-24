import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject private var hub = MenuHub.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            section("General") {
                AppearancePicker()
                    .fixedSize()
                caption(AppAppearance.footer(appName: "Desktop Bins Widget"))
                    .padding(.bottom, 4)
                Toggle("Open Desktop Bins Widget at login", isOn: $settings.launchAtLogin)
                Toggle("Ask before quitting", isOn: $settings.confirmQuit)
                    .help("Quitting Desktop Bins Widget asks first, so a stray ⌘Q doesn't take your bins off the desktop.")
                Toggle("Show in Dock", isOn: $settings.showInDock)
                    .help("Adds a Dock icon whose right-click menu opens Settings.")
                if !settings.showInDock {
                    Text(AppPresence.dockNote)
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Toggle("Show in menu bar", isOn: $settings.showInMenuBar)
                Toggle("Put in ToolHUD’s menu while ToolHUD is running", isOn: $hub.foldIntoToolHUD)
                    .help("ToolHUD shows this menu as a submenu of its own, and Desktop Bins Widget’s icon leaves the menu bar until ToolHUD quits.")
                if !settings.showInDock && !settings.showInMenuBar {
                    Text(AppPresence.hiddenEverywhereNote(appName: "Desktop Bins Widget", settingsName: "Settings"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Divider()

            section("iCloud and updates") {
                SyncUpdateControls()
            }

            Divider()

            section("Bins") {
                slider(label: "Icon size", value: $settings.iconSize, range: 24...96, step: 8, suffix: "pt")
                slider(label: "Panel opacity", value: $settings.panelOpacity, range: 0.3...1.0, step: 0.05, suffix: "")
                Toggle("Show file names under icons", isOn: $settings.showLabels)
            }

            Divider()

            section("Behavior") {
                Toggle("Click Title Bar to Move", isOn: $settings.requiresCommandToMove)
                    .help("On: hold ⌘ and drag the title bar to move a bin. Off: drag the title bar directly.")
                caption(settings.requiresCommandToMove
                        ? "Hold ⌘ and drag the title bar to move a bin. Stops bins being nudged by accident."
                        : "Drag the title bar directly to move a bin.")

                Toggle("Move Desktop files into bins", isOn: $settings.moveDesktopFiles)
                    .padding(.top, 4)
                caption("A file you drag in from the Desktop moves to the Desktop Bins folder in your home folder, so it isn't shown twice. That folder doesn't sync, so your bins stay on this Mac and other computers just see the file leave their Desktop. Removing it from its bin puts it back on the Desktop. Items from anywhere else are never moved.")

                caption("Items flow in the order you arrange them, so panels never leave gaps. Drag an item within a bin to reorder it.")
                    .padding(.top, 4)
            }

            Divider()

            HStack {
                Button("Reset to Defaults") { settings.resetToDefaults() }
                Spacer()
                Text("Desktop Bins Widget \(AppInfo.displayVersion)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                // The round Help button in the corner, as macOS does.
                HelpButton(topic: "getting-started").fixedSize()
            }
        }
        .padding(20)
        .frame(minWidth: SettingsWindowController.width, maxWidth: .infinity)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
            content()
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func slider(label: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double, suffix: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(label)
                Spacer()
                Text(suffix.isEmpty
                     ? String(format: "%.0f%%", value.wrappedValue * 100)
                     : "\(Int(value.wrappedValue)) \(suffix)")
                    .foregroundColor(.secondary)
                    .monospacedDigit()
            }
            Slider(value: value, in: range, step: step)
        }
    }
}
