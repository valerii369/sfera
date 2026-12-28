import AppKit

/// Where the side panel keeps its own data: tasks, ideas, self-work, water,
/// one's state and stickers, one JSON file each.
enum DataFiles {
    static let names = ["tasks.json", "ideas.json", "selfwork.json", "water.json", "state.json", "stickers.json", "days.json", "shelves.json", "payments.json", "flow.json", "finance.json", "mymandala.json"]

    static var folder: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent(AppDataFolder.name, isDirectory: true)
    }
}

/// The app's own folder, with everything `SafeData` does to lose nothing.
struct AppDisk: RecordDisk {
    func load<T: Decodable>(_ type: T.Type, _ name: String) -> SafeLoad<T> {
        SafeData.load(type, from: DataFiles.folder?.appendingPathComponent(name))
    }
    func save(_ data: Data, _ name: String) {
        guard let folder = DataFiles.folder else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        SafeData.save(data, to: folder.appendingPathComponent(name))
    }
    func failed(_ name: String, _ error: Error) { SafeData.warn(name, error) }
}

extension Records {
    static let shared = Records(disk: AppDisk())
}

extension RecordFile {
    convenience init(_ name: String, format: JSONEncoder.OutputFormatting = .prettyPrinted, follows: Bool = false) {
        self.init(name, in: .shared, format: format, follows: follows)
    }
}

/// Reads a data file without ever losing it. A file that cannot be read is
/// not left to be overwritten by an empty list: it is moved aside under a
/// dated name, and the person is told where it is and how to get the data
/// back from a copy.
enum SafeData {
    private static var setAside: [String] = []
    private static var alertPending = false
    /// The files that could not be read since launch: today's copy of them
    /// may be the last good one.
    private(set) static var broken: Set<String> = []

    static func load<T: Decodable>(_ type: T.Type, from file: URL?) -> SafeLoad<T> {
        guard let file, FileManager.default.fileExists(atPath: file.path) else { return .missing }
        if let data = try? Data(contentsOf: file), let value = try? JSONDecoder().decode(type, from: data) {
            return .loaded(value)
        }
        let stamp = DateFormatter.sferaStamp.string(from: Date())
        let base = file.deletingPathExtension().lastPathComponent
        let aside = file.deletingLastPathComponent().appendingPathComponent("\(base) (не прочитан \(stamp)).json")
        try? FileManager.default.moveItem(at: file, to: aside)
        broken.insert(file.lastPathComponent)
        DataBackup.shared.keepBeforeDamage(file.lastPathComponent)
        setAside.append("«\(file.lastPathComponent)» → «\(aside.lastPathComponent)»")
        tell()
        return .broken
    }

    private static var warnedAt: Date?

    /// Writes a data file, and says so when it cannot: an entry that is only
    /// on screen would be gone after quitting.
    static func save(_ data: Data, to file: URL) {
        do { try data.write(to: file, options: .atomic) } catch { warn(file.lastPathComponent, error) }
    }

    static func warn(_ name: String, _ error: Error) {
        NSLog("Sfera Guro: \(name) not saved: \(error.localizedDescription)")
        if let warnedAt, Date().timeIntervalSince(warnedAt) < 600 { return }
        warnedAt = Date()
        let reason = error.localizedDescription
        DispatchQueue.main.async {
            let ru = L10n.shared.language == .ru
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = ru ? "Последняя запись не сохранилась на диск" : "The last entry was not saved to disk"
            alert.informativeText = reason + (ru
                ? "\n\nПроверьте, есть ли место на диске, и не закрывайте Sfera Guro: следующая запись сохранит всё сразу."
                : "\n\nCheck the free space and keep Sfera Guro open: the next entry saves everything at once.")
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    private static func tell() {
        guard !alertPending else { return }
        alertPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            alertPending = false
            let ru = L10n.shared.language == .ru
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = ru ? "Sfera Guro не смог прочитать свои данные" : "Sfera Guro could not read its data"
            alert.informativeText = (ru
                ? "Файлы отложены, а не стёрты:\n"
                : "The files were set aside, not erased:\n")
                + setAside.joined(separator: "\n")
                + (ru ? "\n\nВернуть данные: Настройки → Боковая панель → Копии данных → «Восстановить…»."
                      : "\n\nTo get them back: Settings → Side panel → Data copies → Restore…")
            setAside.removeAll()
            alert.addButton(withTitle: ru ? "Открыть копии" : "Open copies")
            alert.addButton(withTitle: "OK")
            NSApp.activate(ignoringOtherApps: true)
            if alert.runModal() == .alertFirstButtonReturn { DataBackup.shared.openFolder() }
        }
    }
}

extension DateFormatter {
    static let sferaDay: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f
    }()
    static let sferaStamp: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH-mm"; return f
    }()
}

