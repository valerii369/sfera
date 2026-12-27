import AppKit
import SwiftUI

/// A link kept with a task: a video, a document, a page.
struct TaskLink: Codable, Equatable, Identifiable {
    var id = UUID()
    var url: String
    /// The page's own name, filled in once it is read; never set, the site.
    var title: String?

    var address: URL? { TaskLink.normalized(url) }
    var host: String {
        guard let address else { return url }
        if address.isFileURL { return address.lastPathComponent }
        var host = address.host ?? url
        if host.hasPrefix("www.") { host.removeFirst(4) }
        return host
    }
    var kind: TaskLinkKind { TaskLinkKind.of(address) }
    var name: String {
        if let title, !title.isEmpty { return title }
        return kind == .youtube ? "YouTube" : host
    }

    /// What was typed or copied as an address: a scheme added when it has
    /// none; nil when it is no address at all.
    static func normalized(_ text: String) -> URL? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(" ") else { return nil }
        if text.hasPrefix("/") || text.hasPrefix("~/") {
            return URL(fileURLWithPath: (text as NSString).expandingTildeInPath)
        }
        let full = text.contains("://") ? text : "https://" + text
        guard let url = URL(string: full), let scheme = url.scheme?.lowercased() else { return nil }
        if scheme == "file" { return url }
        guard let host = url.host, host.contains(".") || host == "localhost" else {
            // Other apps' own links (obsidian://, notion://) open as they are.
            return ["http", "https"].contains(scheme) ? nil : url
        }
        return url
    }

    /// The address on the clipboard, if it holds one.
    static func onClipboard() -> URL? {
        let board = NSPasteboard.general
        if let url = board.readObjects(forClasses: [NSURL.self], options: nil)?.first as? URL,
           url.scheme != nil { return url }
        guard let text = board.string(forType: .string), text.count < 2048 else { return nil }
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard line.contains("://") || line.hasPrefix("www.") else { return nil }
        return normalized(line)
    }
}

enum TaskLinkKind {
    case youtube, doc, web

    static func of(_ url: URL?) -> TaskLinkKind {
        guard let url else { return .web }
        if url.isFileURL { return .doc }
        let host = (url.host ?? "").lowercased()
        if host == "youtu.be" || host.hasSuffix("youtube.com") { return .youtube }
        let docHosts = ["docs.google.com", "drive.google.com", "notion.so", "notion.site", "dropbox.com", "icloud.com"]
        if docHosts.contains(where: { host == $0 || host.hasSuffix("." + $0) }) { return .doc }
        let docTypes = ["pdf", "doc", "docx", "pages", "txt", "md", "rtf", "key", "numbers", "xlsx", "pptx", "epub"]
        if docTypes.contains(url.pathExtension.lowercased()) { return .doc }
        if !["http", "https"].contains(url.scheme?.lowercased() ?? "") { return .doc }
        return .web
    }

    var symbol: String {
        switch self {
        case .youtube: return "play.rectangle.fill"
        case .doc: return "doc.text.fill"
        case .web: return "globe"
        }
    }

    var color: Color {
        switch self {
        case .youtube: return Color(red: 1, green: 0.27, blue: 0.24)
        case .doc: return Color(red: 0.38, green: 0.64, blue: 1)
        case .web: return .white.opacity(0.7)
        }
    }
}

/// A link's kind as a small sign: YouTube's play in a softly rounded red
/// tile (the system symbol's corners read sharp at this size), the others
/// as their symbols.
struct TaskLinkGlyph: View {
    let kind: TaskLinkKind
    let size: CGFloat
    var tint: Color? = nil

    var body: some View {
        if kind == .youtube {
            RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                .fill(kind.color)
                .frame(width: size * 1.3, height: size * 0.92)
                .overlay(Image(systemName: "play.fill").font(.system(size: size * 0.44, weight: .bold))
                    .foregroundStyle(.white).offset(x: size * 0.03))
        } else {
            Image(systemName: kind.symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(tint ?? kind.color)
        }
    }
}

/// A page's own name: a video's from YouTube, any other page's from its
/// title. Nil when it cannot be read.
enum TaskLinkTitle {
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 8
        configuration.httpAdditionalHeaders = ["User-Agent": "Mozilla/5.0 (Macintosh) AppleWebKit/605.1.15 Safari/605.1.15",
                                               "Accept-Language": "ru,en;q=0.8"]
        return URLSession(configuration: configuration)
    }()

