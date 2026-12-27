// GuroStudioControls.swift
// Тумблер «вкл / выкл» и ползунок «больше / меньше» из GuroStudio («Пульт картинки»), перенесённые в SwiftUI.
// Самодостаточный файл, стекло не нужно. Светлая и тёмная тема – сами, по системной теме (colorScheme).
//
// Откуда: OpenMontage → ClaudeMontage/программы/03 Пульт картинки/пульт.html
//   .switch (тумблер), .groove / .fill / .thumb (ползунок), .row / .hint (строка ползунка), :root – цвета тем.
// Стандарт пульта (05.12.2026): «везде одинаково» – канавка 12, синяя заливка 6, белые ручки ползунков
// и тумблеров одной формы 23,5 × 15, тумблер 38 × 18. Размеры в пульте – CSS px, на Mac это те же pt.
//
// В Sfera: без GSControlsDemo и #Preview. Тумблер – основа PanelSwitchStyle (Theme.swift), единого тумблера панели.
// Использование:
//   Toggle("Только на человеке", isOn: $onlyPerson).toggleStyle(GSSwitchStyle())
//   GSSlider(label: "Ровность цвета", value: $even, range: 0...100, hint: ("как есть", "ровнее"))

import SwiftUI

// MARK: - Цвета тем (:root в пульте; числа – RGB 0…255)

struct GSTheme {
    var fg: Color          // основной текст
    var fgMuted: Color     // подписи
    var fgSubtle: Color    // числа, подсказки
    var border: Color
    var groove: Color      // канавка ползунка
    var switchOff: Color   // тумблер выключен
    var fieldShadow: Double  // сила тени «вдавленного» поля (inset 2px 2px 4px -1px black)

    /// Синий акцент – один в обеих темах (--accent: 10 132 255).
    static let accent = Color(red: 10 / 255, green: 132 / 255, blue: 255 / 255)

    static let light = GSTheme(
        fg: .rgb(26, 26, 26), fgMuted: .rgb(107, 107, 104), fgSubtle: .rgb(155, 155, 152),
        border: .rgb(234, 234, 234), groove: .rgb(233, 232, 228), switchOff: .rgb(228, 226, 220),
        fieldShadow: 0.16)

    static let dark = GSTheme(
        fg: .rgb(236, 235, 232), fgMuted: .rgb(161, 160, 156), fgSubtle: .rgb(138, 137, 133),
        border: .rgb(42, 42, 40), groove: .rgb(16, 16, 15), switchOff: .rgb(58, 58, 60),
        fieldShadow: 0.7)

    /// Фон панели пульта (--bg) – для образца.
    static func background(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? .rgb(27, 27, 26) : .rgb(243, 243, 242)
    }

    static func current(_ scheme: ColorScheme) -> GSTheme { scheme == .dark ? .dark : .light }
}

// MARK: - Размеры (CSS px пульта = pt)

enum GSMetrics {
    // тумблер
    static let switchW: CGFloat = 38, switchH: CGFloat = 18
    static let knobW: CGFloat = 23.5, knobH: CGFloat = 15   // ручка – одна для тумблера и ползунка
    static let knobInset: CGFloat = 1.5                      // ручка тумблера: 1,5 от края
    // ползунок
    // шрифт: в пульте Manrope; здесь системный
    static let labelSize: CGFloat = 12, hintSize: CGFloat = 10
}

private typealias G = GSMetrics

// «Вдавленное» поле: inset 2px 2px 4px -1px – тень внутри сверху-слева.
private extension Shape {
    func gsField(_ color: Color, shadow: Double) -> some View {
        fill(color.shadow(.inner(color: .black.opacity(shadow), radius: 1.5, x: 2, y: 2)))
    }
}

// MARK: - Ручка (одна форма у тумблера и ползунка)

private struct GSKnob: View {
    var shadow: Double = 0.3      // тумблер: 0 1px 3px .3; ползунок: .35 + нижняя линия .08
    var bottomLine = false

    var body: some View {
        Capsule()
            .fill(.white)
            .overlay {
                if bottomLine {
                    Capsule().strokeBorder(LinearGradient(stops: [
                        .init(color: .clear, location: 0.8),
                        .init(color: .black.opacity(0.08), location: 1),
                    ], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                }
            }
            .shadow(color: .black.opacity(shadow), radius: 1.5, y: 1)
            .frame(width: G.knobW, height: G.knobH)
    }
}

// MARK: - 1. Тумблер «вкл / выкл»

/// Сам тумблер 38 × 18: выключен – серый, включён – синий; ручка уезжает вправо за .2 с.
struct GSSwitch: View {
    var isOn: Bool
    var theme: GSTheme
    /// В Sfera: цвет включённого и сила вдавленной тени можно задать (по умолчанию – как в пульте).
    var onColor: Color = GSTheme.accent
    var offColor: Color? = nil
    var fieldShadow: Double? = nil

    var body: some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule().gsField(isOn ? onColor : (offColor ?? theme.switchOff), shadow: fieldShadow ?? theme.fieldShadow)
            GSKnob().padding(G.knobInset)
        }
        .frame(width: G.switchW, height: G.switchH)
        .animation(.easeInOut(duration: 0.2), value: isOn)
    }
}

// MARK: - 2. Ползунок «больше / меньше»

// MARK: - Мелочи

private extension Color {
    static func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color {
        Color(red: r / 255, green: g / 255, blue: b / 255)
    }
}

private extension CGFloat {
    func clamped(_ lo: CGFloat, _ hi: CGFloat) -> CGFloat { Swift.min(Swift.max(self, lo), hi) }
}
