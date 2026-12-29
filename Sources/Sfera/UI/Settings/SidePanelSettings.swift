// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import SwiftUI
import AppKit

/// What the side panel's page is split into, by what one comes for.
enum SidePanelTab: String, CaseIterable, Identifiable {
    case panel, calendar, money, day, own
    var id: String { rawValue }

    func title(_ ru: Bool) -> String {
        switch self {
        case .panel: return ru ? "Панель" : "Panel"
        case .calendar: return ru ? "Календарь" : "Calendar"
        case .money: return ru ? "Деньги" : "Money"
        case .day: return ru ? "Мой день" : "My day"
        case .own: return ru ? "Работа с собой" : "Self-work"
        }
    }
}

/// The panel at the right edge: its look and buttons, and the options of the
/// pages that open in it.
struct SidePanelSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.edgeDockEnabled) private var edgeDockEnabled = true
    @AppStorage(DefaultsKey.edgeDockItems) private var edgeDockItems = EdgeDockItem.calendar.rawValue
    @AppStorage(DefaultsKey.edgeDockHideDelay) private var edgeDockHideDelay = 3
    @AppStorage(DefaultsKey.edgeDockTransition) private var edgeDockTransition = EdgeDockTransition.edge.rawValue
    @AppStorage(DefaultsKey.edgeDockRimStrength) private var edgeDockRim = 100.0
    @AppStorage(DefaultsKey.edgeDockPlacement) private var edgeDockPlacement = EdgeDockPlacement.middle.rawValue
    @AppStorage(DefaultsKey.dashboardLook) private var dashboardLook = DashboardLook.latest.rawValue
    @AppStorage(DefaultsKey.dashboardCalm) private var dashboardCalm = false
    @AppStorage(DefaultsKey.dashboardDenser) private var dashboardDenser = false
    @AppStorage(DefaultsKey.edgeDockNowLine) private var edgeDockNowLine = true
    @AppStorage(DefaultsKey.edgeDockCalendarFollow) private var edgeDockCalendarFollow = false
    @AppStorage(DefaultsKey.edgeDockCalendarIncome) private var edgeDockCalendarIncome = true
    @AppStorage(DefaultsKey.eventAlertSound) private var eventAlertSound = false
    @AppStorage(DefaultsKey.eventAlertSoundName) private var eventAlertSoundName = EventAlertSounds.fallback
    @AppStorage(DefaultsKey.eventAlertPopup) private var eventAlertPopup = false
    @AppStorage(DefaultsKey.eventAlertPopupStay) private var eventAlertPopupStay = 0
    @AppStorage(DefaultsKey.eventAlertLead) private var eventAlertLead = 0
    @AppStorage(DefaultsKey.eventAlertRim) private var eventAlertRim = 100.0
    @AppStorage(DefaultsKey.eventAlertVolume) private var eventAlertVolume = 100.0
    @AppStorage(DefaultsKey.paymentAlertStyle) private var paymentStyle = 1
    @AppStorage(DefaultsKey.glassTransparency) private var glassTransparency = GlassTransparency.medium.rawValue
    @AppStorage(DefaultsKey.glassStyle) private var glassStyle = GlassStyle.matte.rawValue
    @AppStorage(DefaultsKey.stickersRightLimit) private var stickersRightLimit = 3
    @AppStorage(DefaultsKey.edgeDockTasksLimit) private var edgeDockTasksLimit = 100
    @AppStorage(DefaultsKey.edgeDockTasksMin) private var edgeDockTasksMin = 0
    @AppStorage(DefaultsKey.selfWorkPlacement) private var selfWorkPlacement = SelfWorkPlacement.edges.rawValue
    @AppStorage(DefaultsKey.selfWorkScaleLabels) private var selfWorkScaleLabels = true
    @AppStorage(DefaultsKey.selfWorkMin) private var selfWorkMin = 0
    @AppStorage(DefaultsKey.waterGoal) private var waterGoal = 2000
    @AppStorage(DefaultsKey.waterSizes) private var waterSizesRaw = ""
    @AppStorage(DefaultsKey.waterGrows) private var waterGrows = true
    @AppStorage(DefaultsKey.stateAsk) private var stateAsk = false
    @AppStorage(DefaultsKey.stateLook) private var stateLook = StateLook.standard.rawValue
    @AppStorage(DefaultsKey.stateAskEvery) private var stateAskEvery = StateSchedule.standard.every
    @AppStorage(DefaultsKey.stateAskFrom) private var stateAskFrom = StateSchedule.standard.from
    @AppStorage(DefaultsKey.stateAskTo) private var stateAskTo = StateSchedule.standard.to
    @AppStorage(DefaultsKey.stateAskSound) private var stateAskSound = true
    @AppStorage(DefaultsKey.stateAskSoundName) private var stateAskSoundName = StateAskService.soundFallback
    @AppStorage(DefaultsKey.taskStartCard) private var taskStartCard = true
    @AppStorage(DefaultsKey.dayReport) private var dayReport = true
    @AppStorage(DefaultsKey.dayReportTime) private var dayReportTime = 21 * 60 + 30
    @AppStorage(DefaultsKey.dayReportSound) private var dayReportSound = false
    @AppStorage(DefaultsKey.dayReportSoundName) private var dayReportSoundName = "own:Zen"
    @AppStorage(DefaultsKey.selfWorkLinkStyle) private var selfWorkLinkStyle = SelfWorkLinkStyle.threads.rawValue
    @AppStorage(DefaultsKey.selfWorkLinkPlay) private var selfWorkLinkPlay = 50.0
    @AppStorage(DefaultsKey.selfWorkLimit) private var selfWorkLimit = 100
    @AppStorage(DefaultsKey.selfWorkLayers) private var selfWorkLayers = false
    @AppStorage(DefaultsKey.selfWorkOwnRows) private var selfWorkOwnRows = 15
    @AppStorage(DefaultsKey.selfWorkOwnHues) private var selfWorkOwnHues = false
    @AppStorage(DefaultsKey.selfWorkOwnRound) private var selfWorkOwnRound = false
    @AppStorage(DefaultsKey.selfWorkOwnLevels) private var selfWorkOwnLevels = false
    @AppStorage(DefaultsKey.selfWorkOwnCloud) private var selfWorkOwnCloud = false
    @AppStorage(DefaultsKey.selfWorkOwnBoth) private var selfWorkOwnBoth = false
    @AppStorage(DefaultsKey.selfWorkControls) private var selfWorkControls = SelfWorkControls.windows.rawValue
    @AppStorage(DefaultsKey.paymentAlertCurrency) private var paymentCurrency = PaymentCurrency.usd.rawValue
    @AppStorage(DefaultsKey.paymentAlertSound) private var paymentSound = true
    @AppStorage(DefaultsKey.paymentAlertSoundName) private var paymentSoundName = PaymentAlertSounds.fallback
    @AppStorage(DefaultsKey.paymentAlertVolume) private var paymentVolume = 100.0
    @AppStorage(DefaultsKey.paymentAlertPopup) private var paymentPopup = true
    @AppStorage(DefaultsKey.paymentAlertStay) private var paymentStay = 0
    @AppStorage(DefaultsKey.paymentAlertStack) private var paymentStack = true
    @AppStorage(DefaultsKey.eventAlertStack) private var eventAlertStack = true
    @AppStorage(DefaultsKey.alertCountColor) private var alertCountColor = AlertCountColor.glass.rawValue
    @AppStorage(DefaultsKey.paymentAlertRim) private var paymentRim = 100.0
    @AppStorage(DefaultsKey.edgeDockDimPast) private var edgeDockDimPast = true
    @AppStorage(DefaultsKey.edgeDockDimPastLevel) private var edgeDockDimPastLevel = 50.0
    @AppStorage(DefaultsKey.edgeDockDimFuture) private var edgeDockDimFuture = false
    @AppStorage(DefaultsKey.edgeDockDimFutureLevel) private var edgeDockDimFutureLevel = 30.0
    @State private var tab = SidePanelTab.panel

    var body: some View {
        let ru = l10n.language == .ru
        VStack(alignment: .leading, spacing: SettingsMetrics.cardGap) {
            HStack(spacing: 12) {
                SettingsPageTitle(ru ? "Боковая панель" : "Side panel", note: ru
                    ? "У правого края выглядывает тонкая полоска; по клику из неё выезжает чёрная панель с кнопками. Кнопка раскрывает свою функцию прямо в панели, не отрываясь от края."
                    : "A thin line peeks out at the right edge; click it and a black panel of buttons slides out. A button opens its feature inside the panel, which stays on the edge.")
                Spacer(minLength: 12)
                Toggle(ru ? "Боковая панель" : "Side panel", isOn: $edgeDockEnabled)
                    .labelsHidden().toggleStyle(PanelSwitchStyle())
            }
            SettingsSegmented(ru ? "Раздел" : "Section", selection: $tab) {
                ForEach(SidePanelTab.allCases) { Text($0.title(ru)).tag($0) }
            }
            .labelsHidden()
            ScrollView {
                VStack(alignment: .leading, spacing: SettingsMetrics.cardGap) {
                    switch tab {
                    case .panel: panelCards(ru)
                    case .calendar: calendarCards(ru)
                    case .money: moneyCards(ru)
                    case .day: dayCards(ru)
                    case .own: ownCards(ru)
                    }
                }
                .padding(.bottom, SettingsMetrics.page)
            }
            .id(tab)
        }
        .padding([.horizontal, .top], SettingsMetrics.page)
    }

    @ViewBuilder private func panelCards(_ ru: Bool) -> some View {
        let chosen = edgeDockItems.split(separator: ",").compactMap { EdgeDockItem(rawValue: String($0)) }
        SettingsCard(title: ru ? "Кнопки панели" : "Panel buttons") {
            SettingsNote(ru ? "Потяните кнопку за ≡, чтобы поменять порядок. В самой панели кнопки тоже можно перетаскивать."
                                    : "Drag a button by ≡ to change the order. Buttons can be dragged in the panel itself too.")
            HStack(alignment: .top, spacing: 18) {
                SettingsRows {
                    // The chosen ones first, in the panel's order; drag
                    // one by its handle to move it.
                    let order = chosen + EdgeDockItem.allCases.filter { !chosen.contains($0) }
                    ForEach(order) { item in
                        let on = chosen.contains(item)
                        HStack(spacing: 8) {
                            Image(systemName: "line.3.horizontal")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary.opacity(on ? 1 : 0))
                                .frame(width: 16, height: 24)
                                .contentShape(Rectangle())
                                .help(ru ? "Потяните, чтобы переставить" : "Drag to move")
                            Toggle(isOn: edgeDockBinding(item)) {
                                HStack(spacing: 8) {
                                    EdgeDockItemIcon(item: item).frame(width: 20)
                                    Text(item.title(ru))
                                    if item.isTrial {
                                        Text(ru ? "проба" : "trial").font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .toggleStyle(.checkbox)
                            .disabled(!item.isAvailable)
                        }
                        .frame(height: 24)
                        .modifier(ReorderDrag(id: item, order: chosen, step: 30,
                                              dragging: $dockDragItem, enabled: on,
                                              move: { item, index in EdgeDockItem.move(item, to: index) }))
                    }
                }
                Spacer(minLength: 0)
                EdgeDockSettingsPreview(items: chosen.filter(\.isAvailable))
            }
        }
        .disabled(!edgeDockEnabled)
        .opacity(edgeDockEnabled ? 1 : 0.5)
        SettingsCard(title: ru ? "Вид" : "Look") {
            SettingsRow(symbol: "drop", title: ru ? "Стекло" : "Glass",
                        caption: ru ? "Матовое – размытое. Глянцевое – прозрачное, с бликом, как у Dynamic Island."
                                    : "Matte is frosted. Glossy is clear, with glare, as on the Dynamic Island.") {
                SettingsSegmented(ru ? "Стекло" : "Glass", selection: $glassStyle) {
                    ForEach(GlassStyle.allCases) { Text($0.title(ru)).tag($0.rawValue) }
                }
                .labelsHidden()
                .fixedSize()
            }
            SettingsRow(symbol: "circle.lefthalf.filled", title: ru ? "Прозрачность" : "Transparency",
                        caption: ru ? "Насколько прозрачны раскрытая панель и всплывающие карточки: напоминания и поступления."
                                    : "How see-through the opened panel and the pop-up cards (reminders, payments) are.") {
                SettingsSegmented(ru ? "Прозрачность" : "Transparency", selection: $glassTransparency) {
                    ForEach(GlassTransparency.allCases) { Text($0.title(ru)).tag($0.rawValue) }
                }
                .labelsHidden()
                .fixedSize()
            }
            SettingsRow(symbol: "arrow.up.and.down.square", title: ru ? "Положение" : "Position",
                        caption: ru ? "Где у правого края сидит панель: сверху, посередине или снизу."
                                    : "Where on the right edge the panel sits: top, middle or bottom.") {
                SettingsSegmented(ru ? "Положение" : "Position", selection: $edgeDockPlacement) {
                    ForEach(EdgeDockPlacement.allCases) { Text($0.title(ru)).tag($0.rawValue) }
                }
                .labelsHidden()
                .fixedSize()
            }
            .disabled(!edgeDockEnabled)
            SettingsRow(symbol: "timer", title: ru ? "Сворачивать через" : "Close after",
                        caption: ru ? "Сколько открытая панель ждёт, когда курсор ушёл. Закреплённая не сворачивается."
                                    : "How long an opened panel waits once the pointer leaves. A pinned one stays.") {
                SettingsSegmented(ru ? "Сворачивать через" : "Close after", selection: $edgeDockHideDelay) {
                    ForEach(EdgeDockService.hideChoices, id: \.self) { Text(ru ? "\($0) с" : "\($0) s").tag($0) }
                }
                .labelsHidden()
                .fixedSize()
            }
            .disabled(!edgeDockEnabled)
            SettingsRow(symbol: "circle.dashed", title: ru ? "Окантовка" : "Rim",
                        caption: ru ? "Еле заметная светлая кромка вокруг панели, чтобы её было видно на тёмном экране. 0% – без кромки."
                                    : "A barely visible light edge around the panel, so it shows on a dark screen. 0% draws none.") {
                HStack(spacing: 10) {
                    Slider(value: $edgeDockRim, in: 0...100, step: 5) { Text(ru ? "Окантовка" : "Rim") }
                        .labelsHidden()
                        .frame(width: 200)
                        .accessibilityValue("\(Int(edgeDockRim))%")
                    Text("\(Int(edgeDockRim))%").monospacedDigit().foregroundStyle(.secondary)
                        .frame(width: 40, alignment: .trailing)
                }
            }
            .disabled(!edgeDockEnabled)
            SettingsRow(symbol: "drop", title: ru ? "Запись уходит в остров" : "Recording moves to the island",
                        caption: ru ? "Как идущая запись диктофона переходит в Dynamic Island, когда панель уезжает."
                                    : "How a running voice note moves into the Dynamic Island as the panel leaves.") {
                SettingsSegmented(ru ? "Запись уходит в остров" : "Recording moves to the island",
                                  selection: $edgeDockTransition) {
                    ForEach(EdgeDockTransition.allCases) { Text($0.title(ru)).tag($0.rawValue) }
                }
                .labelsHidden()
                .fixedSize()
            }
            .disabled(!edgeDockEnabled)
        }
        dashboardCard(ru)
        SettingsCard(title: ru ? "Стикеры" : "Stickers") {
            SettingsRow(symbol: "note", title: ru ? "Справа одновременно" : "On the right at once",
                        caption: ru ? "Сколько стикеров держать стопкой справа вверху. Лишние возвращаются в список. Все стикеры — кнопка «Стикеры» в боковой панели."
                                    : "How many stickers stay stacked at the top right. Extra ones go back to the list. All stickers: the Stickers button in the side panel.") {
                SettingsSegmented(ru ? "Справа одновременно" : "On the right at once", selection: $stickersRightLimit) {
                    ForEach(StickerStore.rightChoices, id: \.self) { Text("\($0)").tag($0) }
                }
                .labelsHidden()
                .fixedSize()
            }
        }
    }

    private func dashboardCard(_ ru: Bool) -> some View {
        let look = DashboardLook(kept: dashboardLook)
        return SettingsCard(title: ru ? "Дашборд" : "Dashboard") {
            SettingsRow(symbol: "brain", title: ru ? "Вид дашборда" : "Dashboard look",
                        caption: ru ? "«Новый» – основной. «Аква» – он же в голубом. «Как было» – самый первый."
                                    : "New is the main one. Aqua is the same in blue. As it was is the very first.") {
                SettingsSegmented(ru ? "Вид дашборда" : "Dashboard look", selection: Binding(get: { look.rawValue }, set: { dashboardLook = $0 })) {
                    ForEach(DashboardLook.allCases, id: \.rawValue) { Text($0.title(ru)).tag($0.rawValue) }
                }
                .labelsHidden()
                .fixedSize()
            }
            SettingsRow(symbol: "circle.lefthalf.filled", title: ru ? "Прозрачность фона" : "See-through ground",
                        caption: ru ? "Насколько сильно под дашбордом виден рабочий стол." : "How much of the desktop shows under the dashboard.") {
                SettingsSegmented(ru ? "Прозрачность фона" : "See-through ground", selection: $dashboardDenser) {
                    Text(ru ? "Средняя" : "Medium").tag(true)
                    Text(ru ? "Больше" : "More").tag(false)
                }
                .labelsHidden()
                .fixedSize()
            }
            .disabled(look == .before)
            SettingsRow(symbol: "rectangle.bottomhalf.inset.filled", title: ru ? "Края карточек тают" : "Soft card edges",
                        caption: ru ? "Верх и низ карточек растворяются в стекле. Выключено – края ровные."
                                    : "The cards fade into the glass at the top and the bottom. Off: whole edges.") {
                Toggle(ru ? "Края карточек тают" : "Soft card edges", isOn: Binding(get: { !dashboardCalm }, set: { dashboardCalm = !$0 }))
                    .labelsHidden().toggleStyle(PanelSwitchStyle())
            }
            .disabled(look == .before)
            SettingsRow(symbol: "waveform", title: ru ? "Когда Джарвис говорит" : "When Jarvis speaks",
                        caption: ru ? "Откроет дашборд и восемь секунд покажет его как во время речи, без звука."
                                    : "Opens the dashboard and shows it speaking for eight seconds, without sound.") {
                Button(ru ? "Показать" : "Show") { DashboardService.shared.showVoice() }
            }
        }
        .onChange(of: [dashboardLook, dashboardCalm ? 1 : 0, dashboardDenser ? 1 : 0]) { _, _ in DashboardService.shared.restyle() }
    }

    @ViewBuilder private func calendarCards(_ ru: Bool) -> some View {
        SettingsCard(title: ru ? "Календарь в панели" : "Calendar in the panel") {
            SettingsRow(symbol: "clock.badge", title: ru ? "Линия «сейчас»" : "Now line",
                        caption: ru ? "Красная линия с текущим временем, как в Календаре Apple. Сегодняшние прошедшие события тоже видны, выше линии."
                                    : "A red line at the current time, as Apple's Calendar draws it. Today's ended events show too, above the line.") {
                Toggle(ru ? "Линия «сейчас»" : "Now line", isOn: $edgeDockNowLine)
                    .labelsHidden().toggleStyle(PanelSwitchStyle())
            }
            .disabled(!edgeDockEnabled)
            SettingsRow(symbol: "arrow.up.to.line", title: ru ? "Следовать за событиями" : "Follow the events",
                        caption: ru ? "Вверху одно прошедшее событие, под ним текущее и следующие. Когда начинается новое, список сам сдвигается вверх. Сколько всего — по счётчику в панели, не меньше трёх."
                                    : "One ended event at the top, then the current and the next ones. As a new one starts, the list moves up by itself. How many in all follows the panel's counter, three at least.") {
                Toggle(ru ? "Следовать за событиями" : "Follow the events", isOn: $edgeDockCalendarFollow)
                    .labelsHidden().toggleStyle(PanelSwitchStyle())
            }
            .disabled(!edgeDockEnabled)
            SettingsRow(symbol: "dollarsign.circle", title: ru ? "Поступления" : "Payments",
                        caption: ru ? "Под числом — сколько пришло в этот день, а в самом дне строка с суммой. Только настоящие."
                                    : "Under each date, what that day brought, and a line with the sum in the day itself. Real ones only.") {
                Toggle(ru ? "Поступления" : "Payments", isOn: $edgeDockCalendarIncome)
                    .labelsHidden().toggleStyle(PanelSwitchStyle())
            }
            .disabled(!edgeDockEnabled)
            edgeDockFadeRow(symbol: "clock.arrow.circlepath", title: ru ? "Тусклее прошедшие" : "Fade ended events",
                            caption: ru ? "Прошедшие события становятся прозрачнее, сквозь них видно стекло."
                                        : "Ended events turn see-through, the glass showing through them.",
                            on: $edgeDockDimPast, level: $edgeDockDimPastLevel)
                .disabled(!edgeDockEnabled || !edgeDockNowLine)
            edgeDockFadeRow(symbol: "clock.arrow.2.circlepath", title: ru ? "Тусклее будущие" : "Fade upcoming events",
                            caption: ru ? "События, которые ещё не начались, становятся прозрачнее."
                                        : "Events yet to start turn see-through.",
                            on: $edgeDockDimFuture, level: $edgeDockDimFutureLevel)
                .disabled(!edgeDockEnabled)
        }
        eventAlertsCard
    }

    @ViewBuilder private func moneyCards(_ ru: Bool) -> some View {
        FinanceSettings(ru: ru)
        IncomePanelSettings(ru: ru)
        paymentAlertsCard
        PracticeSettings(ru: ru)
    }

    @ViewBuilder private func dayCards(_ ru: Bool) -> some View {
        SettingsCard(title: ru ? "Фокус" : "Focus") {
            SettingsRow(symbol: "arrow.down.to.line", title: ru ? "Наименьшая высота" : "Least height",
                        caption: ru ? "«По шагам» — страница ровно по шагам: один шаг занимает мало места, с новыми страница растёт. 25% или 50% — не ниже этой доли экрана."
                                    : "Fit: the page is just as tall as its steps; one step takes little room and new ones grow it. 25% or 50%: never lower than that share of the screen.") {
                SettingsSegmented(ru ? "Наименьшая высота" : "Least height", selection: $edgeDockTasksMin) {
                    ForEach(EdgeDockService.tasksMinChoices, id: \.self) { value in
                        Text(value == 0 ? (ru ? "По шагам" : "Fit") : "\(value)%").tag(value)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
            SettingsRow(symbol: "arrow.up.and.down", title: ru ? "Наибольшая высота" : "Most height",
                        caption: ru ? "Страница «Фокус» растёт вниз вместе с шагами и действиями до этого предела, дальше список прокручивается."
                                    : "The Focus page grows down with its steps and actions up to this limit; past it the list scrolls.") {
                SettingsSegmented(ru ? "Наибольшая высота" : "Most height", selection: $edgeDockTasksLimit) {
                    ForEach(EdgeDockService.tasksLimitChoices, id: \.self) { value in
                        Text(value == 100 ? (ru ? "Весь экран" : "Whole screen") : "\(value)%").tag(value)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
            SettingsRow(symbol: "calendar.badge.clock", title: ru ? "Календарь «Я»" : "The «Я» calendar",
                        caption: ru ? "Шаг со временем («В календарь «Я»» в шаге) становится событием в отдельном календаре «Я» — на Mac и на iPhone. Отмеченный шаг получает «✓» в событии дня. Удалите календарь «Я» в Календаре — и всё исчезнет."
                                    : "A step with a time becomes an event in its own «Я» calendar, on the Mac and the iPhone. Ticked off, that day's event gets «✓».") {
                Button(ru ? "Открыть Календарь" : "Open Calendar") {
                    NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app"))
                }
            }
            SettingsRow(symbol: "play.rectangle", title: ru ? "Карточка в момент начала" : "Card at the start",
                        caption: ru ? "Когда приходит время шага — карточка: ▶ Начать, через 10 минут или пропустить."
                                    : "When a step's time comes, a card: ▶ Start, in 10 minutes or skip.") {
                Toggle("", isOn: $taskStartCard).labelsHidden().toggleStyle(PanelSwitchStyle())
            }
        }
        .disabled(!edgeDockEnabled)
        SettingsCard(title: ru ? "Итоги дня" : "The day's summary") {
            SettingsRow(symbol: "chart.pie", title: ru ? "Показывать итоги" : "Show the summary",
                        caption: ru ? "В это время справа сверху — карточка дня: шаги, практики «Выбираю», вода, потенциал и неделя."
                                    : "At this hour, a card at the top right: steps, practices, water, potential and the week.") {
                HStack(spacing: 8) {
                    SettingsMenuPicker(ru ? "Время итогов" : "Summary time", selection: $dayReportTime) {
                        ForEach(JourneyService.reportChoices, id: \.self) { value in
                            Text(String(format: "%02d:%02d", value / 60, value % 60)).tag(value)
                        }
                    }
                    .disabled(!dayReport)
                    Button(ru ? "Показать" : "Show") { JourneyService.shared.showReport() }
                    Toggle("", isOn: $dayReport).labelsHidden().toggleStyle(PanelSwitchStyle())
                }
            }
            SettingsRow(symbol: "speaker.wave.2", title: ru ? "Мелодия" : "Melody",
                        caption: ru ? "Мелодия, когда появляются итоги дня. ▶ — прослушать."
                                    : "A melody when the summary comes. ▶ to listen.") {
                HStack(spacing: 8) {
                    Menu {
                        Section(ru ? "Мелодии" : "Melodies") {
                            ForEach(EventAlertSounds.own, id: \.id) { melody in
                                Button(ru ? melody.ru : melody.en) {
                                    dayReportSoundName = "own:\(melody.id)"
                                    EventAlertSounds.play(dayReportSoundName)
                                }
                            }
                        }
                        Section(ru ? "Космос" : "Cosmic") {
                            ForEach(EventAlertSounds.cosmic, id: \.id) { melody in
                                Button(ru ? melody.ru : melody.en) {
                                    dayReportSoundName = "own:\(melody.id)"
                                    EventAlertSounds.play(dayReportSoundName)
                                }
                            }
                        }
                    } label: {
                        Text(EventAlertSounds.title(dayReportSoundName, ru: ru))
                    }
                    .settingsMenu()
                    Button {
                        EventAlertSounds.play(dayReportSoundName)
                    } label: {
                        Image(systemName: "play.fill")
                    }
                    .help(ru ? "Прослушать" : "Listen")
                    Toggle("", isOn: $dayReportSound).labelsHidden().toggleStyle(PanelSwitchStyle())
                }
            }
            .disabled(!dayReport)
        }
        .disabled(!edgeDockEnabled)
        SettingsCard(title: ru ? "Вода" : "Water") {
            SettingsRow(symbol: "target", title: ru ? "Цель на день" : "Daily goal",
                        caption: ru ? "Сколько воды выпить за день, своя цель от 0,5 до 6 л. Кольцо вокруг капли в панели заполняется к ней."
                                    : "How much water to drink a day, your own goal from 0.5 to 6 L. The ring around the drop in the panel fills toward it.") {
                SettingsStepper(ru ? "Цель на день" : "Daily goal", value: $waterGoal, in: WaterStore.goalRange,
                                step: WaterStore.goalStep, text: EdgeDockWaterView.litres(waterGoal, ru))
            }
            SettingsRow(symbol: "arrow.up.and.down", title: ru ? "Расширять по стаканам" : "Grow with the glasses",
                        caption: ru ? "Страница растёт вниз с каждым стаканом за день, чтобы все были видны. Выключено — высота постоянная, список прокручивается."
                                    : "The page grows down with each glass of the day so all show. Off: a fixed height, the list scrolls.") {
                Toggle(ru ? "Расширять по стаканам" : "Grow with the glasses", isOn: $waterGrows)
                    .labelsHidden()
                    .toggleStyle(PanelSwitchStyle())
                    .onChange(of: waterGrows) { _, _ in EdgeDockService.shared.waterChanged() }
            }
            SettingsRow(symbol: "cup.and.saucer", title: ru ? "Стаканы" : "Glasses",
                        caption: ru ? "Три объёма на странице «Вода», в мл. Четвёртый — свой, его вводят прямо на странице."
                                    : "The three sizes on the Water page, in ml. The fourth is your own, typed on the page.") {
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { index in
                        SettingsMenuPicker(ru ? "Стакан \(index + 1)" : "Glass \(index + 1)", selection: Binding(
                            get: { _ = waterSizesRaw; return WaterStore.shared.sizes[index] },
                            set: { WaterStore.shared.setSize(index, $0); waterSizesRaw = UserDefaults.standard.string(forKey: DefaultsKey.waterSizes) ?? "" })) {
                            ForEach(WaterStore.sizeChoices, id: \.self) { Text("\($0)").tag($0) }
                        }
                    }
                }
            }
        }
        .disabled(!edgeDockEnabled)
        stateCard
    }

    @ViewBuilder private func ownCards(_ ru: Bool) -> some View {
        SettingsCard(title: ru ? "Работа с собой" : "Self-work") {
            SettingsRow(symbol: "circle.lefthalf.filled", title: ru ? "Где окна" : "Where the columns go",
                        caption: ru ? "Красное окно «Отпускаю» и зелёное «Выбираю». Кнопка «Работа с собой» включается во вкладке «Панель»."
                                    : "The red “Letting go” column and the green “Choosing”. Its button is switched on under Panel.") {
                SettingsSegmented(ru ? "Где окна" : "Where the columns go", selection: $selfWorkPlacement) {
                    ForEach(SelfWorkPlacement.allCases) { Text($0.title(ru)).tag($0.rawValue) }
                }
                .labelsHidden()
                .fixedSize()
            }
            SettingsRow(symbol: "square.3.layers.3d.down.right", title: ru ? "Вкладки уровней" : "Level tabs",
                        caption: ru ? "Кружки 1 · 2 · 3 в окнах: реакции, установки, корень. Каждый следующий уровень открывается окном рядом, нити ведут вглубь. Работает, когда окна по краям."
                                    : "Tabs 1 · 2 · 3 in the columns: reactions, beliefs, root. Each deeper level opens as a window beside, threads lead inward. Works with the columns at the edges.") {
                Toggle(ru ? "Вкладки уровней" : "Level tabs", isOn: $selfWorkLayers).labelsHidden().toggleStyle(PanelSwitchStyle())
            }
            SettingsRow(symbol: "capsule.on.rectangle", title: ru ? "Кнопки управления" : "Controls",
                        caption: ru ? "Уровни 1 · 2 · 3, закрепка, центры, «Путь к себе» и связи. «У острова» — по бокам Dynamic Island наверху, а в окнах остаются только + и ×."
                                    : "Levels 1 · 2 · 3, pin, centres, the way and the links. Island: beside the Dynamic Island at the top; the columns keep only + and ×.") {
                SettingsSegmented(ru ? "Кнопки управления" : "Controls", selection: $selfWorkControls) {
                    ForEach(SelfWorkControls.allCases) { Text($0.title(ru)).tag($0.rawValue) }
                }
                .labelsHidden()
                .fixedSize()
            }
            SettingsRow(symbol: "arrow.down.to.line", title: ru ? "Наименьшая высота" : "Least height",
                        caption: ru ? "«По содержимому» — окна ровно по программам и растут с новыми. 25% или 50% — не ниже этой доли экрана."
                                    : "Fit: the columns are just as tall as their programs and grow with new ones. 25% or 50%: never lower than that share of the screen.") {
                SettingsSegmented(ru ? "Наименьшая высота" : "Least height", selection: $selfWorkMin) {
                    ForEach(SelfWorkService.minChoices, id: \.self) { value in
                        Text(value == 0 ? (ru ? "По содержимому" : "Fit") : "\(value)%").tag(value)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
            SettingsRow(symbol: "arrow.up.and.down", title: ru ? "Наибольшая высота" : "Most height",
                        caption: ru ? "Окна растут вместе с программами до этого предела, дальше список прокручивается."
                                    : "The columns grow with their programs up to this limit; past it the list scrolls.") {
                SettingsSegmented(ru ? "Наибольшая высота" : "Most height", selection: $selfWorkLimit) {
                    ForEach(SelfWorkService.limitChoices, id: \.self) { value in
                        Text(value == 100 ? (ru ? "Весь экран" : "Whole screen") : "\(value)%").tag(value)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
            SettingsRow(symbol: "point.3.connected.trianglepath.dotted", title: ru ? "Вид связей" : "Link look",
                        caption: ru ? "Как выглядят линии от программы к её плюсу (глазик в окне «Выбираю»)."
                                    : "How the lines from a program to its plus look (the eye in the To the plus column).") {
                SettingsSegmented(ru ? "Вид связей" : "Link look", selection: $selfWorkLinkStyle) {
                    Text(ru ? "Нити" : "Threads").tag(SelfWorkLinkStyle.threads.rawValue)
                    Text(ru ? "Плазма" : "Plasma").tag(SelfWorkLinkStyle.plasma.rawValue)
                    Text(ru ? "Нити + пыль" : "Threads + dust").tag(SelfWorkLinkStyle.dust.rawValue)
                    Text(ru ? "Нет" : "None").tag(SelfWorkLinkStyle.none.rawValue)
                }
                .labelsHidden()
                .fixedSize()
            }
            SettingsRow(symbol: "water.waves", title: ru ? "Игра связей" : "Link play",
                        caption: ru ? "Влево — структурнее: линии ровные и спокойные. Вправо — легче: линии плавают и играют волной."
                                    : "Left: steadier, calm lines. Right: lighter, lines float and play like a wave.") {
                HStack(spacing: 8) {
                    Text(ru ? "Структурнее" : "Steadier").font(.settingsSmall).foregroundStyle(.secondary)
                    Slider(value: $selfWorkLinkPlay, in: 0...100, step: 5) { Text(ru ? "Игра связей" : "Link play") }
                        .labelsHidden()
                        .frame(width: 150)
                        .accessibilityValue("\(Int(selfWorkLinkPlay))%")
                    Text(ru ? "Легче" : "Lighter").font(.settingsSmall).foregroundStyle(.secondary)
                }
            }
            SettingsRow(symbol: "text.line.first.and.arrowtriangle.forward", title: ru ? "Подписи у шкалы" : "Names by the scale",
                        caption: ru ? "Шкала в острове: слева программа, справа её плюс. Выключено — только шкала."
                                    : "The island's scale: the program on the left, its plus on the right. Off: the scale alone.") {
                Toggle(ru ? "Подписи у шкалы" : "Names by the scale", isOn: $selfWorkScaleLabels)
                    .labelsHidden().toggleStyle(PanelSwitchStyle())
            }
        }
        SettingsCard(title: ru ? "Аватар" : "Avatar") {
            SettingsNote(ru ? "«Кто я есть»: сферы, путь по точкам и связи. Открывается человечком в боковой панели, кнопка включается во вкладке «Панель»."
                            : "“Who I am”: spheres, the way by points, and links. The person in the side panel opens it; its button is switched on under Panel.")
            SettingsRow(symbol: "list.bullet", title: ru ? "Пунктов в столбце" : "Points in the column",
                        caption: ru ? "Сколько пунктов сферы видно сразу рядом с мандалой. Остальные прокручиваются."
                                    : "How many of a sphere's points show at once beside the mandala. The rest scroll.") {
                SettingsSegmented(ru ? "Пунктов в столбце" : "Points in the column", selection: $selfWorkOwnRows) {
                    ForEach(OwnWheel.rowChoices, id: \.self) { Text("\($0)").tag($0) }
                }
                .labelsHidden()
                .fixedSize()
            }
            SettingsRow(symbol: "calendar.badge.checkmark", title: ru ? "Как считать" : "How to count",
                        caption: ru ? "Дни: 34 из 100. Уровни: от 0 до 10, каждый по 10 дней. Счёт один и тот же, меняется только вид."
                                    : "Days: 34 of 100. Levels: 0 to 10, ten days each. The count is the same, only its look differs.") {
                SettingsSegmented(ru ? "Как считать" : "How to count", selection: $selfWorkOwnLevels) {
                    Text(ru ? "Дни" : "Days").tag(false)
                    Text(ru ? "Уровни" : "Levels").tag(true)
                }
                .labelsHidden()
                .fixedSize()
            }
            SettingsRow(symbol: "plus.circle", title: ru ? "Строка у «+» на карте" : "The line by + on the map",
                        caption: ru ? "Где пишется новое «Выбираю»: плюс вытягивается в строку, или рядом появляется маленькое облачко."
                                    : "Where a new choice is written: the + draws out into a line, or a small cloud comes by it.") {
                SettingsSegmented(ru ? "Строка у «+» на карте" : "The line by + on the map", selection: $selfWorkOwnCloud) {
                    Text(ru ? "Строка" : "Line").tag(false)
                    Text(ru ? "Облачко" : "Cloud").tag(true)
                }
                .labelsHidden()
                .fixedSize()
            }
            SettingsRow(symbol: "capsule", title: ru ? "Остров над аватаром" : "The island over the avatar",
                        caption: ru ? "Одна цель: процент внутри выбранной буквы. Две: выбранная цель и весь путь. Булавка на острове оставляет цель рядом с ним, когда аватар закрыт."
                                    : "One: the share inside the letter chosen. Two: the point chosen and the whole way. The pin keeps the point beside the island with the avatar closed.") {
                SettingsSegmented(ru ? "Остров над аватаром" : "The island over the avatar", selection: $selfWorkOwnBoth) {
                    Text(ru ? "Одна цель" : "One point").tag(false)
                    Text(ru ? "Цель и весь путь" : "Point and all").tag(true)
                }
                .labelsHidden()
                .fixedSize()
            }
            SettingsRow(symbol: "paintpalette", title: ru ? "Цвет в «Потоке»" : "Colour in the flow",
                        caption: ru ? "Зелёный у всех сфер или у каждой сферы свой цвет: в «Созвездии», «Дереве» и «Схеме»."
                                    : "Green for all the spheres, or a colour of its own for each: in the constellation, the tree and the map.") {
                SettingsSegmented(ru ? "Цвет в «Потоке»" : "Colour in the flow", selection: $selfWorkOwnHues) {
                    Text(ru ? "Зелёный" : "Green").tag(false)
                    Text(ru ? "Цветной" : "Coloured").tag(true)
                }
                .labelsHidden()
                .fixedSize()
            }
            SettingsRow(symbol: "circle.circle", title: ru ? "Кружки в «Потоке»" : "Discs in the flow",
                        caption: ru ? "Простые – плоские, как в колесе. Объёмные – шары со светом."
                                    : "Plain: flat, as on the wheel. Round: balls with light on them.") {
                SettingsSegmented(ru ? "Кружки в «Потоке»" : "Discs in the flow", selection: $selfWorkOwnRound) {
                    Text(ru ? "Простые" : "Plain").tag(false)
                    Text(ru ? "Объёмные" : "Round").tag(true)
                }
                .labelsHidden()
                .fixedSize()
            }
        }
    }

    /// A switch and how faded, in one row.
    private func edgeDockFadeRow(symbol: String, title: String, caption: String,
                                 on: Binding<Bool>, level: Binding<Double>) -> some View {
        let ru = l10n.language == .ru
        return SettingsRow(symbol: symbol, title: title, caption: caption) {
            HStack(spacing: 10) {
                Slider(value: level, in: 10...90, step: 5) { Text(ru ? "Прозрачность" : "Fade") }
                    .labelsHidden()
                    .frame(width: 140)
                    .disabled(!on.wrappedValue)
                    .accessibilityValue("\(Int(level.wrappedValue))%")
                Text("\(Int(level.wrappedValue))%").monospacedDigit().foregroundStyle(.secondary)
                    .frame(width: 40, alignment: .trailing)
                    .opacity(on.wrappedValue ? 1 : 0.5)
                Toggle(title, isOn: on).labelsHidden().toggleStyle(PanelSwitchStyle())
            }
        }
    }



    /// The questions about one's state: whether, how often, between which
    /// hours, and their melody. They come though the panel itself is off.
    private var stateCard: some View {
        let ru = l10n.language == .ru
        return SettingsCard(title: ru ? "Состояние" : "State") {
            SettingsRow(symbol: "paintbrush", title: ru ? "Вид" : "Look",
                        caption: ru ? "Горизонт: солнце над линией сердца или под водой. Пламя: чем выше состояние, тем выше огонь. Отметки общие."
                                    : "Horizon: a sun over the heart's line or under water. Flame: the higher your state, the taller the fire. The marks are the same.") {
                SettingsSegmented(ru ? "Вид" : "Look", selection: $stateLook) {
                    ForEach(StateLook.allCases) { Text($0.title(ru)).tag($0.rawValue) }
                }
                .labelsHidden()
                .fixedSize()
            }
            SettingsRow(symbol: "heart", title: ru ? "Спрашивать «Как ваше состояние?»" : "Ask “How is your state?”",
                        caption: ru ? "Карточка справа сверху, ответ от 0 до 10 одним нажатием. Если недавно отметили сами, лишний раз не спросит."
                                    : "A card at the top right, answered 0 to 10 in one click. Just marked it yourself, and it does not ask again.") {
                HStack(spacing: 8) {
                    Button(ru ? "Показать пример" : "Show a sample") { StateAskService.shared.preview() }
                    Toggle(ru ? "Спрашивать" : "Ask", isOn: $stateAsk)
                        .labelsHidden().toggleStyle(PanelSwitchStyle())
                        .onChange(of: stateAsk) { _, _ in StateAskService.shared.check() }
                }
            }
            SettingsRow(symbol: "timer", title: ru ? "Как часто" : "How often",
                        caption: ru ? "От 5 минут до 4 часов, считая от начала." : "From 5 minutes to 4 hours, counted from the start.") {
                SettingsStepper(ru ? "Как часто" : "How often", value: $stateAskEvery, in: StateSchedule.everyRange,
                                step: StateSchedule.everyStep, text: StateStyle.every(stateAskEvery, ru))
            }
            .disabled(!stateAsk)
            SettingsRow(symbol: "clock", title: ru ? "Со скольки до скольки" : "Between",
                        caption: ru ? "Можно через полночь: например, с 20:00 до 02:00. Одинаковое время — весь день."
                                    : "Past midnight works too: 20:00 to 02:00. The same time twice is all day.") {
                HStack(spacing: 6) {
                    stateTimePicker(ru ? "С" : "From", $stateAskFrom)
                    Text("–").foregroundStyle(.secondary)
                    stateTimePicker(ru ? "До" : "To", $stateAskTo)
                }
            }
            .disabled(!stateAsk)
            SettingsRow(symbol: "speaker.wave.2", title: ru ? "Звук вопроса" : "Question sound",
                        caption: ru ? "Мелодия вместе с карточкой. Громкость общая с напоминаниями." : "A melody with the card, at the reminders' volume.") {
                HStack(spacing: 8) {
                    Menu {
                        Section(ru ? "Мелодии" : "Melodies") { stateSounds(EventAlertSounds.own, ru) }
                        Section(ru ? "Космос" : "Cosmic") { stateSounds(EventAlertSounds.cosmic, ru) }
                    } label: {
                        Text(EventAlertSounds.title(stateAskSoundName, ru: ru))
                    }
                    .settingsMenu()
                    Button { EventAlertSounds.play(stateAskSoundName) } label: { Image(systemName: "play.fill") }
                        .help(ru ? "Прослушать" : "Listen")
                    Toggle(ru ? "Звук вопроса" : "Question sound", isOn: $stateAskSound)
                        .labelsHidden().toggleStyle(PanelSwitchStyle())
                }
            }
            .disabled(!stateAsk)
        }
    }

    private func stateTimePicker(_ title: String, _ value: Binding<Int>) -> some View {
        SettingsMenuPicker(title, selection: value) {
            // A time off the half hour, as from a backup, still shows.
            ForEach(Set(stride(from: 0, to: 1440, by: 30)).union([value.wrappedValue]).sorted(), id: \.self) { Text(StateStyle.clock($0)).tag($0) }
        }
    }

    private func stateSounds(_ melodies: [EventAlertSounds.Melody], _ ru: Bool) -> some View {
        ForEach(melodies, id: \.id) { melody in
            Button(ru ? melody.ru : melody.en) {
                stateAskSoundName = "own:\(melody.id)"
                EventAlertSounds.play(stateAskSoundName)
            }
        }
    }

    /// Reminders of calendar events: a sound and a glass card, each on its
    /// own switch, at the start or a few minutes before.
    private var eventAlertsCard: some View {
        let ru = l10n.language == .ru
        return SettingsCard(title: ru ? "Напоминания о событиях" : "Event reminders") {
            SettingsRow(symbol: "speaker.wave.2", title: ru ? "Звук" : "Sound",
                        caption: ru ? "Мелодия, когда подходит событие из календаря." : "A melody as a calendar event comes.") {
                HStack(spacing: 8) {
                    Menu {
                        Section(ru ? "Мелодии" : "Melodies") {
                            ForEach(EventAlertSounds.own, id: \.id) { soundItem("own:\($0.id)", ru: ru) }
                        }
                        Section(ru ? "Космос" : "Cosmic") {
                            ForEach(EventAlertSounds.cosmic, id: \.id) { soundItem("own:\($0.id)", ru: ru) }
                        }
                    } label: {
                        Text(EventAlertSounds.title(eventAlertSoundName, ru: ru))
                    }
                    .settingsMenu()
                    Button {
                        EventAlertSounds.play(eventAlertSoundName)
                    } label: {
                        Image(systemName: "play.fill")
                    }
                    .help(ru ? "Прослушать" : "Listen")
                    Toggle(ru ? "Звук" : "Sound", isOn: $eventAlertSound)
                        .labelsHidden().toggleStyle(PanelSwitchStyle())
                }
            }
            SettingsRow(symbol: "speaker.wave.1", title: ru ? "Громкость" : "Volume",
                        caption: ru ? "Громкость мелодии напоминания, в пределах громкости Mac." : "The reminder melody's level, within the Mac's volume.") {
                HStack(spacing: 10) {
                    Slider(value: $eventAlertVolume, in: 5...100, step: 5) { Text(ru ? "Громкость" : "Volume") }
                        onEditingChanged: { editing in
                            if !editing { EventAlertSounds.play(eventAlertSoundName) }
                        }
                        .labelsHidden()
                        .frame(width: 200)
                        .accessibilityValue("\(Int(eventAlertVolume))%")
                    Text("\(Int(eventAlertVolume))%").monospacedDigit().foregroundStyle(.secondary)
                        .frame(width: 40, alignment: .trailing)
                }
            }
            .disabled(!eventAlertSound)
            SettingsRow(symbol: "rectangle.on.rectangle", title: ru ? "Всплывающее окно" : "Pop-up card",
                        caption: ru ? "Стеклянная карточка справа вверху с событием и временем."
                                    : "A glass card at the top right with the event and its time.") {
                HStack(spacing: 8) {
                    Button(ru ? "Показать пример" : "Show a sample") { EventAlertService.shared.preview() }
                    Toggle(ru ? "Всплывающее окно" : "Pop-up card", isOn: $eventAlertPopup)
                        .labelsHidden().toggleStyle(PanelSwitchStyle())
                }
            }
            SettingsRow(symbol: "circle.dashed", title: ru ? "Окантовка" : "Rim",
                        caption: ru ? "Светлая кромка вокруг карточки. 0% – без кромки." : "The card's light edge. 0% draws none.") {
                HStack(spacing: 10) {
                    Slider(value: $eventAlertRim, in: 0...100, step: 5) { Text(ru ? "Окантовка" : "Rim") }
                        .labelsHidden()
                        .frame(width: 200)
                        .accessibilityValue("\(Int(eventAlertRim))%")
                    Text("\(Int(eventAlertRim))%").monospacedDigit().foregroundStyle(.secondary)
                        .frame(width: 40, alignment: .trailing)
                }
            }
            .disabled(!eventAlertPopup)
            SettingsRow(symbol: "hourglass", title: ru ? "Сколько висит" : "Stays for",
                        caption: ru ? "Карточка закроется сама или будет висеть, пока не закроете." : "The card closes itself, or stays until you close it.") {
                SettingsSegmented(ru ? "Сколько висит" : "Stays for", selection: $eventAlertPopupStay) {
                    ForEach(EventAlertService.stayChoices, id: \.self) { minutes in
                        Text(minutes == 0 ? (ru ? "Пока не закрою" : "Until closed")
                                          : (ru ? "\(minutes) мин" : "\(minutes) min")).tag(minutes)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
            .disabled(!eventAlertPopup)
            SettingsRow(symbol: "square.stack", title: ru ? "Вид" : "Layout",
                        caption: ru ? "Несколько окон: списком друг под другом или стопкой – новое спереди, прошлые выглядывают сверху. Нажмите на стопку, чтобы раскрыть."
                                    : "Several cards: a list, one under another, or a stack with the newest in front and the earlier ones peeking above. Click the stack to open it.") {
                SettingsSegmented(ru ? "Вид" : "Layout", selection: $eventAlertStack) {
                    Text(ru ? "Список" : "List").tag(false)
                    Text(ru ? "Стопка" : "Stack").tag(true)
                }
                .labelsHidden()
                .fixedSize()
                .onChange(of: eventAlertStack) { _, _ in EventAlertService.shared.relayout() }
            }
            .disabled(!eventAlertPopup)
            countColorRow(ru: ru).disabled(!eventAlertPopup || !eventAlertStack)
            SettingsRow(symbol: "bell.badge", title: ru ? "Когда напоминать" : "When",
                        caption: ru ? "В начале события или заранее." : "At the start of the event, or ahead of it.") {
                SettingsSegmented(ru ? "Когда напоминать" : "When", selection: $eventAlertLead) {
                    ForEach(EventAlertService.leadChoices, id: \.self) { minutes in
                        Text(minutes == 0 ? (ru ? "В начале" : "At start")
                                          : (ru ? "За \(minutes)" : "\(minutes) min")).tag(minutes)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
            .disabled(!eventAlertSound && !eventAlertPopup)
        }
    }

    /// Payments: the sound of coins and a card with the amount. Not wired to
    /// mail or Telegram yet; the sample shows how one will look.
    private var paymentAlertsCard: some View {
        let ru = l10n.language == .ru
        return SettingsCard(title: ru ? "Настоящие поступления" : "Real payments") {
            SettingsRow(symbol: "rectangle.on.rectangle", title: ru ? "Всплывающее окно" : "Pop-up card",
                        caption: ru ? "Карточка с суммой справа вверху. Источник (почта, Telegram) подключим позже."
                                    : "A card with the amount at the top right. Sources (mail, Telegram) come later.") {
                HStack(spacing: 8) {
                    Button(ru ? "Показать пример" : "Show a sample") { PaymentAlertService.shared.preview() }
                    Toggle(ru ? "Всплывающее окно" : "Pop-up card", isOn: $paymentPopup)
                        .labelsHidden().toggleStyle(PanelSwitchStyle())
                }
            }
            SettingsRow(symbol: "paintpalette", title: ru ? "Стиль" : "Style",
                        caption: ru ? "1 – зелёная полоска, как у напоминаний. 2 – золотая монета."
                                    : "1: a green bar, as on reminders. 2: a gold coin.") {
                SettingsSegmented(ru ? "Стиль" : "Style", selection: $paymentStyle) {
                    Text(ru ? "1 · Полоска" : "1 · Bar").tag(1)
                    Text(ru ? "2 · Монета" : "2 · Coin").tag(2)
                }
                .labelsHidden()
                .fixedSize()
            }
            .disabled(!paymentPopup)
            SettingsRow(symbol: "dollarsign.circle", title: ru ? "Валюта" : "Currency",
                        caption: ru ? "Если источник не назвал свою." : "When the source names none.") {
                SettingsMenuPicker(ru ? "Валюта" : "Currency", selection: $paymentCurrency) {
                    ForEach(PaymentCurrency.allCases) { currency in
                        Text("\(currency.symbol)  \(currency.rawValue)").tag(currency.rawValue)
                    }
                }
            }
            SettingsRow(symbol: "speaker.wave.2", title: ru ? "Звук" : "Sound",
                        caption: ru ? "Звон монет, когда приходит поступление." : "Coins as a payment comes in.") {
                HStack(spacing: 8) {
                    Menu {
                        ForEach(PaymentAlertSounds.all, id: \.id) { sound in
                            Button {
                                paymentSoundName = sound.id
                                PaymentAlertSounds.play(sound.id)
                            } label: {
                                if sound.id == paymentSoundName {
                                    Label(PaymentAlertSounds.title(sound.id, ru: ru), systemImage: "checkmark")
                                } else {
                                    Text(PaymentAlertSounds.title(sound.id, ru: ru))
                                }
                            }
                        }
                    } label: {
                        Text(PaymentAlertSounds.title(paymentSoundName, ru: ru))
                    }
                    .settingsMenu()
                    Button {
                        PaymentAlertSounds.play(paymentSoundName)
                    } label: {
                        Image(systemName: "play.fill")
                    }
                    .help(ru ? "Прослушать" : "Listen")
                    Toggle(ru ? "Звук" : "Sound", isOn: $paymentSound)
                        .labelsHidden().toggleStyle(PanelSwitchStyle())
                }
            }
            SettingsRow(symbol: "speaker.wave.1", title: ru ? "Громкость" : "Volume",
                        caption: ru ? "В пределах громкости Mac." : "Within the Mac's volume.") {
                HStack(spacing: 10) {
                    Slider(value: $paymentVolume, in: 5...100, step: 5) { Text(ru ? "Громкость" : "Volume") }
                        onEditingChanged: { editing in
                            if !editing { PaymentAlertSounds.play(paymentSoundName) }
                        }
                        .labelsHidden()
                        .frame(width: 200)
                        .accessibilityValue("\(Int(paymentVolume))%")
                    Text("\(Int(paymentVolume))%").monospacedDigit().foregroundStyle(.secondary)
                        .frame(width: 40, alignment: .trailing)
                }
            }
            .disabled(!paymentSound)
            SettingsRow(symbol: "circle.dashed", title: ru ? "Окантовка" : "Rim",
                        caption: ru ? "Светлая кромка вокруг карточки. 0% – без кромки." : "The card's light edge. 0% draws none.") {
                HStack(spacing: 10) {
                    Slider(value: $paymentRim, in: 0...100, step: 5) { Text(ru ? "Окантовка" : "Rim") }
                        .labelsHidden()
                        .frame(width: 200)
                        .accessibilityValue("\(Int(paymentRim))%")
                    Text("\(Int(paymentRim))%").monospacedDigit().foregroundStyle(.secondary)
                        .frame(width: 40, alignment: .trailing)
                }
            }
            .disabled(!paymentPopup)
            SettingsRow(symbol: "hourglass", title: ru ? "Сколько висит" : "Stays for",
                        caption: ru ? "Карточка закроется сама или будет висеть, пока не закроете." : "The card closes itself, or stays until you close it.") {
                SettingsSegmented(ru ? "Сколько висит" : "Stays for", selection: $paymentStay) {
                    ForEach(EventAlertService.stayChoices, id: \.self) { minutes in
                        Text(minutes == 0 ? (ru ? "Пока не закрою" : "Until closed")
                                          : (ru ? "\(minutes) мин" : "\(minutes) min")).tag(minutes)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
            .disabled(!paymentPopup)
            SettingsRow(symbol: "square.stack", title: ru ? "Вид" : "Layout",
                        caption: ru ? "Несколько окон: списком друг под другом или стопкой – новое спереди, прошлые выглядывают сверху. Нажмите на стопку, чтобы раскрыть."
                                    : "Several cards: a list, one under another, or a stack with the newest in front and the earlier ones peeking above. Click the stack to open it.") {
                SettingsSegmented(ru ? "Вид" : "Layout", selection: $paymentStack) {
                    Text(ru ? "Список" : "List").tag(false)
                    Text(ru ? "Стопка" : "Stack").tag(true)
                }
                .labelsHidden()
                .fixedSize()
                .onChange(of: paymentStack) { _, _ in EventAlertService.shared.relayout() }
            }
            .disabled(!paymentPopup)
            countColorRow(ru: ru).disabled(!paymentPopup || !paymentStack)
        }
    }

    /// The count on a closed stack: glass, or a solid colour. One choice for
    /// reminders and payments alike.
    private func countColorRow(ru: Bool) -> some View {
        SettingsRow(symbol: "number.circle", title: ru ? "Счётчик стопки" : "Stack count",
                    caption: ru ? "Кружок с числом окон в левом углу свёрнутой стопки. Двумя пальцами вправо по стопке – закрыть её всю."
                                : "The circle with how many cards, on a closed stack's left corner. Two fingers to the right over the stack close it all.") {
            HStack(spacing: 6) {
                ForEach(AlertCountColor.allCases) { choice in
                    let selected = alertCountColor == choice.rawValue
                    Button { alertCountColor = choice.rawValue } label: {
                        ZStack {
                            if let color = choice.color {
                                Circle().fill(color)
                            } else {
                                Circle().fill(Color.white.opacity(0.14))
                                Circle().strokeBorder(Color.white.opacity(0.45), lineWidth: 0.8)
                            }
                        }
                        .frame(width: 18, height: 18)
                        .overlay(Circle().strokeBorder(.white.opacity(selected ? 0.95 : 0.18), lineWidth: selected ? 2 : 0.5).padding(selected ? -3 : 0))
                        .frame(width: 24, height: 24)
                        .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help(choice.name(ru))
                    .accessibilityLabel(choice.name(ru))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    private func soundItem(_ id: String, ru: Bool) -> some View {
        Button {
            eventAlertSoundName = id
            EventAlertSounds.play(id)
        } label: {
            if id == eventAlertSoundName {
                Label(EventAlertSounds.title(id, ru: ru), systemImage: "checkmark")
            } else {
                Text(EventAlertSounds.title(id, ru: ru))
            }
        }
    }

    @State private var dockDragItem: EdgeDockItem?

    private func edgeDockBinding(_ item: EdgeDockItem) -> Binding<Bool> {
        Binding {
            edgeDockItems.split(separator: ",").contains(Substring(item.rawValue))
        } set: { on in
            var items = edgeDockItems.split(separator: ",").map(String.init).filter { $0 != item.rawValue }
            if on { items.append(item.rawValue) }
            edgeDockItems = items.joined(separator: ",")
        }
    }
}