    static func read(_ url: URL) async -> String? {
        if url.isFileURL { return url.deletingPathExtension().lastPathComponent }
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        if TaskLinkKind.of(url) == .youtube,
           var parts = URLComponents(string: "https://www.youtube.com/oembed") {
            parts.queryItems = [URLQueryItem(name: "format", value: "json"),
                                URLQueryItem(name: "url", value: url.absoluteString)]
            if let api = parts.url, let (data, _) = try? await session.data(from: api),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let title = json["title"] as? String, !title.isEmpty {
                return title
            }
        }
        guard let (data, response) = try? await session.data(from: url),
              (response as? HTTPURLResponse).map({ (200..<400).contains($0.statusCode) }) ?? true
        else { return nil }
        let html = String(decoding: data.prefix(400_000), as: UTF8.self)
        let patterns = [#"<meta[^>]+property=["']og:title["'][^>]+content=["']([^"']+)["']"#,
                        #"<meta[^>]+content=["']([^"']+)["'][^>]+property=["']og:title["']"#,
                        #"<title[^>]*>([\s\S]*?)</title>"#]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
                  let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
                  let range = Range(match.range(at: 1), in: html) else { continue }
            let title = decode(String(html[range]))
            if !title.isEmpty { return String(title.prefix(140)) }
        }
        return nil
    }

