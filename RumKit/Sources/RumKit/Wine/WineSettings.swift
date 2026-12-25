//
//  WineSettings.swift
//  RumKit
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

import Foundation
import os.log

// MARK: - Settings winecfg keeps in the registry

/// A value read back from `wine reg query`.
public struct RegistryValue: Equatable, Sendable {
    public let name: String
    public let type: String
    public let value: String

    public init(name: String, type: String, value: String) {
        self.name = name
        self.type = type
        self.value = value
    }
}

/// A DLL load-order override in `HKCU\Software\Wine\DllOverrides`.
public struct DLLOverride: Identifiable, Equatable, Sendable {
    public let name: String
    /// The raw registry value, e.g. `native,builtin`. Empty means disabled.
    public let value: String

    public var id: String { name }

    public var mode: DLLOverrideMode {
        DLLOverrideMode(registryValue: value)
    }

    public init(name: String, value: String) {
        self.name = name
        self.value = value
    }
}

/// The load order winecfg offers for a DLL override.
public enum DLLOverrideMode: String, CaseIterable, Sendable {
    case native = "native"
    case builtin = "builtin"
    case nativeBuiltin = "native,builtin"
    case builtinNative = "builtin,native"
    case disabled = ""

    public init(registryValue: String) {
        let cleaned = registryValue.replacingOccurrences(of: " ", with: "")
        self = DLLOverrideMode(rawValue: cleaned) ?? .nativeBuiltin
    }

    public var label: String {
        switch self {
        case .native:
            return String(localized: "wineConfig.libraries.mode.native")
        case .builtin:
            return String(localized: "wineConfig.libraries.mode.builtin")
        case .nativeBuiltin:
            return String(localized: "wineConfig.libraries.mode.nativeBuiltin")
        case .builtinNative:
            return String(localized: "wineConfig.libraries.mode.builtinNative")
        case .disabled:
            return String(localized: "wineConfig.libraries.mode.disabled")
        }
    }
}

/// The virtual desktop winecfg's Graphics tab sets up.
public struct VirtualDesktop: Equatable, Sendable {
    public var isEnabled: Bool
    public var width: Int
    public var height: Int

    public init(isEnabled: Bool = false, width: Int = 800, height: Int = 600) {
        self.isEnabled = isEnabled
        self.width = width
        self.height = height
    }
}

/// A Windows version set for one application in `HKCU\Software\Wine\AppDefaults`.
public struct AppDefault: Identifiable, Equatable, Sendable {
    public let name: String
    /// `nil` follows the bottle's Windows version.
    public var windowsVersion: WinVersion?

    public var id: String { name }

    public init(name: String, windowsVersion: WinVersion?) {
        self.name = name
        self.windowsVersion = windowsVersion
    }
}

public enum WineDriveType: String, CaseIterable, Sendable {
    case hardDisk = "hd"
    case cdrom
    case floppy
    case network
    case ramDisk = "ramdisk"

    public var label: String {
        switch self {
        case .hardDisk:
            return String(localized: "wineConfig.drives.type.hd")
        case .cdrom:
            return String(localized: "wineConfig.drives.type.cdrom")
        case .floppy:
            return String(localized: "wineConfig.drives.type.floppy")
        case .network:
            return String(localized: "wineConfig.drives.type.network")
        case .ramDisk:
            return String(localized: "wineConfig.drives.type.ramdisk")
        }
    }
}

/// A drive letter in the bottle's `dosdevices` folder.
public struct WineDrive: Identifiable, Equatable, Sendable {
    /// Upper-case drive letter without the colon, e.g. `C`.
    public let letter: String
    public let target: URL
    public let type: WineDriveType

    public var id: String { letter }

    public init(letter: String, target: URL, type: WineDriveType) {
        self.letter = letter
        self.target = target
        self.type = type
    }
}

// MARK: - Reading and writing them

extension Wine {
    private enum WineConfigKey {
        static let dllOverrides = #"HKCU\Software\Wine\DllOverrides"#
        static let appDefaults = #"HKCU\Software\Wine\AppDefaults"#
        static let macDriver = #"HKCU\Software\Wine\Mac Driver"#
        static let explorer = #"HKCU\Software\Wine\Explorer"#
        static let desktops = #"HKCU\Software\Wine\Explorer\Desktops"#
        static let drives = #"HKLM\Software\Wine\Drives"#
    }

    private static func regAdd(bottle: Bottle, key: String, name: String, data: String) async throws {
        try await runWine(["reg", "add", key, "-v", name, "-t", "REG_SZ", "-d", data, "-f"], bottle: bottle)
    }

