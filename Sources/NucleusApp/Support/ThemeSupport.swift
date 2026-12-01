// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import AppKit
import SwiftUI
import NucleusCore

extension NSColor {
    /// Parses "#RRGGBB" or "#RRGGBBAA". Falls back to magenta so mistakes are obvious.
    convenience init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        var value: UInt64 = 0
        guard Scanner(string: s).scanHexInt64(&value), s.count == 6 || s.count == 8 else {
            self.init(srgbRed: 1, green: 0, blue: 1, alpha: 1)
            return
        }
        let r, g, b, a: CGFloat
        if s.count == 8 {
            r = CGFloat((value >> 24) & 0xFF) / 255
            g = CGFloat((value >> 16) & 0xFF) / 255
            b = CGFloat((value >> 8) & 0xFF) / 255
            a = CGFloat(value & 0xFF) / 255
        } else {
            r = CGFloat((value >> 16) & 0xFF) / 255
            g = CGFloat((value >> 8) & 0xFF) / 255
            b = CGFloat(value & 0xFF) / 255
            a = 1
        }
        self.init(srgbRed: r, green: g, blue: b, alpha: a)
    }
}

extension Color {
    init(hex: String) { self.init(nsColor: NSColor(hex: hex)) }
}

enum EditorFont {
    /// Resolves the configured font. "SF Mono" isn't installed system-wide, so it maps
    /// to the system monospaced font (which *is* SF Mono).
    static func resolve(name: String, size: Double) -> NSFont {
        let size = CGFloat(max(6, min(72, size)))
        if name == "SF Mono" || name.isEmpty {
            return .monospacedSystemFont(ofSize: size, weight: .regular)
        }
        return NSFont(name: name, size: size) ?? .monospacedSystemFont(ofSize: size, weight: .regular)
    }
}

extension Color {
    /// "#RRGGBB" in sRGB, for saving themes picked with a ColorPicker.
    var hexString: String {
        let ns = NSColor(self).usingColorSpace(.sRGB) ?? NSColor(self)
        func byte(_ v: CGFloat) -> Int { Int((max(0, min(1, v)) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(ns.redComponent), byte(ns.greenComponent), byte(ns.blueComponent))
    }
}
