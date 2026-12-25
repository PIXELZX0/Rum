//
//  WineConfigView+Drives.swift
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
    // MARK: - Drives

    var drivesTab: some View {
        Form {
            Section {
                if drives.isEmpty {
                    Text("wineConfig.drives.empty")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(drives) { drive in
                        HStack {
                            Text("\(drive.letter):")
                                .fontWeight(.semibold)
                                .frame(width: 28, alignment: .leading)
                            Text(drive.target.prettyPath())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Picker("wineConfig.drives.type", selection: driveTypeBinding(for: drive)) {
                                ForEach(WineDriveType.allCases, id: \.self) { type in
                                    Text(type.label).tag(type)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 130)
                            removeButton {
                                removeDrive(drive)
                            }
                            .disabled(drive.letter == "C")
                        }
                    }
                }
            } footer: {
                Text("wineConfig.drives.info")
            }

            Section {
                Button("wineConfig.drives.add") {
                    addingDrive = true
                }
            }
        }
        .formStyle(.grouped)
    }

    func driveTypeBinding(for drive: WineDrive) -> Binding<WineDriveType> {
        Binding(
            get: {
                drives.first(where: { $0.letter == drive.letter })?.type ?? drive.type
            },
            set: { type in
                guard let index = drives.firstIndex(where: { $0.letter == drive.letter }) else { return }
                let target = drives[index].target
                drives[index] = WineDrive(letter: drive.letter, target: target, type: type)
                Task {
                    do {
                        try await Wine.changeDriveType(bottle: bottle, letter: drive.letter, type: type)
                    } catch {
                        Logger.wineKit.error("Failed to change type of drive \(drive.letter): \(error)")
                    }
                }
            }
        )
    }

    func addDrive(letter: String, target: URL, type: WineDriveType) async {
        do {
            try await Wine.addDrive(bottle: bottle, letter: letter, target: target, type: type)
            drives = try await Wine.drives(bottle: bottle)
        } catch {
            Logger.wineKit.error("Failed to add drive \(letter): \(error)")
        }
    }

    func removeDrive(_ drive: WineDrive) {
        Task {
            do {
                try await Wine.removeDrive(bottle: bottle, letter: drive.letter)
                drives.removeAll { $0.letter == drive.letter }
            } catch {
                Logger.wineKit.error("Failed to remove drive \(drive.letter): \(error)")
            }
        }
    }
}