/// Daily copies of the data in iCloud Drive (Documents when iCloud Drive is
/// off): a folder per day, the last 30 kept, older ones to the Trash.
final class DataBackup: ObservableObject {
    static let shared = DataBackup()
    static let keepDays = 30

    @Published private(set) var lastCopy: Date?
    private var timer: Timer?

    var root: URL {
        let fm = FileManager.default
        let cloud = fm.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
        let base = fm.fileExists(atPath: cloud.path)
            ? cloud
            : (fm.urls(for: .documentDirectory, in: .userDomainMask).first ?? fm.homeDirectoryForCurrentUser)
        return base.appendingPathComponent(AppDataFolder.name + " — копии данных", isDirectory: true)
    }

    var inICloud: Bool { root.path.contains("com~apple~CloudDocs") }

    /// On launch, then every six hours, so today's copy stays fresh.
    func start() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { self.copyNow() }
        timer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in self?.copyNow() }
    }

    /// Copies every data file into today's folder (or one named `label`).
    /// A file that is not valid JSON is never copied, and an empty list never
    /// replaces a copy that has something in it. Nil when any file was missed.
    @discardableResult
    func copyNow(label: String? = nil) -> URL? {
        let fm = FileManager.default
        guard let source = DataFiles.folder else { return nil }
        let folder = root.appendingPathComponent(label ?? DateFormatter.sferaDay.string(from: Date()), isDirectory: true)
        do { try fm.createDirectory(at: folder, withIntermediateDirectories: true) } catch { return nil }
        var missed: [String] = []
        for name in DataFiles.names {
            let from = source.appendingPathComponent(name), to = folder.appendingPathComponent(name)
            guard fm.fileExists(atPath: from.path) else { continue }
            guard let data = try? Data(contentsOf: from),
                  let json = try? JSONSerialization.jsonObject(with: data) else { missed.append(name); continue }
            if (json as? [Any])?.isEmpty == true, let old = try? Data(contentsOf: to),
               let oldJSON = try? JSONSerialization.jsonObject(with: old) as? [Any], !oldJSON.isEmpty { continue }
            do { try data.write(to: to, options: .atomic) } catch { missed.append(name) }
        }
        // Settings too, for reference; restoring brings back only the data.
        if let id = Bundle.main.bundleIdentifier, let prefs = UserDefaults.standard.persistentDomain(forName: id),
           let plist = try? PropertyListSerialization.data(fromPropertyList: prefs, format: .xml, options: 0) {
            try? plist.write(to: folder.appendingPathComponent("настройки.plist"), options: .atomic)
        }
        guard missed.isEmpty else {
            NSLog("Sfera Guro: not copied: \(missed.joined(separator: ", "))")
            return nil
        }
        DispatchQueue.main.async { self.lastCopy = Date() }
        if label == nil { prune() }
        return folder
    }

    /// The scratchpad has a file of its own, not among the daily copies: it is
    /// kept beside them before something takes its place.
    static let padsName = "Черновик.json"

    func keepPads(in folder: URL) -> Bool {
        guard let pads = ScratchpadService.shared.transferDocument() else { return false }
        return (try? pads.write(to: folder.appendingPathComponent(Self.padsName), options: .atomic)) != nil
    }

    /// The pads of a copy that has them, after today's are kept in `kept`.
    func restorePads(_ pads: Data, keeping kept: URL) -> Bool {
        keepPads(in: kept) && ScratchpadService.shared.takeTransferred(pads)
    }

    /// Today's copy of a file that has just turned out unreadable may be the
    /// last good one: it steps aside before anything can be copied over it.
    fileprivate func keepBeforeDamage(_ name: String) {
        let fm = FileManager.default
        let folder = root.appendingPathComponent(DateFormatter.sferaDay.string(from: Date()), isDirectory: true)
        let copy = folder.appendingPathComponent(name)
        let kept = folder.appendingPathComponent("\(copy.deletingPathExtension().lastPathComponent) (до сбоя).json")
        guard fm.fileExists(atPath: copy.path), !fm.fileExists(atPath: kept.path) else { return }
        try? fm.moveItem(at: copy, to: kept)
    }

    /// Day folders past the last 30 go to the Trash, never erased.
    private func prune() {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return }
        let days = items.filter { DateFormatter.sferaDay.date(from: $0.lastPathComponent) != nil }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        for old in days.dropFirst(Self.keepDays) { try? fm.trashItem(at: old, resultingItemURL: nil) }
    }

    private func tellNotRestored(_ text: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.shared.language == .ru ? "Восстановить не получилось" : "Not restored"
        alert.informativeText = text
        alert.runModal()
    }

    func openFolder() {
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        NSWorkspace.shared.open(root)
    }

    /// Picks a copy, keeps today's data as a copy of its own, puts the chosen
    /// files back and starts Sfera again so everything reads them.
    func chooseAndRestore() {
        let ru = L10n.shared.language == .ru
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = root
        panel.prompt = ru ? "Восстановить" : "Restore"
        panel.message = ru ? "Выберите папку с датой" : "Choose a dated folder"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        let found = DataFiles.names.filter { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) }
        let padsFile = folder.appendingPathComponent(Self.padsName), hasPads = FileManager.default.fileExists(atPath: padsFile.path)
        guard !found.isEmpty else {
            let alert = NSAlert()
            alert.messageText = ru ? "В этой папке нет данных Sfera Guro" : "No Sfera Guro data in this folder"
            alert.informativeText = ru ? "Выберите папку с датой внутри «Sfera — копии данных»." : "Pick a dated folder."
            alert.runModal()
            return
        }
        let alert = NSAlert()
        alert.messageText = ru ? "Восстановить данные из «\(folder.lastPathComponent)»?" : "Restore from “\(folder.lastPathComponent)”?"
        alert.informativeText = (ru ? "Вернутся: " : "Brings back: ") + (found + (hasPads ? [Self.padsName] : [])).joined(separator: ", ")
            + (ru ? ".\n\nТекущие данные сначала сохранятся отдельной копией «до восстановления», потом Sfera Guro перезапустится."
                  : ".\n\nToday's data is first kept as a copy of its own, then Sfera Guro restarts.")
        alert.addButton(withTitle: ru ? "Восстановить" : "Restore")
        alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn, let target = DataFiles.folder else { return }
        // All of the copy is read first, so nothing is put back by halves: a
        // copy still in iCloud may not open without the network.
        let read = found.compactMap { name in (try? Data(contentsOf: folder.appendingPathComponent(name))).map { (name, $0) } }
        let pads = hasPads ? try? Data(contentsOf: padsFile) : nil
        guard read.count == found.count, (pads != nil) == hasPads,
              let kept = copyNow(label: "до восстановления " + DateFormatter.sferaStamp.string(from: Date())),
              pads.map({ restorePads($0, keeping: kept) }) ?? true else {
            tellNotRestored(ru ? "Копия не читается целиком или текущие данные не удалось сохранить. Ничего не изменилось. Если копия в iCloud, проверьте интернет и место на диске."
                               : "The copy could not be read in full, or today's data could not be kept. Nothing was changed. If the copy is in iCloud, check the network and the free space.")
            return
        }
        let failed = read.filter { name, data in (try? data.write(to: target.appendingPathComponent(name), options: .atomic)) == nil }
        guard failed.isEmpty else {
            tellNotRestored((ru ? "Не записались: " : "Not written: ") + failed.map(\.0).joined(separator: ", ")
                + (ru ? ". Освободите место на диске и повторите. Прежние данные лежат в копии «до восстановления»."
                      : ". Free some space and try again. The earlier data is in the copy made just before."))
            return
        }
        let path = Bundle.main.bundlePath
        let relaunch = Process()
        relaunch.executableURL = URL(fileURLWithPath: "/bin/sh")
        relaunch.arguments = ["-c", "sleep 1; /usr/bin/open \"\(path)\""]
        try? relaunch.run()
        NSApp.terminate(nil)
    }
}

