//
//  SettingsView.swift
//  fsclock
//
//  Port of BaseSettingsActivity.java. Changes are only persisted when tapping "Save".
//

import SwiftUI
import StoreKit
#if os(iOS)
import PhotosUI
import EventKit
import WidgetKit
#endif

/// A custom image selected in the settings, written to disk on save.
enum PendingImage {
    case set(UIImage)
}

enum BackgroundImageMode: Int, CaseIterable, Identifiable {
    case none, stretch, zoom
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .none: String(localized: "No Image")
        case .stretch: String(localized: "Custom Image (Stretch)")
        case .zoom: String(localized: "Custom Image (Zoom)")
        }
    }
}

struct SettingsView: View {

    var onSave: () -> Void
    var onCancel: () -> Void

    @State private var s: ClockSettings
    @State private var pendingImages: [ImageSlot: PendingImage] = [:]
    @State private var faceSelection = 0
    @State private var hoursSelection = 0
    @State private var minutesSelection = 0
    @State private var secondsSelection = 0
    @State private var backgroundMode = BackgroundImageMode.none
    @State private var showBackgroundPicker = false
    @State private var editingEvent: Event?
    @State private var isNewEvent = false
    @State private var calendarStatusText = ""
    @State private var showDateFormatHelp = false
    @State private var isRedeemingCode = false
    #if os(tvOS)
    @State private var lastVersionPress: Date?
    #endif
    @ObservedObject private var store = Store.shared

    init(onSave: @escaping () -> Void, onCancel: @escaping () -> Void) {
        self.onSave = onSave
        self.onCancel = onCancel
        let s = ClockSettings.load()
        func sel(_ slot: ImageSlot, _ id: Int) -> Int { ImageStorage.exists(slot) ? GraphicItems.customId : id }
        _s = State(initialValue: s)
        _faceSelection = State(initialValue: sel(.clockFace, s.clockAnalogFace))
        _hoursSelection = State(initialValue: sel(.hoursHand, s.clockAnalogHours))
        _minutesSelection = State(initialValue: sel(.minutesHand, s.clockAnalogMinutes))
        _secondsSelection = State(initialValue: sel(.secondsHand, s.clockAnalogSeconds))
        _backgroundMode = State(initialValue: ImageStorage.exists(.background) ? (s.backStretch ? .stretch : .zoom) : .none)
    }

