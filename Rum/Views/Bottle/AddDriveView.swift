//
//  AddDriveView.swift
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
import RumKit

/// Adds a drive letter that points at a folder on the Mac.
struct AddDriveView: View {
    let bottle: Bottle
    let existingLetters: Set<String>
    let onAdd: (String, URL, WineDriveType) -> Void

    @State private var letter: String
    @State private var target: URL?
    @State private var type: WineDriveType = .hardDisk

    @Environment(\.dismiss) private var dismiss

    private var availableLetters: [String] {
        "DEFGHIJKLMNOPQRSTUVWXYZ".map(String.init).filter { !existingLetters.contains($0) }
    }

    init(bottle: Bottle, existingLetters: Set<String>, onAdd: @escaping (String, URL, WineDriveType) -> Void) {
        self.bottle = bottle
        self.existingLetters = existingLetters
        self.onAdd = onAdd
        self.letter = "DEFGHIJKLMNOPQRSTUVWXYZ".map(String.init).first { !existingLetters.contains($0) } ?? "D"
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker("wineConfig.drives.letter", selection: $letter) {
                    ForEach(availableLetters, id: \.self) { letter in
                        Text("\(letter):").tag(letter)
                    }
                }
                ActionView(
                    text: "wineConfig.drives.path",
                    subtitle: target?.prettyPath() ?? "",
                    actionName: "create.browse"
                ) {
                    let panel = NSOpenPanel()
                    panel.canChooseFiles = false
                    panel.canChooseDirectories = true
                    panel.allowsMultipleSelection = false
                    panel.canCreateDirectories = false
                    panel.begin { result in
                        if result == .OK, let url = panel.urls.first {
                            target = url
                        }
                    }
                }
                Picker("wineConfig.drives.type", selection: $type) {
                    ForEach(WineDriveType.allCases, id: \.self) { type in
                        Text(type.label).tag(type)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("wineConfig.drives.add")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("create.cancel") {
                        dismiss()
                    }
                    .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("wineConfig.add") {
                        guard let target else { return }
                        onAdd(letter, target, type)
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(letter.isEmpty || target == nil)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(minWidth: ViewWidth.small)
    }
}
