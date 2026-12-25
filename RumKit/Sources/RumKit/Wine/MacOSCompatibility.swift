//
//  MacOSCompatibility.swift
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

/// A macOS version, compared the way Apple numbers releases: macOS 27.3 Golden
/// Gate is newer than 15.4, so a fix that starts at 15.4 stays in effect there.
struct MacOSVersion: Comparable {
    let major: Int
    let minor: Int
    let patch: Int

    static let current: MacOSVersion = {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return MacOSVersion(major: version.majorVersion, minor: version.minorVersion, patch: version.patchVersion)
    }()

    static func < (lhs: MacOSVersion, rhs: MacOSVersion) -> Bool {
        if lhs.major != rhs.major {
            return lhs.major < rhs.major
        }
        if lhs.minor != rhs.minor {
            return lhs.minor < rhs.minor
        }
        return lhs.patch < rhs.patch
    }

    var description: String {
        "\(major).\(minor).\(patch)"
    }
}

/// Environment variables Wine needs on newer macOS releases.
///
/// These are the fixes the maintained Whisky fork (frankea/Whisky) applies
/// from macOS 15.3 and 15.4 onward, audited there to only include variables a
/// shipped runtime, Steam, CEF or an Apple framework actually reads.
/// macOS 27.3 Golden Gate is newer than both, so it gets all of them.
enum MacOSCompatibility {
    private struct Fix {
        let key: String
        let value: String
        let appliesFrom: MacOSVersion
    }

    private static let allVersions = MacOSVersion(major: 0, minor: 0, patch: 0)
    private static let sequoia153 = MacOSVersion(major: 15, minor: 3, patch: 0)
    private static let sequoia154 = MacOSVersion(major: 15, minor: 4, patch: 0)

    private static let fixes: [Fix] = [
        // Chromium's sandbox cannot work under Wine; without these Steam and
        // other Chromium-based launchers crash or hang at startup.
        Fix(key: "STEAM_DISABLE_CEF_SANDBOX", value: "1", appliesFrom: allVersions),
        Fix(key: "CEF_DISABLE_SANDBOX", value: "1", appliesFrom: allVersions),
        // Metal API validation causes rendering issues from macOS 15.3 on.
        Fix(key: "MTL_DEBUG_LAYER", value: "0", appliesFrom: sequoia153),
        // macOS 15.4 changed the security model Wine's fsync and Steam's
        // runtime rely on (whisky-app/whisky#1372).
        Fix(key: "WINEFSYNC", value: "0", appliesFrom: sequoia154),
        Fix(key: "STEAM_RUNTIME", value: "0", appliesFrom: sequoia154)
    ]

    /// Adds the fixes for the running macOS version. Call before the bottle's
    /// own environment so a bottle or program setting still wins.
    static func apply(to environment: inout [String: String]) {
        let current = MacOSVersion.current
        Logger.wineKit.info("Running on macOS \(current.description)")
        for fix in fixes where current >= fix.appliesFrom {
            environment[fix.key] = fix.value
        }
    }
}
