// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Copyright (C) 2026 Sfera Guro

import AppKit
import SwiftUI

// Everything in Settings that holds a value: typed fields, menus, steppers
// and times. One capsule of one height, beside the buttons and the segments.

/// The capsule under a value, flat like the buttons. A field one types into
/// has a thin rim, lit while it is being typed in.
struct SettingsValueCapsule: View {
    var raised = false
    var active = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = scheme == .dark ? Color.white : Color.black
        Capsule(style: .circular)
            .fill(ink.opacity(raised ? 0.08 : 0.04))
            .overlay {
                if active || !raised {
                    Capsule(style: .circular)
                        .strokeBorder(active ? Color.settingsAccent.opacity(0.8) : ink.opacity(0.12), lineWidth: 1)
                }
            }
    }
}

// MARK: - A field

private struct SettingsFieldLook: ViewModifier {
    let width: CGFloat?
    let unit: String?
    @FocusState private var typing: Bool
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        HStack(spacing: 5) {
            content
                .textFieldStyle(.plain)
                .focused($typing)
            if let unit { Text(unit).foregroundStyle(.secondary).fixedSize() }
        }
        .font(.settingsText)
        .padding(.horizontal, 12)
        .frame(width: width, height: SettingsMetrics.control)
        .background(SettingsValueCapsule(active: typing))
        .contentShape(Capsule(style: .circular))
        .onTapGesture { typing = true }
        .opacity(isEnabled ? 1 : 0.45)
    }
}

extension View {
    /// A text field as our capsule, its unit inside at the right.
    func settingsField(width: CGFloat? = nil, unit: String? = nil) -> some View {
        modifier(SettingsFieldLook(width: width, unit: unit))
    }
}

// MARK: - A menu

private struct SettingsMenuLook: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.label.lineLimit(1)
            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.primary)
        .padding(.leading, 13)
        .padding(.trailing, 10)
        .frame(height: SettingsMetrics.control)
        .background(SettingsValueCapsule(raised: true))
        .contentShape(Capsule(style: .circular))
        .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
    }
}

extension View {
    /// A `Menu` as our capsule.
    func settingsMenu() -> some View {
        menuStyle(.button).buttonStyle(SettingsMenuLook()).menuIndicator(.hidden).fixedSize()
    }
}

/// A choice from a menu: our capsule with the chosen option in it. It takes
/// its options as `Picker` does, each a view with a `.tag`.
struct SettingsMenuPicker<Value: Hashable, Options: View>: View {
    let title: String
    /// The chosen option in words. Without it the capsule finds the option by its tag.
    let shown: String?
    @Binding var selection: Value
    let options: Options

    init(_ title: String, shown: String? = nil, selection: Binding<Value>, @ViewBuilder options: () -> Options) {
        self.title = title
        self.shown = shown
        _selection = selection
        self.options = options()
    }

    /// The rows of the open menu. They are toggles to SwiftUI, so the page's own
    /// switch style reached them and, with labels hidden, left every row blank.
    private var choices: some View {
        Picker(title, selection: $selection) { options }
            .pickerStyle(.inline)
            .labelsHidden()
            .toggleStyle(.automatic)
            .buttonStyle(.automatic)
    }

    var body: some View {
        if let shown {
            Menu {
                choices
            } label: {
                Text(shown)
            }
            .settingsMenu()
            .accessibilityLabel(title)
            .accessibilityValue(shown)
        } else if #available(macOS 15.0, *) {
            Menu {
                choices
            } label: {
                ForEach(subviews: options) { option in
                    if option.containerValues.tag(for: Value.self) == selection { option }
                }
            }
            .settingsMenu()
            .accessibilityLabel(title)
        } else {
            Picker(title, selection: $selection) { options }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
        }
    }
}

// MARK: - A stepper

/// Less and more around the value. Without a text it stands beside a field.
struct SettingsStepper<Value: Comparable & AdditiveArithmetic>: View {
    let title: String
    @Binding var value: Value
    let range: ClosedRange<Value>
    let step: Value
    var text: String?
    @Environment(\.isEnabled) private var isEnabled

    init(_ title: String, value: Binding<Value>, in range: ClosedRange<Value>, step: Value, text: String? = nil) {
        self.title = title
        _value = value
        self.range = range
        self.step = step
        self.text = text
    }

    var body: some View {
        HStack(spacing: 0) {
            button("minus", on: value > range.lowerBound) { value = max(range.lowerBound, value - step) }
            if let text {
                Text(text)
                    .font(.system(size: 13, weight: .medium))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .frame(minWidth: 48)
            } else {
                Rectangle().fill(.primary.opacity(0.12)).frame(width: 1, height: 14)
            }
            button("plus", on: value < range.upperBound) { value = min(range.upperBound, value + step) }
        }
        .frame(height: SettingsMetrics.control)
        .background(SettingsValueCapsule(raised: true))
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityValue(text ?? "\(value)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = min(range.upperBound, value + step)
            case .decrement: value = max(range.lowerBound, value - step)
            @unknown default: break
            }
        }
    }

    private func button(_ symbol: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(on ? .primary : .tertiary)
                .frame(width: 32, height: SettingsMetrics.control)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .disabled(!on)
    }
}

// MARK: - A time

/// Hours and minutes, typed or stepped with the arrow keys.
struct SettingsTimeField: View {
    let title: String
    @Binding var date: Date
    @Environment(\.isEnabled) private var isEnabled

    init(_ title: String, date: Binding<Date>) {
        self.title = title
        _date = date
    }

    var body: some View {
        BareTimePicker(date: $date)
            .fixedSize()
            .padding(.horizontal, 12)
            .frame(height: SettingsMetrics.control)
            .background(SettingsValueCapsule())
            .opacity(isEnabled ? 1 : 0.45)
            .accessibilityLabel(title)
    }
}

private struct BareTimePicker: NSViewRepresentable {
    @Binding var date: Date

    func makeNSView(context: Context) -> NSDatePicker {
        let picker = NSDatePicker()
        picker.datePickerStyle = .textField
        picker.datePickerElements = .hourMinute
        picker.isBordered = false
        picker.isBezeled = false
        picker.drawsBackground = false
        picker.focusRingType = .none
        picker.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        picker.target = context.coordinator
        picker.action = #selector(Coordinator.changed(_:))
        return picker
    }

    func updateNSView(_ picker: NSDatePicker, context: Context) {
        context.coordinator.date = $date
        picker.isEnabled = context.environment.isEnabled
        if picker.dateValue != date { picker.dateValue = date }
    }

    func makeCoordinator() -> Coordinator { Coordinator(date: $date) }

    final class Coordinator: NSObject {
        var date: Binding<Date>
        init(date: Binding<Date>) { self.date = date }
        @objc func changed(_ sender: NSDatePicker) { date.wrappedValue = sender.dateValue }
    }
}

// MARK: - A chip

/// A word one switches on or off, among others in a row.
struct SettingsChip: View {
    let title: String
    let on: Bool
    let action: () -> Void

    init(_ title: String, on: Bool, action: @escaping () -> Void) {
        self.title = title
        self.on = on
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(on ? .primary : .secondary)
                .fixedSize()
                .padding(.horizontal, 12)
                .frame(height: SettingsMetrics.control)
                .background(Capsule(style: .circular).fill(on ? Color.settingsAccent.opacity(0.14) : Color.secondary.opacity(0.06)))
                .overlay { Capsule(style: .circular).strokeBorder(on ? Color.settingsAccent.opacity(0.7) : .clear, lineWidth: 1) }
                .contentShape(Capsule(style: .circular))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
