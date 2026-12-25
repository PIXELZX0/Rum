//
//  Rosetta2.swift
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

import Foundation
import os.log

public class Rosetta2 {
    /// Where Rosetta keeps the runtime that runs x86_64 code. macOS 27 Golden
    /// Gate still installs it here; it only moved the `oahd` daemon to
    /// /usr/libexec/rosetta.
    private static let rosetta2RuntimeBin = "/Library/Apple/usr/libexec/oah/libRosettaRuntime"

    /// Whether Rosetta is installed.
    ///
    /// Read live instead of being cached at launch: upgrading to macOS 27.0
    /// removes Rosetta instead of restoring it (macOS 27 Golden Gate Release
    /// Notes, "If Rosetta was previously installed, it is not automatically
    /// restored upon upgrading to macOS 27.0"), and the user can reinstall it
    /// while Rum is running. A value frozen at launch would keep reporting it
    /// missing (and keep reopening setup) after it was reinstalled.
    public static var isRosettaInstalled: Bool {
        return FileManager.default.fileExists(atPath: rosetta2RuntimeBin)
    }

    /// Whether x86_64 code can run on this Mac right now, checked by asking
    /// `arch` to start a tiny x86_64 binary. Without Rosetta on Apple silicon
    /// this fails with "Bad CPU type in executable"; on Intel it runs natively.
    /// Rum's Wine is x86_64, so every bottle launch depends on this.
    public static func canRunX86_64() -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/arch")
        process.arguments = ["-x86_64", "/usr/bin/true"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    public static func installRosetta() async throws -> Bool {
        let process = Process()
        let fileHandle = try Wine.makeFileHandle()

        process.executableURL = URL(fileURLWithPath: "/usr/sbin/softwareupdate")
        process.arguments = ["--install-rosetta", "--agree-to-license"]
        process.standardOutput = fileHandle
        process.standardError = fileHandle
        fileHandle.writeApplicaitonInfo()
        fileHandle.writeInfo(for: process)

        let status: Int32 = try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { (process: Process) in
                do {
                    try fileHandle.close()
                    continuation.resume(returning: process.terminationStatus)
                } catch {
                    Logger.wineKit.error("Error while closing file handle: \(error)")
                    continuation.resume(throwing: error)
                }
            }

            do {
                try process.run()
            } catch {
                continuation.resume(throwing: error)
            }
        }

        // Success means x86_64 code runs now, not that softwareupdate exited
        // zero: `softwareupdate --install-rosetta` exits non-zero when Rosetta
        // is already installed ("Installing Rosetta 2 on this system is not
        // supported."), and a broken install can exit zero.
        Logger.wineKit.info("softwareupdate --install-rosetta exited with status \(status)")
        return canRunX86_64()
    }
}