/// Clearing test runs out of the statistics: a part, or all of it. Always
/// asked first, and the data is copied aside before anything changes.
enum StatsReset {
    enum Part { case tasks, selfWork, water, state, all }

    static func ask(_ part: Part) {
        let ru = L10n.shared.language == .ru
        let tasks = ru ? "Фокус: снимутся все отметки «сделано» и история дней для колец недели. Сами шаги останутся."
                       : "Focus: every tick comes off, and the week's day history. The steps stay."
        let selfWork = ru ? "Отпускаю / Выбираю: шкалы начнутся заново с −100 сегодня, дни практик и баллы «Пути к себе» обнулятся. Программы и связи останутся."
                          : "Self-work: scales start over at −100 today, practice days and points cleared. Programs stay."
        let water = ru ? "Вода: удалятся все записи, и сегодняшние тоже. Цель и стаканы останутся."
                       : "Water: every glass is removed, today's too. Goal and sizes stay."
        let state = ru ? "Состояние: удалятся все отметки, и сегодняшние тоже. Опрос и его время останутся."
                       : "State: every mark is removed, today's too. The questions and their times stay."
        let (title, body): (String, String) = {
            switch part {
            case .tasks: return (ru ? "Сбросить статистику фокуса?" : "Reset Focus statistics?", tasks)
            case .selfWork: return (ru ? "Сбросить статистику «Отпускаю / Выбираю»?" : "Reset self-work statistics?", selfWork)
            case .water: return (ru ? "Сбросить статистику воды?" : "Reset water statistics?", water)
            case .state: return (ru ? "Сбросить отметки состояния?" : "Reset the state marks?", state)
            case .all: return (ru ? "Сбросить всю статистику?" : "Reset all statistics?", [tasks, selfWork, water, state].joined(separator: "\n\n"))
            }
        }()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = body + (ru
            ? "\n\nПеред сбросом сохранится копия «до сброса» в «Sfera — копии данных». Вернуть: Копии данных → «Восстановить…»."
            : "\n\nA copy is kept first; restore it from Data copies → Restore…")
        alert.addButton(withTitle: ru ? "Сбросить" : "Reset")
        alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
        // Return cancels: a reset is never one keystroke away.
        alert.buttons[0].hasDestructiveAction = true
        alert.buttons[0].keyEquivalent = ""
        alert.buttons[1].keyEquivalent = "\r"
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        // To the second: two resets within a minute keep a copy each.
        let stamp = DateFormatter.sferaStamp.string(from: Date()) + "-" + String(format: "%02d", Calendar.current.component(.second, from: Date()))
        guard DataBackup.shared.copyNow(label: "до сброса " + stamp) != nil else {
            let failed = NSAlert()
            failed.messageText = ru ? "Копия не сохранилась — сброс отменён" : "The copy failed, nothing was reset"
            failed.runModal()
            return
        }
        Records.shared.together {
            if part == .tasks || part == .all { TaskStore.shared.resetTicks(selfWork: false); DayJournal.shared.clear() }
            if part == .selfWork || part == .all { TaskStore.shared.resetTicks(selfWork: true); SelfStore.shared.resetStats() }
            if part == .water || part == .all { WaterStore.shared.clearAll() }
            if part == .state || part == .all { StateStore.shared.clearAll() }
        }
    }
}
