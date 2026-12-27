// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import SwiftUI

/// The one rhythm of every Settings page.
enum SettingsMetrics {
    /// The least height of a row, so rows with a switch, a menu or segments
    /// follow each other at the same step.
    static let row: CGFloat = 30
    /// Buttons, segments, fields and menus: one height.
    static let control: CGFloat = 30
    /// A tile one picks, and the picture inside it.
    static let tile: CGFloat = 18
    static let tilePicture: CGFloat = 12
    static let rowGap: CGFloat = 8
    static let cardGap: CGFloat = 14
    static let cardPadding: CGFloat = 16
    static let page: CGFloat = 22
    static let corner: CGFloat = 16
}

/// Three sizes of text on every Settings page, besides the titles.
extension Font {
    /// A row: its name and what stands beside it.
    static let settingsText = Font.system(size: 13)
    /// The name inside a tile.
    static let settingsBlock = Font.system(size: 12, weight: .medium)
    /// Small print.
    static let settingsSmall = Font.system(size: 11)
}

// MARK: - Where a row's title ends

private struct SettingsTitleEnd: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { context[.leading] }
}

private struct SettingsTitleMiddle: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { context[VerticalAlignment.center] }
}

extension HorizontalAlignment {
    static let settingsTitleEnd = HorizontalAlignment(SettingsTitleEnd.self)
}

extension VerticalAlignment {
    static let settingsTitleMiddle = VerticalAlignment(SettingsTitleMiddle.self)
}

/// Marks a view as an explanation of the row before it.
struct SettingsNoteTrait: LayoutValueKey {
    static let defaultValue = false
}

extension View {
    /// The title of a row or a card: an explanation that follows sits right after it.
    func settingsTitle() -> some View {
        alignmentGuide(.settingsTitleEnd) { $0[.trailing] }
            .alignmentGuide(.settingsTitleMiddle) { $0[VerticalAlignment.center] }
    }
}

/// Rows one under another at an even step. An explanation takes no row of its
/// own: its "i" stands beside the title of the row before it.
struct SettingsRows: Layout {
    var row = SettingsMetrics.row
    var spacing = SettingsMetrics.rowGap

    static var layoutProperties: LayoutProperties {
        var properties = LayoutProperties()
        properties.stackOrientation = .vertical
        return properties
    }

    private struct Arrangement {
        var size = CGSize.zero
        var frames: [CGRect] = []
        /// Where the last title ends, for an explanation after the whole group.
        var titleEnd: CGPoint?
    }

    private func arrange(_ subviews: Subviews, width proposed: CGFloat?) -> Arrangement {
        let width: CGFloat = if let proposed, proposed.isFinite { proposed } else {
            subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        }
        var result = Arrangement(size: CGSize(width: width, height: 0))
        /// The group's own title: what an explanation of a row without one belongs to.
        var heading: CGPoint?
        for view in subviews {
            let size = view.dimensions(in: ProposedViewSize(width: width, height: nil))
            if view[SettingsNoteTrait.self], let end = result.titleEnd {
                result.frames.append(CGRect(x: min(end.x + 5, width - size.width), y: end.y - size.height / 2,
                                            width: size.width, height: size.height))
                result.titleEnd?.x += size.width + 5
                if heading?.y == end.y { heading = result.titleEnd }
                continue
            }
            guard size.height > 0.5 || size.width > 0.5 else {
                result.frames.append(CGRect(x: 0, y: result.size.height, width: 0, height: 0))
                continue
            }
            if result.size.height > 0 { result.size.height += spacing }
            // A hairline or a caption keeps its own height.
            let slot = size.height > 15 ? max(size.height, row) : size.height
            let frame = CGRect(x: 0, y: result.size.height + (slot - size.height) / 2, width: size.width, height: size.height)
            result.frames.append(frame)
            result.size.height += slot
            if let end = size[explicit: .settingsTitleEnd] {
                result.titleEnd = CGPoint(x: end, y: frame.minY + (size[explicit: .settingsTitleMiddle] ?? size.height / 2))
            } else {
                // A button or a short line: beside it. A picture or a full-width row: by the title above.
                result.titleEnd = size.width < width - 40 && size.height <= row + 8 ? CGPoint(x: size.width, y: frame.midY) : heading
            }
            if heading == nil { heading = result.titleEnd }
        }
        return result
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, arrange(subviews, width: bounds.width).frames) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                       proposal: ProposedViewSize(width: view[SettingsNoteTrait.self] ? frame.width : bounds.width, height: frame.height))
        }
    }

    func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
                           subviews: Subviews, cache: inout ()) -> CGFloat? {
        guard guide == .settingsTitleEnd else { return nil }
        return arrange(subviews, width: bounds.width).titleEnd.map { bounds.minX + $0.x }
    }

    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
                           subviews: Subviews, cache: inout ()) -> CGFloat? {
        guard guide == .settingsTitleMiddle else { return nil }
        return arrange(subviews, width: bounds.width).titleEnd.map { bounds.minY + $0.y }
    }
}