    var body: some View {
        NavigationView {
            Form {
                #if os(tvOS)
                TVDialogButtons(confirmTitle: "Save", confirm: save, cancel: onCancel)
                #endif
                if !store.unlockedSettings {
                    purchaseSection
                }
                Group {
                    generalSection
                    analogSection
                    digitalSection
                    dateSection
                    eventsSection
                    backgroundSection
                }
                .disabled(!store.unlockedSettings)
                aboutSection
            }
            .task { await store.refresh() }
            .alert("Error", isPresented: Binding(
                get: { store.errorMessage != nil },
                set: { if !$0 { store.errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(store.errorMessage ?? "")
            }
            .navigationTitle("Settings")
            .inlineNavigationTitle()
            .dialogToolbar(confirmTitle: "Save", confirm: save, cancel: onCancel)
            .sheet(item: $editingEvent) { event in
                EventEditorView(event: event, isNew: isNewEvent) { result in
                    switch result {
                    case .save(let e):
                        if let i = s.events.firstIndex(where: { $0.id == e.id }) {
                            s.events[i] = e
                        } else {
                            s.events.append(e)
                        }
                    case .remove(let e):
                        s.events.removeAll { $0.id == e.id }
                    case .cancel:
                        break
                    }
                    editingEvent = nil
                }
            }
            .sheet(isPresented: $showDateFormatHelp) {
                DateFormatHelpView()
            }
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
    }

    // MARK: - Sections

    private var purchaseSection: some View {
        Section {
            Text("By unlocking the settings with the one-time in-app purchase, you also get access to the new clock faces and hands and support the further development of this app ♥")
                .font(.callout)
            Button {
                Task { await store.purchaseUnlockSettings() }
            } label: {
                HStack {
                    Label("Unlock Settings", systemImage: "lock.open.fill")
                    Spacer()
                    if store.isPurchasing {
                        ProgressView()
                    } else if let product = store.product {
                        Text(product.displayPrice).foregroundStyle(.secondary)
                    }
                }
            }
            .disabled(store.isPurchasing)
            Button("Restore Purchases") {
                Task { await store.restorePurchases() }
            }
        } header: {
            Text("Unlock Settings")
        }
    }

    private var generalSection: some View {
        Section("General") {
            Toggle("Keep Screen On", isOn: $s.keepScreenOn)
            #if os(iOS)
            Toggle("Show Battery Status When Discharging", isOn: $s.showBatteryInfo)
            Toggle("Show Battery Status When Charging", isOn: $s.showBatteryInfoWhenCharging)
            #endif
            Toggle("Burn-in prevention (for OLED screens; moves content slightly)", isOn: $s.burnInPrevention)
            #if os(iOS)
            Toggle("Force landscape view", isOn: $s.forceLandscape)
            #endif
            Toggle("Night Mode (for dark rooms)", isOn: $s.darkMode)
            if s.darkMode {
                TimeSettingRow(title: "Start", minutes: $s.darkModeStart)
                TimeSettingRow(title: "End", minutes: $s.darkModeEnd)
            }
        }
    }

    private var analogSection: some View {
        Section {
            Toggle("Show Analog Clock", isOn: $s.showAnalog)
            Toggle("Show Seconds Hand (disable to save energy)", isOn: $s.showSecondsAnalog)
            Toggle("Use Smooth Clock Hands (disable to save energy)", isOn: $s.smoothHands)
            graphicLink("Clock Face", items: GraphicItems.clockFaces, slot: .clockFace, selection: $faceSelection)
            graphicLink("Hour Hand", items: GraphicItems.hourHands, slot: .hoursHand, selection: $hoursSelection)
            graphicLink("Minute Hand", items: GraphicItems.minuteHands, slot: .minutesHand, selection: $minutesSelection)
            graphicLink("Seconds Hand", items: GraphicItems.secondHands, slot: .secondsHand, selection: $secondsSelection)
            OptionalColorRow(title: "Clock Face Color", enabled: $s.ownColorAnalogFace, argb: $s.colorAnalogFace)
            OptionalColorRow(title: "Hour Hand Color", enabled: $s.ownColorAnalogHours, argb: $s.colorAnalogHours)
            OptionalColorRow(title: "Minute Hand Color", enabled: $s.ownColorAnalogMinutes, argb: $s.colorAnalogMinutes)
            OptionalColorRow(title: "Seconds Hand Color", enabled: $s.ownColorAnalogSeconds, argb: $s.colorAnalogSeconds)
            Button("Apply Clock Face Color To All Hands") {
                s.ownColorAnalogHours = s.ownColorAnalogFace
                s.ownColorAnalogMinutes = s.ownColorAnalogFace
                s.ownColorAnalogSeconds = s.ownColorAnalogFace
                s.colorAnalogHours = s.colorAnalogFace
                s.colorAnalogMinutes = s.colorAnalogFace
                s.colorAnalogSeconds = s.colorAnalogFace
            }
        } header: {
            Text("Analog Clock")
        }
    }

    private var digitalSection: some View {
        Section("Digital Clock") {
            Toggle("Show Digital Clock", isOn: $s.showDigital)
            Toggle("Show Seconds", isOn: $s.showSecondsDigital)
            Toggle("Use 24-Hours-Format", isOn: $s.format24hrs)
            fontPicker("Font", selection: $s.fontDigitalClock)
            ColorSettingRow(title: "Digital Clock Color", argb: $s.colorDigitalClock)
        }
    }

    private var dateSection: some View {
        Section {
            Toggle("Show Date", isOn: $s.showDate)
            #if os(iOS)
            HStack {
                TextField("Date Format", text: $s.dateFormat)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .font(.body.monospaced())
                Button {
                    showDateFormatHelp = true
                } label: {
                    Image(systemName: "questionmark.circle")
                }
                .buttonStyle(.borderless)
            }
            #else
            TextField("Date Format", text: $s.dateFormat)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            Button("Placeholders") {
                showDateFormatHelp = true
            }
            #endif
            Button("Reset default") {
                s.dateFormat = ClockSettings.defaultDateFormat()
            }
            Picker("Calendar System", selection: $s.useHijri) {
                Text("Gregorian Calendar").tag(false)
                Text("Hijri Calendar").tag(true)
            }
            fontPicker("Font", selection: $s.fontDigitalDate)
            ColorSettingRow(title: "Date Color", argb: $s.colorDigitalDate)
        } header: {
            Text("Date")
        } footer: {
            Text("Preview: \(datePreview)")
        }
    }

    private var eventsSection: some View {
        Section {
            fontPicker("Font", selection: $s.fontEvents)
            ColorSettingRow(title: "Event Color", argb: $s.colorEvents)
            #if os(iOS)
            Button("Allow System Calendar Access", action: requestCalendarAccess)
            if !calendarStatusText.isEmpty {
                Text(calendarStatusText).font(.footnote).foregroundStyle(.secondary)
            }
            #endif
            ForEach(s.events.sorted { ($0.triggerHour, $0.triggerMinute) < ($1.triggerHour, $1.triggerMinute) }) { e in
                Button {
                    isNewEvent = false
                    editingEvent = e
                } label: {
                    Text(e.displayText).foregroundStyle(.primary)
                }
            }
            Button {
                isNewEvent = true
                editingEvent = Event()
            } label: {
                Label("New Event", systemImage: "plus")
            }
        } header: {
            Text("Events")
        } footer: {
            #if os(iOS)
            Text("Define recurring reminders, voice prompts and notification tones. Upcoming appointments of the current day from the system calendar are displayed too.")
            #else
            Text("Define recurring reminders, voice prompts and notification tones.")
            #endif
        }
    }

    private var backgroundSection: some View {
        Section("Background") {
            ColorSettingRow(title: "Background Color", argb: $s.colorBack)
            #if os(iOS)
            Picker("Image", selection: $backgroundMode) {
                ForEach(BackgroundImageMode.allCases) { Text($0.title).tag($0) }
            }
            if backgroundMode != .none {
                Button {
                    showBackgroundPicker = true
                } label: {
                    HStack {
                        if hasBackgroundImage { Text("Change Image…") } else { Text("Choose Image…") }
                        Spacer()
                        if let img = backgroundPreview {
                            Image(uiImage: img).resizable().scaledToFill()
                                .frame(width: 44, height: 30).clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                    }
                }
                .sheet(isPresented: $showBackgroundPicker) {
                    ImagePicker { pendingImages[.background] = .set($0) }
                        .ignoresSafeArea()
                }
            }
            #endif
        }
    }

    private var aboutSection: some View {
        Section {
            #if os(iOS)
            Link("Fork Me on GitHub", destination: URL(string: "https://github.com/schorschii/FsClock-iOS")!)
            #else
            Text(verbatim: "github.com/schorschii/FsClock-iOS")
            #endif
            versionRow
        } header: {
            Text("About")
        } footer: {
            Text("This app is Open Source. If you want to improve the app or its translations, please check out the repository on Github.\n\nDSEG Font Copyright (c) 2017, keshikan (http://www.keshikan.net). Cairo Font Copyright (c) Mohamed Gaber. This Font Software is licensed under the SIL Open Font License, Version 1.1 (http://scripts.sil.org/OFL). Roboto Font Copyright (c) Christian Robertson. Licensed under the Apache License, Version 2.0.")
        }
    }

    // MARK: - Manual unlock

    /// Double tap (tvOS: double press) on the version opens the manual unlock (Android: long press on the unlock button).
    private var versionRow: some View {
        #if os(tvOS)
        Button {
            let now = Date()
            if let last = lastVersionPress, now.timeIntervalSince(last) < 0.6 {
                lastVersionPress = nil
                showUnlockCodeAlert()
            } else {
                lastVersionPress = now
            }
        } label: {
            versionLabel
        }
        #else
        versionLabel
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { showUnlockCodeAlert() }
        #endif
    }

    private var versionLabel: some View {
        HStack {
            Text("Version")
            Spacer()
            if isRedeemingCode {
                ProgressView()
            }
            Text(appVersion).foregroundColor(.secondary)
        }
    }

    private func showUnlockCodeAlert() {
        let alert = UIAlertController(title: String(localized: " "), message: nil, preferredStyle: .alert)
        alert.addTextField { textField in
            textField.autocorrectionType = .no
            textField.autocapitalizationType = .none
        }
        alert.addAction(UIAlertAction(title: String(localized: "Cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: String(localized: "OK"), style: .default) { [weak alert] _ in
            let code = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !code.isEmpty { redeemCode(code) }
        })
        UIApplication.shared.topViewController?.present(alert, animated: true)
    }

    private func redeemCode(_ code: String) {
        isRedeemingCode = true
        Task {
            do {
                try await store.redeemUnlockCode(code)
                showInfoAlert(title: String(localized: "Success"), message: String(localized: "Settings are now unlocked."))
            } catch {
                showInfoAlert(title: String(localized: "Failed"), message: error.localizedDescription)
            }
            isRedeemingCode = false
        }
    }

    private func showInfoAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: String(localized: "OK"), style: .default))
        UIApplication.shared.topViewController?.present(alert, animated: true)
    }

    // MARK: - Helpers

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "?"
        let b = info?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }

    private var datePreview: String {
        let f = DateFormatter()
        f.locale = .current
        f.calendar = s.useHijri ? Calendar(identifier: .islamicUmmAlQura) : Calendar(identifier: .gregorian)
        f.dateFormat = s.dateFormat
        let text = f.string(from: Date())
        return text.isEmpty ? "---" : text
    }

    private var hasBackgroundImage: Bool {
        pendingImages[.background] != nil || ImageStorage.exists(.background)
    }

    private var backgroundPreview: UIImage? {
        if case .set(let img) = pendingImages[.background] { return img }
        return ImageStorage.load(.background)
    }

    private func fontPicker(_ title: LocalizedStringKey, selection: Binding<Int>) -> some View {
        Picker(title, selection: selection) {
            ForEach(FontOptions.all) { Text($0.displayName).tag($0.id) }
        }
    }

    private func graphicLink(_ title: LocalizedStringKey, items: [GraphicItem], slot: ImageSlot, selection: Binding<Int>) -> some View {
        NavigationLink {
            GraphicSelectionView(title: title, items: items, slot: slot, selection: selection, pendingImages: $pendingImages)
        } label: {
            HStack {
                Text(title)
                Spacer()
                Text(selection.wrappedValue == GraphicItems.customId
                     ? String(localized: "Custom Image")
                     : items.first { $0.id == selection.wrappedValue }?.title ?? items[0].title)
            }
        }
    }

    #if os(iOS)
    private func requestCalendarAccess() {
        if EKEventStore.hasCalendarReadAccess {
            calendarStatusText = String(localized: "Access already granted")
        } else if EKEventStore.authorizationStatus(for: .event) != .notDetermined {
            calendarStatusText = String(localized: "You have previously denied calendar access. Please go to the iOS settings and manually grant calendar access for this app.")
            if let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
        } else {
            Task {
                let granted = await EKEventStore.requestCalendarReadAccess()
                calendarStatusText = granted ? String(localized: "Access granted") : String(localized: "Access denied")
            }
        }
    }
    #endif

    private func save() {
        s.clockAnalogFace = faceSelection
        s.clockAnalogHours = hoursSelection
        s.clockAnalogMinutes = minutesSelection
        s.clockAnalogSeconds = secondsSelection

        // analog images: built-in design selected -> remove custom image
        let analogSlots: [(ImageSlot, Int)] = [
            (.clockFace, faceSelection), (.hoursHand, hoursSelection),
            (.minutesHand, minutesSelection), (.secondsHand, secondsSelection),
        ]
        for (slot, selection) in analogSlots {
            if selection == GraphicItems.customId {
                if case .set(let img) = pendingImages[slot] { ImageStorage.save(img, to: slot) }
            } else {
                ImageStorage.remove(slot)
            }
        }

        // background image
        if backgroundMode == .none {
            ImageStorage.remove(.background)
        } else if case .set(let img) = pendingImages[.background] {
            ImageStorage.save(img, to: .background)
        }
        s.backStretch = backgroundMode == .stretch

        s.openedSettings = true
        s.save()
        #if os(iOS)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
        onSave()
    }
}

#if os(iOS)
/// Photo library picker (PHPickerViewController, available since iOS 14).
struct ImagePicker: UIViewControllerRepresentable {
    let completion: (UIImage) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 1
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(completion: completion) }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let completion: (UIImage) -> Void
        init(completion: @escaping (UIImage) -> Void) { self.completion = completion }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard let provider = results.first?.itemProvider, provider.canLoadObject(ofClass: UIImage.self) else { return }
            let completion = self.completion
            provider.loadObject(ofClass: UIImage.self) { object, _ in
                guard let image = object as? UIImage else { return }
                DispatchQueue.main.async { completion(image) }
            }
        }
    }
}

