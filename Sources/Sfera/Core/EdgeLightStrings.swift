// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation

/// Strings for Edge Light. Russian and English for now; every other
/// language reads the English ones.
struct EdgeLightStrings {
    let title: String
    let hubDescription: String
    let enable: String
    let enableCaption: String
    let brightness: String
    let tone: String
    let warm: String
    let neutral: String
    let cool: String
    let width: String
    let outerRadius: String
    let innerRadius: String
    let cornerCorrection: String
    let softness: String
    let color: String
    let white: String
    let custom: String
    let fill: String
    let fillCaption: String
    let presets: String
    let frameCard: String
    let optionsCard: String
    let linked: String
    let linkedCaption: String
    let belowMenuBar: String
    let allScreens: String
    let inCaptures: String
    let brightnessCaption: String
    let hotkeysCard: String
    let hotkeysToggle: String
    let hotkeysCaption: String
    let hotkeyTaken: String
    let keyToggle: String
    let keyBrighter: String
    let keyDimmer: String
    let keyWarmer: String
    let keyCooler: String
    let keyFill: String
    let keyNextColor: String
    let keyWhite: String
}

extension FeatureStrings {
    static func edgeLight(_ language: AppLanguage) -> EdgeLightStrings {
        language == .ru ? .ru : .enUS
    }
}

extension EdgeLightStrings {
    static let enUS = EdgeLightStrings(
        title: "Edge Light",
        hubDescription: "A glowing frame around the screen, like a ring light for calls, or the whole screen as a lamp.",
        enable: "Edge Light",
        enableCaption: "Lights the edges of the screen. Clicks pass through the light.",
        brightness: "Brightness",
        tone: "Tone",
        warm: "warm",
        neutral: "neutral",
        cool: "cool",
        width: "Width",
        outerRadius: "Outer corners",
        innerRadius: "Inner corners",
        cornerCorrection: "Corner correction",
        softness: "Soft edge",
        color: "Colour",
        white: "White",
        custom: "Custom",
        fill: "Whole screen",
        fillCaption: "The whole screen becomes the lamp, to light a wall. The menu bar stays visible so it can be switched off.",
        presets: "Presets",
        frameCard: "Frame",
        optionsCard: "Options",
        linked: "Linked corners",
        linkedCaption: "Outer corners follow inner ones: outer = inner + width × correction. 100 % is a band of even width; less rounds the inner corner a little more, which reads as even by eye.",
        belowMenuBar: "Below the menu bar",
        allScreens: "On all displays",
        inCaptures: "Visible in screenshots and screen sharing",
        brightnessCaption: "Up to 100 % changes the opacity; above 100 % the frame uses the display’s extra brightness (EDR), which is smaller at maximum screen brightness.",
        hotkeysCard: "Hotkeys",
        hotkeysToggle: "⌃⌥ hotkeys",
        hotkeysCaption: "Work everywhere, even with the light off: any key except the switch also turns it on.",
        hotkeyTaken: "taken by another app",
        keyToggle: "On / off",
        keyBrighter: "Brighter",
        keyDimmer: "Dimmer",
        keyWarmer: "Warmer · previous colour",
        keyCooler: "Cooler · next colour",
        keyFill: "Whole screen",
        keyNextColor: "Next colour",
        keyWhite: "White light"
    )

    static let ru = EdgeLightStrings(
        title: "Контурная подсветка",
        hubDescription: "Светящаяся рамка по краям экрана, как кольцевая лампа для звонков, или весь экран как лампа.",
        enable: "Контурная подсветка",
        enableCaption: "Подсвечивает края экрана. Клики проходят сквозь свет.",
        brightness: "Яркость",
        tone: "Тон",
        warm: "тёплый",
        neutral: "нейтральный",
        cool: "холодный",
        width: "Ширина",
        outerRadius: "Внешнее скругление",
        innerRadius: "Внутреннее скругление",
        cornerCorrection: "Поправка углов",
        softness: "Мягкость края",
        color: "Цвет",
        white: "Белый",
        custom: "Свой",
        fill: "Весь экран",
        fillCaption: "Экран целиком становится лампой, например чтобы подсветить стену. Строка меню остаётся видна, чтобы можно было выключить.",
        presets: "Пресеты",
        frameCard: "Рамка",
        optionsCard: "Параметры",
        linked: "Радиусы связаны",
        linkedCaption: "Внешний радиус = внутренний + ширина × поправка углов. При 100 % полоса одной ширины, при меньшем значении внутренний угол чуть круглее, так он выглядит ровнее на глаз.",
        belowMenuBar: "Ниже строки меню",
        allScreens: "На всех мониторах",
        inCaptures: "Видно на снимках и при демонстрации экрана",
        brightnessCaption: "До 100 % меняется прозрачность рамки, выше 100 % включается повышенная яркость экрана (EDR). На максимальной яркости экрана запас меньше.",
        hotkeysCard: "Горячие клавиши",
        hotkeysToggle: "Клавиши ⌃⌥",
        hotkeysCaption: "Работают везде, даже когда подсветка выключена: любая клавиша, кроме вкл/выкл, заодно включает её.",
        hotkeyTaken: "занято другим приложением",
        keyToggle: "Вкл / выкл",
        keyBrighter: "Ярче",
        keyDimmer: "Тусклее",
        keyWarmer: "Теплее · пред. цвет",
        keyCooler: "Холоднее · след. цвет",
        keyFill: "Весь экран",
        keyNextColor: "Следующий цвет",
        keyWhite: "Белый свет"
    )
}
