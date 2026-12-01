import SwiftUI
import UIKit

enum ThemeMode: String, CaseIterable, Identifiable, Hashable {
    case system, light, dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }

    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum C {
    static let accent = Color(red: 0.12, green: 0.54, blue: 0.43)
    static let accentInk = Color.white
    static let danger = Color(red: 0.78, green: 0.33, blue: 0.29)
    static let warn = Color(red: 0.69, green: 0.48, blue: 0.16)

    static let bg = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor(red: 0.07, green: 0.09, blue: 0.08, alpha: 1)
            : UIColor(red: 0.96, green: 0.965, blue: 0.95, alpha: 1)
    })

    static let surface = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor(red: 0.09, green: 0.115, blue: 0.10, alpha: 1)
            : UIColor.white
    })

    static let field = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor(red: 0.11, green: 0.14, blue: 0.12, alpha: 1)
            : UIColor(red: 0.945, green: 0.955, blue: 0.935, alpha: 1)
    })

    static let text = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor(red: 0.95, green: 0.965, blue: 0.95, alpha: 1)
            : UIColor(red: 0.09, green: 0.125, blue: 0.105, alpha: 1)
    })

    static let sub = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor(red: 0.66, green: 0.72, blue: 0.68, alpha: 1)
            : UIColor(red: 0.19, green: 0.235, blue: 0.21, alpha: 1)
    })

    static let muted = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor(red: 0.52, green: 0.58, blue: 0.54, alpha: 1)
            : UIColor(red: 0.35, green: 0.40, blue: 0.37, alpha: 1)
    })

    static let line = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor(red: 0.23, green: 0.28, blue: 0.25, alpha: 1)
            : UIColor(red: 0.84, green: 0.86, blue: 0.83, alpha: 1)
    })

    static let lineSoft = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor(red: 0.16, green: 0.20, blue: 0.18, alpha: 1)
            : UIColor(red: 0.90, green: 0.915, blue: 0.89, alpha: 1)
    })

    static let accentSoft = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor(red: 0.09, green: 0.23, blue: 0.18, alpha: 1)
            : UIColor(red: 0.90, green: 0.955, blue: 0.93, alpha: 1)
    })
}

extension Font {
    static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }

    static func num(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded).monospacedDigit()
    }
}

struct CardStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .background(C.surface)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(C.lineSoft, lineWidth: 1)
            )
    }
}

extension View {
    func card() -> some View { modifier(CardStyle()) }
}

struct PrimaryButtonStyle: ButtonStyle {
    var enabled: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(C.accentInk)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(C.accent.opacity(enabled ? (configuration.isPressed ? 0.82 : 1) : 0.35))
            )
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
    }
}

struct SoftButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(C.sub)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(configuration.isPressed ? C.field : C.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(C.lineSoft, lineWidth: 1)
            )
    }
}
