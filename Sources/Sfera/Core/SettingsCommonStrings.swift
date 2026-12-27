// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation

extension FeatureStrings {
    /// The title of a row that opens the rarely used options.
    static func moreOptions(_ language: AppLanguage) -> String {
        switch language {
        case .enUS: return "More options"
        case .ptBR: return "Mais opções"
        case .tr: return "Daha fazla seçenek"
        case .ru: return "Дополнительные параметры"
        case .es: return "Más opciones"
        case .sk: return "Ďalšie možnosti"
        case .de: return "Weitere Optionen"
        case .fr: return "Plus d’options"
        case .it: return "Altre opzioni"
        case .ja: return "その他のオプション"
        case .ko: return "추가 옵션"
        case .zhHans: return "更多选项"
        case .zhTW, .zhHK: return "更多選項"
        case .uk: return "Більше опцій"
        }
    }

    /// A mouse button without a name of its own; `%d` is its number.
    static func mouseButtonFormat(_ language: AppLanguage) -> String {
        switch language {
        case .enUS: return "Button %d"
        case .ptBR: return "Botão %d"
        case .tr: return "Düğme %d"
        case .ru, .uk: return "Кнопка %d"
        case .es: return "Botón %d"
        case .sk: return "Tlačidlo %d"
        case .de: return "Taste %d"
        case .fr: return "Bouton %d"
        case .it: return "Pulsante %d"
        case .ja: return "ボタン %d"
        case .ko: return "버튼 %d"
        case .zhHans: return "按键 %d"
        case .zhTW, .zhHK: return "按鍵 %d"
        }
    }
}