// MARK: - Page and card

/// A scrolling page of cards under one title.
struct SettingsForm<Content: View>: View {
    var title: String?
    var note: String?
    let content: Content

    init(_ title: String? = nil, note: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.note = note
        self.content = content()
    }

    var body: some View {
        ScrollView {
            SettingsRows(row: 0, spacing: SettingsMetrics.cardGap) {
                if let title { Text(title).font(.title2.bold()).settingsTitle() }
                if let note { SettingsNote(note) }
                content
            }
            .padding(SettingsMetrics.page)
        }
    }
}

/// A card written the way a Form's section is.
struct SettingsSection<Header: View, Content: View>: View {
    let header: Header
    let content: Content

    init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header) {
        self.header = header()
        self.content = content()
    }

    init(@ViewBuilder content: () -> Content) where Header == EmptyView {
        self.init(content: content) { EmptyView() }
    }

    init(_ title: String, @ViewBuilder content: () -> Content) where Header == Text {
        self.init(content: content) { Text(title) }
    }

    var body: some View {
        SettingsRows {
            header.font(.headline).settingsTitle()
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(SettingsMetrics.cardPadding)
        .background(SettingsCardBackground(cornerRadius: SettingsMetrics.corner))
    }
}

// MARK: - Rows with a title on the left and the control on the right

struct SettingsLabeled<Control: View>: View {
    let title: String
    let control: Control

    init(_ title: String, @ViewBuilder control: () -> Control) {
        self.title = title
        self.control = control()
    }

    var body: some View {
        HStack(spacing: 12) {
            Text(title).settingsTitle()
            Spacer(minLength: 12)
            control
        }
    }
}

struct SettingsPicker<Value: Hashable, Options: View>: View {
    let title: String
    @Binding var selection: Value
    let options: Options

    init(_ title: String, selection: Binding<Value>, @ViewBuilder options: () -> Options) {
        self.title = title
        _selection = selection
        self.options = options()
    }

    var body: some View {
        SettingsLabeled(title) {
            SettingsMenuPicker(title, selection: $selection) { options }
        }
    }
}

/// A labelled control's own layout: the title, then the control at the far
/// edge; the control alone where labels are hidden.
@available(macOS 15.0, *)
struct SettingsLabeledStyle: LabeledContentStyle {
    @Environment(\.labelsVisibility) private var labels

    func makeBody(configuration: Configuration) -> some View {
        if labels == .hidden {
            configuration.content
        } else {
            HStack(spacing: 12) {
                configuration.label.settingsTitle()
                Spacer(minLength: 12)
                configuration.content.labelsHidden()
            }
        }
    }
}

/// What a row says and what one can do about it: the buttons at the right
/// while they fit, under the words otherwise.
struct SettingsActionRow<Title: View, Actions: View>: View {
    let title: Title
    let actions: Actions

    init(@ViewBuilder title: () -> Title, @ViewBuilder actions: () -> Actions) {
        self.title = title()
        self.actions = actions()
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                title
                Spacer(minLength: 12)
                HStack(spacing: 8) { actions }.fixedSize()
            }
            VStack(alignment: .leading, spacing: 8) {
                title
                HStack(spacing: 8) { actions }
            }
        }
    }
}

// MARK: - Small print

/// Small print of two lines at most; the pointer over it shows the rest.
struct SettingsSmallText: View {
    let text: String
    var font: Font = .settingsSmall
    @State private var isCut = false

    init(_ text: String, font: Font = .settingsSmall) {
        self.text = text
        self.font = font
    }

    var body: some View {
        Text(text)
            .font(font)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .background { measure }
            .settingsHoverNote(isCut ? text : nil)
            .accessibilityLabel(text)
    }

    private var measure: some View {
        GeometryReader { shown in
            Text(text).font(font)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: shown.size.width, alignment: .leading)
                .hidden()
                .background(GeometryReader { whole in
                    Color.clear
                        .onAppear { isCut = whole.size.height > shown.size.height + 1 }
                        .onChange(of: whole.size.height - shown.size.height) { _, extra in isCut = extra > 1 }
                })
        }
        .accessibilityHidden(true)
    }
}

/// A mark and small print beside it.
struct SettingsSmallLabel: View {
    let text: String
    let systemImage: String

    init(_ text: String, systemImage: String) {
        self.text = text
        self.systemImage = systemImage
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: systemImage).font(.settingsSmall).accessibilityHidden(true)
            SettingsSmallText(text)
        }
    }
}

/// A row dropped outside its list never hears of the drop, so the end of a
/// drag is read from the mouse button instead.
enum SettingsDrag {
    static func whenReleased(_ done: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            repeat { try? await Task.sleep(for: .milliseconds(120)) } while NSEvent.pressedMouseButtons & 1 != 0
            done()
        }
    }
}
