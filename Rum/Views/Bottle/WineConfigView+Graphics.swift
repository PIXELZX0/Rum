//
//  WineConfigView+Graphics.swift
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
    // MARK: - Graphics

    var graphicsTab: some View {
        Form {
            Section {
                Toggle("wineConfig.graphics.virtualDesktop", isOn: $desktop.isEnabled)
                    .onChange(of: desktop.isEnabled) { _, _ in
                        applyDesktop()
                    }
                if desktop.isEnabled {
                    LabeledContent("wineConfig.graphics.width") {
                        TextField("wineConfig.graphics.width", value: $desktop.width, format: .number)
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                            .onSubmit {
                                applyDesktop()
                            }
                    }
                    LabeledContent("wineConfig.graphics.height") {
                        TextField("wineConfig.graphics.height", value: $desktop.height, format: .number)
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                            .onSubmit {
                                applyDesktop()
                            }
                    }
                }
            } footer: {
                Text("wineConfig.graphics.virtualDesktop.info")
            }

            Section {
                Toggle("wineConfig.graphics.decorations", isOn: $decorations)
                    .onChange(of: decorations) { _, newValue in
                        Task {
                            do {
                                try await Wine.changeWindowDecorations(bottle: bottle, decorated: newValue)
                            } catch {
                                Logger.wineKit.error("Failed to change window decorations: \(error)")
                            }
                        }
                    }
            } footer: {
                Text("wineConfig.graphics.decorations.info")
            }
        }
        .formStyle(.grouped)
    }

    func applyDesktop() {
        let desktop = VirtualDesktop(
            isEnabled: desktop.isEnabled,
            width: max(640, desktop.width),
            height: max(480, desktop.height)
        )
        Task {
            do {
                try await Wine.changeVirtualDesktop(bottle: bottle, desktop: desktop)
            } catch {
                Logger.wineKit.error("Failed to change virtual desktop: \(error)")
            }
        }
    }
}
