//
//  WineConfigView+Applications.swift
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
import UniformTypeIdentifiers
import os.log
import RumKit

extension WineConfigView {
    // MARK: - Applications

    var applicationsTab: some View {
        Form {
            Section {
                if appDefaults.isEmpty {
                    Text("wineConfig.applications.empty")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(appDefaults) { app in
                        HStack {
                            Text(app.name)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Picker("wineConfig.applications.version", selection: versionBinding(for: app)) {
                                Text("wineConfig.applications.defaultVersion").tag(WinVersion?.none)
                                ForEach(WinVersion.allCases.reversed(), id: \.self) { version in
                                    Text(version.pretty()).tag(WinVersion?.some(version))
                                }
                            }
                            .labelsHidden()
                            .frame(width: 150)
                            removeButton {
                                removeApp(app)
                            }
                        }
                    }
                }
            } footer: {
                Text("wineConfig.applications.info")
            }

            Section {
                Button("wineConfig.applications.add") {
                    chooseApplication()
                }
            }
        }
        .formStyle(.grouped)
    }

    func versionBinding(for app: AppDefault) -> Binding<WinVersion?> {
        Binding(
            get: {
                appDefaults.first(where: { $0.name == app.name })?.windowsVersion
            },
            set: { newValue in
                guard let index = appDefaults.firstIndex(where: { $0.name == app.name }) else { return }
                appDefaults[index].windowsVersion = newValue
                Task {
                    do {
                        try await Wine.setAppDefault(bottle: bottle, name: app.name, version: newValue)
                    } catch {
                        Logger.wineKit.error("Failed to set Windows version for \(app.name): \(error)")
                    }
                }
            }
        )
    }

    func chooseApplication() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType.exe]
        panel.directoryURL = bottle.url.appending(path: "drive_c")
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.begin { result in
            guard result == .OK, let url = panel.urls.first else { return }
            let name = url.lastPathComponent
            Task {
                do {
                    try await Wine.setAppDefault(bottle: bottle, name: name, version: nil)
                    appDefaults = try await Wine.appDefaults(bottle: bottle)
                } catch {
                    Logger.wineKit.error("Failed to add application \(name): \(error)")
                }
            }
        }
    }

    func removeApp(_ app: AppDefault) {
        Task {
            do {
                try await Wine.removeAppDefault(bottle: bottle, name: app.name)
                appDefaults.removeAll { $0.name == app.name }
            } catch {
                Logger.wineKit.error("Failed to remove application \(app.name): \(error)")
            }
        }
    }
}