    private static func regDeleteValue(bottle: Bottle, key: String, name: String) async throws {
        try await runWine(["reg", "delete", key, "-v", name, "-f"], bottle: bottle)
    }

    private static func regDeleteKey(bottle: Bottle, key: String) async throws {
        try await runWine(["reg", "delete", key, "-f"], bottle: bottle)
    }

    private static func regQuery(
        bottle: Bottle, key: String, recursive: Bool = false
    ) async throws -> [String: [RegistryValue]] {
        var args = ["reg", "query", key]
        if recursive {
            args.append("/s")
        }
        return parseRegistryQuery(try await runWine(args, bottle: bottle))
    }

    /// Parses `wine reg query` output, which prints a key path line followed by
    /// one line per value: `    name    REG_SZ    data` (four spaces between
    /// fields, see programs/reg/query.c).
    static func parseRegistryQuery(_ output: String) -> [String: [RegistryValue]] {
        var values: [String: [RegistryValue]] = [:]
        var currentKey: String?

        for rawLine in output.split(whereSeparator: \.isNewline) {
            let line = String(rawLine)
            if line.hasPrefix("    ") {
                guard let currentKey else { continue }
                let fields = line.dropFirst(4).components(separatedBy: "    ")
                guard fields.count >= 2 else { continue }
                var value = fields.count > 2 ? fields[2...].joined(separator: "    ") : ""
                if value == "(value not set)" {
                    value = ""
                }
                values[currentKey, default: []].append(
                    RegistryValue(name: fields[0], type: fields[1], value: value)
                )
            } else {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard !trimmed.isEmpty else { continue }
                currentKey = trimmed
                // Keep keys that have no values: an application added with the
                // default Windows version has an empty AppDefaults key.
                if values[trimmed] == nil {
                    values[trimmed] = []
                }
            }
        }

        return values
    }

    /// Wine's IS_OPTION_TRUE: a value starting with y, t or 1 is on.
    private static func isOptionTrue(_ value: String) -> Bool {
        guard let first = value.first else { return false }
        return "yYtT1".contains(first)
    }

    private static func normalizeLetter(_ letter: String) -> String {
        String(letter.prefix(1)).lowercased()
    }

    // MARK: Libraries (DLL overrides)

