import SwiftUI
import MusePoolCore

/// Eight account colours; `colorIndex` indexes this palette everywhere (header, switcher, badges).
enum AccountPalette {
    static let colors: [Color] = [.blue, .green, .orange, .pink, .purple, .teal, .red, .indigo]
    static let names = ["Biru", "Hijau", "Oranye", "Merah muda", "Ungu", "Toska", "Merah", "Nila"]

    static func color(_ index: Int) -> Color {
        let n = colors.count
        return colors[((index % n) + n) % n]
    }
}

extension AccountState {
    var tint: Color {
        switch self {
        case .online: return .green
        case .authNeeded, .error: return .red
        case .cooldown, .offline: return .orange
        case .new: return .gray
        }
    }

    var symbol: String {
        switch self {
        case .online: return "checkmark.circle.fill"
        case .authNeeded: return "person.crop.circle.badge.exclamationmark"
        case .error: return "exclamationmark.triangle.fill"
        case .cooldown: return "clock.fill"
        case .offline: return "wifi.slash"
        case .new: return "circle.dashed"
        }
    }
}
