//
//  WineConfigView.swift
//  Rum
//
//  This file is part of Rum.
//
//  Rum is free software: you can redistribute it and/or modify it under the terms
//  of the GNU General Public License as published by the Free Software Foundation,
//  either version 3 of the License, or (at your option) any later version.
//
//  Rum is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
//  without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
//  See the GNU General Public License for more details.
//
//  You should have received a copy of the GNU General Public License along with Rum.
//  If not, see https://www.gnu.org/licenses/.
//

import SwiftUI
import os.log
import RumKit

/// The settings winecfg shows, wrapped in Rum's own UI.
///
/// The tabs follow winecfg: Applications (per-application Windows version),
/// Libraries (DLL load order), Graphics (virtual desktop and window
/// decorations) and Drives. Each one reads and writes the same registry
/// values winecfg does, so the two stay interchangeable.
struct WineConfigView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case applications
        case libraries
        case graphics
        case drives

        var id: String { rawValue }
    }

    @ObservedObject var bottle: Bottle
    @Environment(\.dismiss) private var dismiss

    @State private var tab: Tab = .applications
    @State private var loading: Bool = true
    @State private var failed: Bool = false

    @State var appDefaults: [AppDefault] = []
    @State var overrides: [DLLOverride] = []
    @State var desktop: VirtualDesktop = VirtualDesktop()
    @State var decorations: Bool = true
    @State var drives: [WineDrive] = []

    @State var addingLibrary: Bool = false
    @State var newLibraryName: String = ""
    @State var addingDrive: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            header
            tabPicker
            Divider()
            content
            Divider()
            footer
        }
        .frame(width: ViewWidth.large, height: 480)
        .task {
            await load()
        }
        .sheet(isPresented: $addingDrive) {
            AddDriveView(bottle: bottle, existingLetters: Set(drives.map(\.letter))) { letter, target, type in
                Task {
                    await addDrive(letter: letter, target: target, type: type)
                }
            }
        }
    }

    // MARK: - Chrome

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("config.wineSettings")
                    .font(.title3.weight(.semibold))
                Text(bottle.settings.name)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 10)
    }

    private var tabPicker: some View {
        Picker("config.wineSettings", selection: $tab) {
            Text("wineConfig.tab.applications").tag(Tab.applications)
            Text("wineConfig.tab.libraries").tag(Tab.libraries)
            Text("wineConfig.tab.graphics").tag(Tab.graphics)
            Text("wineConfig.tab.drives").tag(Tab.drives)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    @ViewBuilder
    private var content: some View {
        if loading {
            ProgressView()
                .progressViewStyle(.circular)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if failed {
            failureView
        } else {
            switch tab {
            case .applications:
                applicationsTab
            case .libraries:
                librariesTab
            case .graphics:
                graphicsTab
            case .drives:
                drivesTab
            }
        }
    }

    private var failureView: some View {
        VStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle")
                .font(.title)
                .foregroundStyle(.secondary)
            Text("wineConfig.loadFailed")
            Button("button.refresh") {
                Task {
                    await load()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var footer: some View {
        HStack {
            Menu("wineConfig.tools") {
                Button("config.winecfg") {
                    Task(priority: .userInitiated) {
                        do {
                            try await Wine.cfg(bottle: bottle)
                        } catch {
                            Logger.wineKit.error("Failed to launch winecfg: \(error)")
                        }
                    }
                }
                Button("config.controlPanel") {
                    Task(priority: .userInitiated) {
                        do {
                            try await Wine.control(bottle: bottle)
                        } catch {
                            Logger.wineKit.error("Failed to launch control: \(error)")
                        }
                    }
                }
                Button("config.regedit") {
                    Task(priority: .userInitiated) {
                        do {
                            try await Wine.regedit(bottle: bottle)
                        } catch {
                            Logger.wineKit.error("Failed to launch regedit: \(error)")
                        }
                    }
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Spacer()

            Button("setup.done") {
                done()
            }
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    // MARK: - Shared

    func removeButton(action: @escaping () -> Void) -> some View {
        Button(role: .destructive, action: action) {
            Image(systemName: "minus.circle.fill")
        }
        .buttonStyle(.borderless)
        .help("button.removeAlert.delete")
    }

    private func load() async {
        loading = true
        failed = false
        do {
            async let loadedApps = Wine.appDefaults(bottle: bottle)
            async let loadedDLLs = Wine.dllOverrides(bottle: bottle)
            async let loadedDesktop = Wine.virtualDesktop(bottle: bottle)
            async let loadedDecorations = Wine.windowDecorations(bottle: bottle)
            async let loadedDrives = Wine.drives(bottle: bottle)

            appDefaults = try await loadedApps
            overrides = try await loadedDLLs
            desktop = try await loadedDesktop
            decorations = try await loadedDecorations
            drives = try await loadedDrives
            loading = false
        } catch {
            Logger.wineKit.error("Failed to load Wine settings: \(error)")
            loading = false
            failed = true
        }
    }

    private func done() {
        if !loading && !failed {
            applyDesktop()
        }
        dismiss()
    }
}

#Preview {
    WineConfigView(bottle: Bottle(bottleUrl: URL(filePath: "")))
}
