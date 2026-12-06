// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import Foundation
import Sparkle

/// Automatic updates via Sparkle. Only active in a release build whose Info.plist has
/// the appcast URL and the update-signing public key (added by scripts/bundle.sh);
/// under `swift run` or a build without the key it does nothing.
@MainActor
final class UpdateController: ObservableObject {
    private let controller: SPUStandardUpdaterController?

    var isAvailable: Bool { controller != nil }

    init() {
        let info = Bundle.main.infoDictionary ?? [:]
        let feed = info["SUFeedURL"] as? String ?? ""
        let key = info["SUPublicEDKey"] as? String ?? ""
        if !feed.isEmpty && !key.isEmpty {
            controller = SPUStandardUpdaterController(startingUpdater: true,
                                                      updaterDelegate: nil,
                                                      userDriverDelegate: nil)
        } else {
            controller = nil
        }
    }

    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }
}