#endif

// MARK: - Clock graphic selection

struct GraphicSelectionView: View {
    let title: LocalizedStringKey
    let items: [GraphicItem]
    let slot: ImageSlot
    @Binding var selection: Int
    @Binding var pendingImages: [ImageSlot: PendingImage]
    @State private var showPicker = false
    @Environment(\.dismiss) private var dismiss

    private var customImage: UIImage? {
        if case .set(let img) = pendingImages[slot] { return img }
        return ImageStorage.load(slot)
    }

    var body: some View {
        List {
            Section {
                ForEach(items) { item in
                    Button {
                        selection = item.id
                        dismiss()
                    } label: {
                        row(image: item.imageName.flatMap { UIImage(named: $0) }, title: item.title,
                            selected: selection == item.id)
                    }
                }
            }
            #if os(iOS)
            Section {
                Button {
                    showPicker = true
                } label: {
                    row(image: customImage, title: customImage == nil ? String(localized: "Custom Image…") : String(localized: "Custom Image"),
                        selected: selection == GraphicItems.customId)
                }
                .sheet(isPresented: $showPicker) {
                    ImagePicker { img in
                        pendingImages[slot] = .set(img)
                        selection = GraphicItems.customId
                    }
                    .ignoresSafeArea()
                }
            } footer: {
                Text("Custom images should be square (same width and height) and width and height should not be larger than 1000px. The background should be transparent and the clock hands should be centered and pointing upwards.")
            }
            #endif
        }
        .navigationTitle(title)
    }