    private static func decode(_ text: String) -> String {
        var out = text
        for (entity, char) in [("&amp;", "&"), ("&quot;", "\""), ("&#39;", "'"), ("&#x27;", "'"), ("&apos;", "'"),
                               ("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " "), ("&mdash;", "—"), ("&ndash;", "–"),
                               ("&laquo;", "«"), ("&raquo;", "»")] {
            out = out.replacingOccurrences(of: entity, with: char)
        }
        if let regex = try? NSRegularExpression(pattern: "&#(x?)([0-9a-fA-F]+);") {
            for match in regex.matches(in: out, range: NSRange(out.startIndex..., in: out)).reversed() {
                guard let whole = Range(match.range, in: out), let hexRange = Range(match.range(at: 1), in: out),
                      let numRange = Range(match.range(at: 2), in: out),
                      let code = UInt32(out[numRange], radix: out[hexRange].isEmpty ? 10 : 16),
                      let scalar = Unicode.Scalar(code) else { continue }
                out.replaceSubrange(whole, with: String(Character(scalar)))
            }
        }
        return out.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

extension TaskStore {
    /// A link added to a task; its page's name is read after.
    func addLink(_ id: UUID, url: URL, title: String? = nil) {
        let link = TaskLink(url: url.isFileURL ? url.path : url.absoluteString, title: title)
        amend(id) { $0.links = ($0.links ?? []) + [link] }
        guard title == nil else { return }
        Task { @MainActor in
            guard let name = await TaskLinkTitle.read(url) else { return }
            self.amend(id) { task in
                guard let i = task.links?.firstIndex(where: { $0.id == link.id }), task.links?[i].title == nil else { return }
                task.links?[i].title = name
            }
        }
    }

    func removeLink(_ id: UUID, _ link: UUID) {
        amend(id) { task in
            task.links?.removeAll { $0.id == link }
            if task.links?.isEmpty == true { task.links = nil }
        }
    }

    static func open(_ link: TaskLink) {
        guard let url = link.address else { return }
        NSWorkspace.shared.open(url)
    }
}

/// The mark after a task's title: one link, its kind, a click opens it;
/// several, 🔗 and how many, a click lists them. The pointer on it lays a
/// faint capsule under it; on one link, after a moment, its name.
struct TaskLinkMark: View {
    let links: [TaskLink]
    let ru: Bool
    var remove: (TaskLink) -> Void
    @State private var hover = false
    @State private var tip = false
    @State private var listOpen = false
    @State private var rowHover: UUID?

    var body: some View {
        Button(action: click) {
            label
                .padding(.horizontal, 5)
                .frame(height: 18)
                .background(Capsule().fill(.white.opacity(hover || listOpen ? 0.08 : 0)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, -3)
        .onHover { inside in
            withAnimation(.easeOut(duration: 0.12)) { hover = inside }
            if inside, links.count == 1 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { if hover, !listOpen { tip = true } }
            } else { tip = false }
        }
        .popover(isPresented: $tip, arrowEdge: .bottom) {
            if let link = links.first {
                HStack(spacing: 6) {
                    Text(link.name).font(.system(size: 11.5, weight: .medium)).lineLimit(1)
                    Text(link.host).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
                .frame(maxWidth: 320)
                .padding(.horizontal, 10).padding(.vertical, 7)
            }
        }
        .popover(isPresented: $listOpen, arrowEdge: .bottom) { list }
    }

    @ViewBuilder private var label: some View {
        if links.count == 1, let link = links.first {
            TaskLinkGlyph(kind: link.kind, size: 10)
        } else {
            HStack(spacing: 2) {
                Image(systemName: "link").font(.system(size: 9.5, weight: .bold))
                Text("\(links.count)").font(.system(size: 10.5, weight: .semibold)).monospacedDigit()
            }
            .foregroundStyle(.white.opacity(hover || listOpen ? 0.85 : 0.55))
        }
    }

    private func click() {
        tip = false
        if links.count == 1, let link = links.first { TaskStore.open(link) } else { listOpen.toggle() }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(links) { link in
                HStack(spacing: 9) {
                    TaskLinkGlyph(kind: link.kind, size: 10.5, tint: link.kind == .web ? .secondary : nil)
                        .frame(width: 22, height: 22)
                        .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(link.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                        Text(link.host).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    if rowHover == link.id {
                        Button { remove(link) } label: {
                            Image(systemName: "xmark").font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(.secondary)
                                .frame(width: 20, height: 20)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(ru ? "Убрать ссылку из шага" : "Remove the link from the step")
                    } else {
                        Image(systemName: "arrow.up.right").font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.tertiary).frame(width: 20, height: 20)
                    }
                }
                .padding(.horizontal, 7).padding(.vertical, 5)
                .background(.primary.opacity(rowHover == link.id ? 0.08 : 0),
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentShape(Rectangle())
                .onTapGesture { listOpen = false; TaskStore.open(link) }
                .onHover { inside in
                    if inside { rowHover = link.id } else if rowHover == link.id { rowHover = nil }
                }
            }
        }
        .padding(5)
        .frame(width: 260)
    }
}

/// The field a link is added through, under its task: the address, and
/// the page's name filled in from it, which can be changed.
struct TaskLinkField: View {
    let ru: Bool
    var add: (URL, String?) -> Void
    var cancel: () -> Void
    @State private var address = ""
    @State private var title = ""
    /// The name the page gave; the field keeps it until it is typed over.
    @State private var readTitle: String?
    @State private var reading = false
    @FocusState private var focus: Field?
    private enum Field { case address, title }

    private var url: URL? { TaskLink.normalized(address) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Image(systemName: "link").font(.system(size: 10, weight: .semibold)).foregroundStyle(.orange)
                TextField(ru ? "Адрес ссылки" : "Link address", text: $address)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .focused($focus, equals: .address)
                    .onSubmit(commit)
            }
            .padding(.horizontal, 10).frame(height: 28)
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.orange.opacity(focus == .address ? 0.5 : 0.25), lineWidth: 1))
            HStack(spacing: 7) {
                Group {
                    if let url { TaskLinkGlyph(kind: TaskLinkKind.of(url), size: 10) }
                    else { Image(systemName: "textformat").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.45)) }
                }
                .frame(width: 14)
                TextField(ru ? "Название — подставится само" : "Name — filled in by itself", text: $title)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.85))
                    .focused($focus, equals: .title)
                    .onSubmit(commit)
                if reading { ProgressView().controlSize(.mini) }
            }
            .padding(.horizontal, 10).frame(height: 28)
            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            HStack(spacing: 10) {
                Spacer()
                Button(ru ? "Отмена" : "Cancel", action: cancel)
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.6))
                    .keyboardShortcut(.cancelAction)
                Button(action: commit) {
                    Text(ru ? "Добавить" : "Add")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(url == nil ? 0.4 : 1))
                        .padding(.horizontal, 11).frame(height: 24)
                        .background(Capsule().fill(Color.orange.opacity(url == nil ? 0.06 : 0.16)))
                        .overlay(Capsule().strokeBorder(Color.orange.opacity(url == nil ? 0.2 : 0.55), lineWidth: 0.8))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(url == nil)
            }
        }
        .padding(.leading, 28)
        .padding(.trailing, 4)
        .padding(.bottom, 10)
        .transition(.opacity)
        .onAppear { DispatchQueue.main.async { focus = .address } }
        .task(id: address) {
            guard let url else { reading = false; return }
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            reading = true
            let name = await TaskLinkTitle.read(url)
            guard !Task.isCancelled else { return }
            reading = false
            if let name, title.isEmpty || title == readTitle { title = name; readTitle = name }
        }
    }

    private func commit() {
        guard let url else { return }
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        add(url, name.isEmpty ? nil : name)
    }
}
