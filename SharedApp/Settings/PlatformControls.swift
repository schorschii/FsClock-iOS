//
//  PlatformControls.swift
//  fsclock
//
//  Settings controls that differ between iOS and tvOS
//  (tvOS has no ColorPicker, no DatePicker and no navigation bar toolbar buttons).
//

import SwiftUI

// MARK: - Navigation / dialog buttons

extension View {
    @ViewBuilder
    func inlineNavigationTitle() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    /// Cancel + confirm buttons in the navigation bar on iOS.
    /// On tvOS the buttons are part of the form (`TVDialogButtons`) and the Menu button cancels.
    @ViewBuilder
    func dialogToolbar(confirmTitle: LocalizedStringKey, confirm: @escaping () -> Void, cancel: @escaping () -> Void) -> some View {
        #if os(iOS)
        self.toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", role: .cancel, action: cancel)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(confirmTitle, action: confirm)
            }
        }
        #else
        self.onExitCommand(perform: cancel)
        #endif
    }

    /// A single "OK" button that closes an informational screen.
    @ViewBuilder
    func doneToolbar(_ done: @escaping () -> Void) -> some View {
        #if os(iOS)
        self.toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("OK", action: done)
            }
        }
        #else
        self.onExitCommand(perform: done)
        #endif
    }
}

/// Confirm / cancel buttons as a form section (tvOS).
struct TVDialogButtons: View {
    let confirmTitle: LocalizedStringKey
    let confirm: () -> Void
    let cancel: () -> Void

    var body: some View {
        Section {
            Button(confirmTitle, action: confirm)
            Button("Cancel", role: .cancel, action: cancel)
        }
    }
}

// MARK: - Colors

struct ColorSettingRow: View {
    let title: LocalizedStringKey
    @Binding var argb: UInt32

    var body: some View {
        #if os(iOS)
        ColorPicker(title, selection: Binding(
            get: { Color(uiColor: UIColor(argb: argb)) },
            set: { argb = UIColor($0).argb }
        ), supportsOpacity: false)
        #else
        NavigationLink {
            TVColorList(title: title, argb: $argb)
        } label: {
            HStack {
                Text(title)
                Spacer()
                ColorSwatch(argb: argb)
            }
        }
        #endif
    }
}

/// A toggle for "use custom color" plus the color itself.
struct OptionalColorRow: View {
    let title: LocalizedStringKey
    @Binding var enabled: Bool
    @Binding var argb: UInt32

    var body: some View {
        #if os(iOS)
        HStack {
            Toggle(isOn: $enabled) { Text(title) }
            if enabled {
                ColorPicker("", selection: Binding(
                    get: { Color(uiColor: UIColor(argb: argb)) },
                    set: { argb = UIColor($0).argb }
                ), supportsOpacity: false)
                .labelsHidden()
                .padding(.leading, 8)
            }
        }
        #else
        Toggle(isOn: $enabled) { Text(title) }
        if enabled {
            ColorSettingRow(title: title, argb: $argb)
        }
        #endif
    }
}

struct ColorSwatch: View {
    let argb: UInt32

    var body: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(Color(uiColor: UIColor(argb: argb)))
            .frame(width: 48, height: 32)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray, lineWidth: 2))
    }
}

/// Color selection from a palette, for platforms without a system color picker.
struct TVColorList: View {
    let title: LocalizedStringKey
    @Binding var argb: UInt32
    @Environment(\.dismiss) private var dismiss

    static let palette: [UInt32] = [
        0xffffffff, 0xffc0c0c0, 0xff808080, 0xff404040, 0xff000000,
        0xfff44336, 0xffd6575e, 0xffe91e63, 0xff9c27b0, 0xff3f51b5,
        0xff2196f3, 0xff00bcd4, 0xff009688, 0xff4caf50, 0xffcddc39,
        0xffffeb3b, 0xffffc107, 0xffff9800, 0xff795548,
    ]

    private var colors: [UInt32] {
        // keep the current value selectable even if it is not part of the palette
        Self.palette.contains(argb) ? Self.palette : [argb] + Self.palette
    }

    var body: some View {
        List {
            ForEach(colors, id: \.self) { color in
                Button {
                    argb = color
                    dismiss()
                } label: {
                    HStack(spacing: 24) {
                        ColorSwatch(argb: color)
                        Text(verbatim: String(format: "#%06X", color & 0xffffff))
                        Spacer()
                        if color == argb {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        }
        .navigationTitle(title)
    }
}

// MARK: - Time of day

struct TimeSettingRow: View {
    let title: LocalizedStringKey
    /// minutes since midnight
    @Binding var minutes: Int

    var body: some View {
        #if os(iOS)
        DatePicker(title, selection: Binding(
            get: {
                Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
            },
            set: {
                let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
                minutes = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            }
        ), displayedComponents: .hourAndMinute)
        #else
        NavigationLink {
            TVTimeEditor(title: title, minutes: $minutes)
        } label: {
            HStack {
                Text(title)
                Spacer()
                Text(Self.format(minutes)).foregroundColor(.secondary)
            }
        }
        #endif
    }

    static func format(_ minutes: Int) -> String {
        let date = Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        return f.string(from: date)
    }
}

/// Hour and minute selection, for platforms without a DatePicker.
struct TVTimeEditor: View {
    let title: LocalizedStringKey
    @Binding var minutes: Int

    var body: some View {
        Form {
            Picker("Hour", selection: Binding(
                get: { minutes / 60 },
                set: { minutes = $0 * 60 + minutes % 60 }
            )) {
                ForEach(0..<24, id: \.self) { Text(verbatim: String(format: "%02d", $0)).tag($0) }
            }
            Picker("Minute", selection: Binding(
                get: { minutes % 60 },
                set: { minutes = (minutes / 60) * 60 + $0 }
            )) {
                ForEach(0..<60, id: \.self) { Text(verbatim: String(format: "%02d", $0)).tag($0) }
            }
        }
        .navigationTitle(title)
    }
}