    #if os(tvOS)
    private static let thumbnailSize: CGFloat = 120
    #else
    private static let thumbnailSize: CGFloat = 64
    #endif

    private func row(image: UIImage?, title: String, selected: Bool) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 8).fill(Color.black)
                if let image {
                    Image(uiImage: image).resizable().scaledToFit().padding(2)
                }
            }
            .frame(width: Self.thumbnailSize, height: Self.thumbnailSize)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.gray.opacity(0.4)))
            Text(title).foregroundStyle(.primary)
            Spacer()
            if selected {
                Image(systemName: "checkmark").foregroundStyle(.tint)
            }
        }
    }
}

// MARK: - Event editor

enum EventEditorResult {
    case save(Event)
    case remove(Event)
    case cancel
}

struct EventEditorView: View {
    @State var event: Event
    let isNew: Bool
    let completion: (EventEditorResult) -> Void

    init(event: Event, isNew: Bool, completion: @escaping (EventEditorResult) -> Void) {
        _event = State(initialValue: event)
        self.isNew = isNew
        self.completion = completion
    }

    private var timeMinutes: Binding<Int> {
        Binding(
            get: { event.triggerHour * 60 + event.triggerMinute },
            set: {
                event.triggerHour = $0 / 60
                event.triggerMinute = $0 % 60
            }
        )
    }

