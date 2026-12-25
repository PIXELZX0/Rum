//
//  WineConfigView+Libraries.swift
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

extension WineConfigView {
    // MARK: - Libraries

    var librariesTab: some View {
        Form {
            Section {
                if overrides.isEmpty {
                    Text("wineConfig.libraries.empty")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(overrides) { override in
                        HStack {
                            Text(override.name)
                                .monospaced()
                                .lineLimit(1)
                            Spacer()
                            Picker("wineConfig.libraries.mode", selection: modeBinding(for: override)) {
                                ForEach(DLLOverrideMode.allCases, id: \.self) { mode in
                                    Text(mode.label).tag(mode)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 180)
                            removeButton {
                                removeOverride(override)
                            }
                        }
                    }
                }
            } footer: {
                Text("wineConfig.libraries.info")
            }

            Section {
                Button("wineConfig.libraries.add") {
                    newLibraryName = ""
                    addingLibrary = true
                }
            }
        }
        .formStyle(.grouped)
        .alert("wineConfig.libraries.add", isPresented: $addingLibrary) {
            TextField("wineConfig.libraries.name", text: $newLibraryName)
            Button("wineConfig.add") {
                addOverride()
            }
            Button("create.cancel", role: .cancel) {}
        } message: {
            Text("wineConfig.libraries.name.info")
        }
    }

    func modeBinding(for override: DLLOverride) -> Binding<DLLOverrideMode> {
        Binding(
            get: {
                overrides.first(where: { $0.name == override.name })?.mode ?? override.mode
            },
            set: { mode in
                guard let index = overrides.firstIndex(where: { $0.name == override.name }) else { return }
                overrides[index] = DLLOverride(name: override.name, value: mode.rawValue)
                Task {
                    do {
                        try await Wine.setDLLOverride(bottle: bottle, name: override.name, mode: mode)
                    } catch {
                        Logger.wineKit.error("Failed to set \(override.name): \(error)")
                    }
                }
            }
        )
    }

    func addOverride() {
        let name = newLibraryName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        Task {
            do {
                // winecfg's default for a new override.
                try await Wine.setDLLOverride(bottle: bottle, name: name, mode: .nativeBuiltin)
                overrides = try await Wine.dllOverrides(bottle: bottle)
            } catch {
                Logger.wineKit.error("Failed to add library \(name): \(error)")
            }
        }
    }

    func removeOverride(_ override: DLLOverride) {
        Task {
            do {
                try await Wine.removeDLLOverride(bottle: bottle, name: override.name)
                overrides.removeAll { $0.name == override.name }
            } catch {
                Logger.wineKit.error("Failed to remove library \(override.name): \(error)")
            }
        }
    }
}