    public static func dllOverrides(bottle: Bottle) async throws -> [DLLOverride] {
        let values = try await regQuery(bottle: bottle, key: WineConfigKey.dllOverrides)
        return values.values.flatMap { $0 }
            .map { DLLOverride(name: $0.name, value: $0.value) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public static func setDLLOverride(bottle: Bottle, name: String, mode: DLLOverrideMode) async throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        try await regAdd(bottle: bottle, key: WineConfigKey.dllOverrides, name: trimmed, data: mode.rawValue)
    }

    public static func removeDLLOverride(bottle: Bottle, name: String) async throws {
        try await regDeleteValue(bottle: bottle, key: WineConfigKey.dllOverrides, name: name)
    }

    // MARK: Graphics (virtual desktop, window decorations)

    public static func virtualDesktop(bottle: Bottle) async throws -> VirtualDesktop {
        let explorer = try await regQuery(bottle: bottle, key: WineConfigKey.explorer)
        let desktops = try await regQuery(bottle: bottle, key: WineConfigKey.desktops)

        let desktopName = explorer.values.flatMap { $0 }.first { $0.name == "Desktop" }?.value ?? ""
        var desktop = VirtualDesktop(isEnabled: !desktopName.isEmpty)

        let size = desktops.values.flatMap { $0 }
            .first { $0.name == (desktop.isEnabled ? desktopName : "Default") }?.value
        if let size {
            let parts = size.lowercased().split(separator: "x")
            if parts.count == 2, let width = Int(parts[0]), let height = Int(parts[1]) {
                desktop.width = width
                desktop.height = height
            }
        }

        return desktop
    }

    public static func changeVirtualDesktop(bottle: Bottle, desktop: VirtualDesktop) async throws {
        if desktop.isEnabled {
            let width = max(640, desktop.width)
            let height = max(480, desktop.height)
            try await regAdd(bottle: bottle, key: WineConfigKey.desktops, name: "Default",
                             data: "\(width)x\(height)")
            try await regAdd(bottle: bottle, key: WineConfigKey.explorer, name: "Desktop", data: "Default")
        } else {
            try await regDeleteValue(bottle: bottle, key: WineConfigKey.explorer, name: "Desktop")
        }
    }

    /// The Mac driver reads `Decorated` from `HKCU\Software\Wine\Mac Driver`,
    /// the same value name winecfg uses for the X11 driver.
    public static func windowDecorations(bottle: Bottle) async throws -> Bool {
        let macDriver = try await regQuery(bottle: bottle, key: WineConfigKey.macDriver)
        guard let value = macDriver.values.flatMap({ $0 }).first(where: { $0.name == "Decorated" })?.value
        else { return true }
        return isOptionTrue(value)
    }

    public static func changeWindowDecorations(bottle: Bottle, decorated: Bool) async throws {
        try await regAdd(bottle: bottle, key: WineConfigKey.macDriver, name: "Decorated",
                         data: decorated ? "Y" : "N")
    }

    // MARK: Applications (per-application Windows version)

    public static func appDefaults(bottle: Bottle) async throws -> [AppDefault] {
        let output = try await regQuery(bottle: bottle, key: WineConfigKey.appDefaults, recursive: true)
        let prefix = WineConfigKey.appDefaults + "\\"

        var apps: [AppDefault] = []
        for (key, values) in output {
            guard key.hasPrefix(prefix) else { continue }
            let name = String(key.dropFirst(prefix.count))
            // Subkeys such as AppDefaults\app.exe\Mac Driver belong to an app.
            guard !name.isEmpty, !name.contains("\\") else { continue }
            let version = values.first { $0.name == "Version" }.flatMap { WinVersion(rawValue: $0.value) }
            apps.append(AppDefault(name: name, windowsVersion: version))
        }
        return apps.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public static func setAppDefault(bottle: Bottle, name: String, version: WinVersion?) async throws {
        let key = WineConfigKey.appDefaults + "\\" + name
        if let version {
            try await regAdd(bottle: bottle, key: key, name: "Version", data: version.rawValue)
        } else {
            try await regDeleteValue(bottle: bottle, key: key, name: "Version")
            try await runWine(["reg", "add", key, "-f"], bottle: bottle)
        }
    }

    public static func removeAppDefault(bottle: Bottle, name: String) async throws {
        try await regDeleteKey(bottle: bottle, key: WineConfigKey.appDefaults + "\\" + name)
    }

    // MARK: Drives

    public static func drives(bottle: Bottle) async throws -> [WineDrive] {
        let dosdevices = bottle.url.appending(path: "dosdevices")
        let registry = try await regQuery(bottle: bottle, key: WineConfigKey.drives)
        let types = Dictionary(
            registry.values.flatMap { $0 }.map { ($0.name.lowercased(), $0.value.lowercased()) },
            uniquingKeysWith: { first, _ in first }
        )

        let entries = (try? FileManager.default.contentsOfDirectory(at: dosdevices, includingPropertiesForKeys: nil))
            ?? []
        var result: [WineDrive] = []
        for entry in entries {
            let name = entry.lastPathComponent
            guard name.count == 2, name.hasSuffix(":") else { continue }

            let target: URL
            if let destination = try? FileManager.default.destinationOfSymbolicLink(
                atPath: entry.path(percentEncoded: false)
            ) {
                if destination.hasPrefix("/") {
                    target = URL(fileURLWithPath: destination)
                } else {
                    target = URL(fileURLWithPath: destination, relativeTo: dosdevices).standardizedFileURL
                }
            } else {
                target = entry.resolvingSymlinksInPath()
            }

            let type = WineDriveType(rawValue: types[name.lowercased()] ?? WineDriveType.hardDisk.rawValue) ?? .hardDisk
            result.append(WineDrive(letter: String(name.prefix(1)).uppercased(), target: target, type: type))
        }
        return result.sorted { $0.letter < $1.letter }
    }

    public static func addDrive(bottle: Bottle, letter: String, target: URL, type: WineDriveType) async throws {
        let name = normalizeLetter(letter) + ":"
        let link = bottle.url.appending(path: "dosdevices").appending(path: name)
        try? FileManager.default.removeItem(at: link)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        try await regAdd(bottle: bottle, key: WineConfigKey.drives, name: name, data: type.rawValue)
    }

    public static func removeDrive(bottle: Bottle, letter: String) async throws {
        let name = normalizeLetter(letter) + ":"
        let link = bottle.url.appending(path: "dosdevices").appending(path: name)
        try FileManager.default.removeItem(at: link)
        try await regDeleteValue(bottle: bottle, key: WineConfigKey.drives, name: name)
    }

    public static func changeDriveType(bottle: Bottle, letter: String, type: WineDriveType) async throws {
        let name = normalizeLetter(letter) + ":"
        try await regAdd(bottle: bottle, key: WineConfigKey.drives, name: name, data: type.rawValue)
    }
}
