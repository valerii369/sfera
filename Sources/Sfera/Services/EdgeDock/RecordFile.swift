// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation

/// What reading a data file gave.
enum SafeLoad<T> {
    /// Not there yet: a fresh start.
    case missing
    case loaded(T)
    /// There, but unreadable: set aside next to it, never overwritten.
    case broken
}

/// Where the records lie: the app's folder, or a stand-in for a test.
protocol RecordDisk {
    func load<T: Decodable>(_ type: T.Type, _ name: String) -> SafeLoad<T>
    func save(_ data: Data, _ name: String)
    /// The entry could not even be turned into a file.
    func failed(_ name: String, _ error: Error)
}

/// How far a file has got since launch.
enum RecordState: Equatable {
    case closed, missing, loaded
    /// Set aside unread. It stays so till the next launch, whatever is
    /// written since: what is on screen is not all the person had.
    case broken
}

/// All the person's files at once: what is written together, and what comes
/// from outside, another device or a copy. Used on the main thread only.
final class Records {
    let disk: RecordDisk
    private var files: [String: AnyRecordFile] = [:]
    private var depth = 0
    private var waiting: [AnyRecordFile] = []

    init(disk: RecordDisk) { self.disk = disk }

    var names: Set<String> { Set(files.keys) }

    fileprivate func add(_ file: AnyRecordFile) {
        precondition(files[file.name] == nil, "\(file.name) already has an owner")
        files[file.name] = file
    }

    /// One act that changes several files: they are written one after another
    /// at its end, each once, so no other work comes between them.
    func together<T>(_ act: () throws -> T) rethrows -> T {
        depth += 1
        defer {
            depth -= 1
            if depth == 0 {
                let ready = waiting
                waiting = []
                ready.forEach { $0.write() }
            }
        }
        return try act()
    }

    fileprivate func save(_ file: AnyRecordFile) {
        guard depth > 0 else { file.write(); return }
        if !waiting.contains(where: { $0 === file }) { waiting.append(file) }
    }

    /// A file as it is now, to compare or send; nil when there is nothing to
    /// trust: not read yet, never written, or set aside unread.
    func current(_ name: String) -> Data? {
        guard let file = files[name], file.state == .loaded else { return nil }
        return file.data()
    }

    enum Taken: Equatable {
        case done
        /// Being typed into: try again later.
        case busy([String])
        /// No owner, or its owner has not read it, or could not.
        case closed([String])
        case unreadable([String])
    }

    /// Why these files cannot take records from outside now; nil, they can.
    func refusal(_ names: [String]) -> Taken? {
        let names = names.sorted()
        let closed = names.filter { name in
            guard let state = files[name]?.state else { return true }
            return state == .closed || state == .broken
        }
        guard closed.isEmpty else { return .closed(closed) }
        let busy = names.filter { files[$0]!.isBusy }
        return busy.isEmpty ? nil : .busy(busy)
    }

    /// Records from outside take the place of the ones here, on screen and on
    /// disk: all of the files, or none of them.
    func take(_ incoming: [String: Data]) -> Taken {
        let names = incoming.keys.sorted()
        if let refusal = refusal(names) { return refusal }
        // All of it is read first, so nothing is put in by halves.
        var ready: [(file: AnyRecordFile, put: () -> Void)] = []
        var unreadable: [String] = []
        for name in names {
            let file = files[name]!
            if let put = file.reading(incoming[name]!) { ready.append((file, put)) } else { unreadable.append(name) }
        }
        guard unreadable.isEmpty else { return .unreadable(unreadable) }
        together {
            for item in ready.filter({ !$0.file.follows }) + ready.filter({ $0.file.follows }) {
                item.put()
                item.file.save()
            }
        }
        return .done
    }
}

protocol AnyRecordFile: AnyObject {
    var name: String { get }
    var follows: Bool { get }
    var state: RecordState { get }
    var isBusy: Bool { get }
    func data() -> Data?
    /// Nil when it is not this file's records; else puts them on screen.
    func reading(_ data: Data) -> (() -> Void)?
    func save()
    func write()
}

/// One file of the person's records, and its only owner. The owner keeps the
/// records and shows them; this reads them once, writes them whole, and lets
/// the ones from outside in.
final class RecordFile<Value: Codable>: AnyRecordFile {
    let name: String
    /// Partly worked out from another file (income is spread over pockets):
    /// from outside it is put in last, so it is not worked out twice.
    let follows: Bool
    private(set) var state = RecordState.closed
    private let records: Records
    private let format: JSONEncoder.OutputFormatting
    private var value: (() -> Value)?
    private var busy: () -> Bool = { false }
    private var replace: ((Value) -> Void)?

    init(_ name: String, in records: Records, format: JSONEncoder.OutputFormatting = .prettyPrinted, follows: Bool = false) {
        self.name = name
        self.records = records
        self.format = format
        self.follows = follows
        records.add(self)
    }

    /// Reads the file, once. Until then nothing is saved: the owner's list is
    /// still empty, not the person's.
    func open(now value: @escaping () -> Value, busy: @escaping () -> Bool = { false },
              replace: @escaping (Value) -> Void) -> Value? {
        guard state == .closed else { return nil }
        self.value = value
        self.busy = busy
        self.replace = replace
        switch records.disk.load(Value.self, name) {
        case .missing: state = .missing
        case .broken: state = .broken
        case .loaded(let saved): state = .loaded; return saved
        }
        return nil
    }

    func save() {
        guard state != .closed else { return }
        records.save(self)
    }

    var isBusy: Bool { busy() }

    func write() {
        do {
            guard let data = try encoded() else { return }
            records.disk.save(data, name)
            if state == .missing { state = .loaded }
        } catch { records.disk.failed(name, error) }
    }

    func data() -> Data? { (try? encoded()) ?? nil }

    private func encoded() throws -> Data? {
        guard let value else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = format
        return try encoder.encode(value())
    }

    func reading(_ data: Data) -> (() -> Void)? {
        guard let replace, let new = try? JSONDecoder().decode(Value.self, from: data) else { return nil }
        return { replace(new) }
    }
}