    var body: some View {
        NavigationView {
            Form {
                #if os(tvOS)
                TVDialogButtons(confirmTitle: "OK", confirm: { completion(.save(event)) }, cancel: { completion(.cancel) })
                #endif
                Section {
                    TimeSettingRow(title: "Time", minutes: timeMinutes)
                    TextField("Title", text: $event.title)
                    TextField("Speak Text", text: $event.speakText)
                }
                Section {
                    Toggle("Play Alarm Sound", isOn: $event.playAlarm)
                    Toggle("Show On Screen", isOn: $event.showOnScreen)
                    Toggle("Show Until Confirmed", isOn: Binding(
                        get: { event.hideAfter == 0 },
                        set: { event.hideAfter = $0 ? 0 : 15 }
                    ))
                }
                if !isNew {
                    Section {
                        Button("Remove", role: .destructive) { completion(.remove(event)) }
                    }
                }
            }
            .navigationTitle(isNew ? "New Event" : "Edit Event")
            .inlineNavigationTitle()
            .dialogToolbar(confirmTitle: "OK", confirm: { completion(.save(event)) }, cancel: { completion(.cancel) })
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
    }
}

// MARK: - Date format help

struct DateFormatHelpView: View {
    @Environment(\.dismiss) private var dismiss

    private let help = String(localized: "date-format-help", defaultValue: """
    G - Era designator (AD)
    yyyy or yy - Year (2024 or 24)
    MM or MMM or MMMM - Month (12 or Dec or December)
    ww - Week in year (27)
    W - Week in month (2)
    DDD - Day in year (189)
    d or dd - Day in month (1 or 01)
    F - Day of week in month (2)
    EEEE or E - Week day name (Monday or Mon)
    e - Local day number of week (1-7)
    a - AM/PM marker
    HH - Hour in day (0-23)
    hh - Hour in AM/PM (1-12)
    mm - Minute in hour
    ss - Second in minute
    zzzz or z - Time zone name (Pacific Standard Time or PST)
    Z - RFC 822 time zone (-0800)
    XXX or X - ISO 8601 time zone (-08:00 or -08)

    Custom text can be added in single quotes, e.g. 'your text'.
    """)

    var body: some View {
        NavigationView {
            ScrollView {
                Text(help)
                    .font(.footnote.monospaced())
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    #if os(tvOS)
                    .focusable() // allows scrolling with the remote
                    #endif
            }
            .navigationTitle("Placeholders")
            .inlineNavigationTitle()
            .doneToolbar { dismiss() }
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
    }
}

// MARK: - Presenting UIKit alerts from SwiftUI

extension UIApplication {
    /// The view controller currently on top (e.g. the settings sheet).
    var topViewController: UIViewController? {
        let scenes = connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var vc = scene?.windows.first { $0.isKeyWindow }?.rootViewController ?? scene?.windows.first?.rootViewController
        while let presented = vc?.presentedViewController {
            vc = presented
        }
        return vc
    }
}
