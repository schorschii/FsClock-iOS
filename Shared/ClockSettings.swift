//
//  ClockSettings.swift
//  fsclock
//
//  Port of the SharedPreferences handling of FsClock-Android.
//  Keys are kept identical to the Android app.
//

import UIKit

struct ClockSettings: Equatable {

    // general
    var keepScreenOn = true
    var showBatteryInfo = true
    var showBatteryInfoWhenCharging = false
    var burnInPrevention = false
    var forceLandscape = false
    var darkMode = false
    var darkModeStart = 0 // minutes since midnight
    var darkModeEnd = 0   // minutes since midnight

    // analog clock
    var showAnalog = true
    var showSecondsAnalog = true
    var smoothHands = true
    var clockAnalogFace = 0
    var clockAnalogHours = 0
    var clockAnalogMinutes = 0
    var clockAnalogSeconds = 0
    var ownColorAnalogFace = false
    var ownColorAnalogHours = false
    var ownColorAnalogMinutes = false
    var ownColorAnalogSeconds = false
    var colorAnalogFace: UInt32 = 0xffffffff
    var colorAnalogHours: UInt32 = 0xffffffff
    var colorAnalogMinutes: UInt32 = 0xffffffff
    var colorAnalogSeconds: UInt32 = 0xffffffff

    // digital clock
    var showDigital = true
    var showSecondsDigital = true
    var format24hrs = true
    var fontDigitalClock = FontOptions.dseg7Classic
    var colorDigitalClock: UInt32 = 0xffffffff

    // date
    var showDate = true
    var dateFormat = ClockSettings.defaultDateFormat()
    var useHijri = false
    var fontDigitalDate = FontOptions.cairoRegular
    var colorDigitalDate: UInt32 = 0xffffffff

    // events
    var fontEvents = FontOptions.cairoRegular
    var colorEvents: UInt32 = 0xffffffff
    var events: [Event] = []

    // background
    var colorBack: UInt32 = 0xff000000
    var backStretch = false

    // state
    var openedSettings = false
    /// Cached result of the in-app purchase check (see Store.swift).
    var purchasedSettings = false

    /// Day of week followed by the localized numeric date with a 4-digit year,
    /// equivalent to FsClockView.getDefaultDateFormat() on Android.
    static func defaultDateFormat(locale: Locale = .current) -> String {
        let datePattern = DateFormatter.dateFormat(fromTemplate: "yyyyMMdd", options: 0, locale: locale) ?? "yyyy-MM-dd"
        return "EEEE, " + datePattern
    }

    /// Whether night mode is currently active (same window logic as FsClockView.refreshNightMode()).
    func isNightModeActive(at date: Date = Date()) -> Bool {
        guard darkMode else { return false }
        let comps = Calendar.current.dateComponents([.hour, .minute], from: date)
        let time = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        let start = darkModeStart, end = darkModeEnd
        return start == end
            || (start < end && start <= time && end >= time)
            || (start > end && (time < 12*60 || start <= time) && (time > 12*60 || end >= time))
    }

    // MARK: - Persistence

    /// App Group shared with the widget extension.
    static let appGroup = "group.systems.sieber.fsclock"

    static var defaults: UserDefaults {
        #if os(tvOS)
        // no widget on tvOS, so no App Group is needed
        return .standard
        #else
        return UserDefaults(suiteName: appGroup) ?? .standard
        #endif
    }

    static func load() -> ClockSettings {
        let d = defaults
        var s = ClockSettings()
        func bool(_ key: String, _ def: Bool) -> Bool { d.object(forKey: key) == nil ? def : d.bool(forKey: key) }
        func int(_ key: String, _ def: Int) -> Int { d.object(forKey: key) == nil ? def : d.integer(forKey: key) }
        func color(_ key: String, _ def: UInt32) -> UInt32 { d.object(forKey: key) == nil ? def : UInt32(truncatingIfNeeded: d.integer(forKey: key)) }

        s.keepScreenOn = bool("keep-screen-on", s.keepScreenOn)
        s.showBatteryInfo = bool("show-battery-info", s.showBatteryInfo)
        s.showBatteryInfoWhenCharging = bool("show-battery-info-when-charging", s.showBatteryInfoWhenCharging)
        s.burnInPrevention = bool("burn-in-prevention", s.burnInPrevention)
        s.forceLandscape = bool("force-landscape", s.forceLandscape)
        s.darkMode = bool("dark-mode", s.darkMode)
        s.darkModeStart = int("dark-mode-start", s.darkModeStart)
        s.darkModeEnd = int("dark-mode-end", s.darkModeEnd)

        s.showAnalog = bool("show-analog", s.showAnalog)
        s.showSecondsAnalog = bool("show-seconds-analog", s.showSecondsAnalog)
        s.smoothHands = bool("smooth-hands", s.smoothHands)
        s.clockAnalogFace = int("clock-analog-face", s.clockAnalogFace)
        s.clockAnalogHours = int("clock-analog-hours", s.clockAnalogHours)
        s.clockAnalogMinutes = int("clock-analog-minutes", s.clockAnalogMinutes)
        s.clockAnalogSeconds = int("clock-analog-seconds", s.clockAnalogSeconds)
        s.ownColorAnalogFace = bool("own-color-analog-clock-face", s.ownColorAnalogFace)
        s.ownColorAnalogHours = bool("own-color-analog-hours", s.ownColorAnalogHours)
        s.ownColorAnalogMinutes = bool("own-color-analog-minutes", s.ownColorAnalogMinutes)
        s.ownColorAnalogSeconds = bool("own-color-analog-seconds", s.ownColorAnalogSeconds)
        s.colorAnalogFace = color("color-analog-face", s.colorAnalogFace)
        s.colorAnalogHours = color("color-analog-hours", s.colorAnalogHours)
        s.colorAnalogMinutes = color("color-analog-minutes", s.colorAnalogMinutes)
        s.colorAnalogSeconds = color("color-analog-seconds", s.colorAnalogSeconds)

        s.showDigital = bool("show-digital", s.showDigital)
        s.showSecondsDigital = bool("show-seconds-digital", s.showSecondsDigital)
        s.format24hrs = bool("24hrs", s.format24hrs)
        s.fontDigitalClock = int("font-digital-clock", s.fontDigitalClock)
        s.colorDigitalClock = color("color-digital-clock", s.colorDigitalClock)

        s.showDate = bool("show-date", s.showDate)
        s.dateFormat = d.string(forKey: "date-format") ?? s.dateFormat
        s.useHijri = bool("use-hijri", s.useHijri)
        s.fontDigitalDate = int("font-digital-date", s.fontDigitalDate)
        s.colorDigitalDate = color("color-digital-date", s.colorDigitalDate)

        s.fontEvents = int("font-events", s.fontEvents)
        s.colorEvents = color("color-events", s.colorDigitalDate)
        if let json = d.string(forKey: "events"), let data = json.data(using: .utf8),
           let events = try? JSONDecoder().decode([Event].self, from: data) {
            s.events = events
        }

        s.colorBack = color("color-back", s.colorBack)
        s.backStretch = bool("back-stretch", s.backStretch)

        s.openedSettings = bool("opened-settings", s.openedSettings)
        s.purchasedSettings = bool("purchased-settings", s.purchasedSettings)
        return s
    }

    func save() {
        let d = ClockSettings.defaults
        d.set(keepScreenOn, forKey: "keep-screen-on")
        d.set(showBatteryInfo, forKey: "show-battery-info")
        d.set(showBatteryInfoWhenCharging, forKey: "show-battery-info-when-charging")
        d.set(burnInPrevention, forKey: "burn-in-prevention")
        d.set(forceLandscape, forKey: "force-landscape")
        d.set(darkMode, forKey: "dark-mode")
        d.set(darkModeStart, forKey: "dark-mode-start")
        d.set(darkModeEnd, forKey: "dark-mode-end")

        d.set(showAnalog, forKey: "show-analog")
        d.set(showSecondsAnalog, forKey: "show-seconds-analog")
        d.set(smoothHands, forKey: "smooth-hands")
        d.set(clockAnalogFace, forKey: "clock-analog-face")
        d.set(clockAnalogHours, forKey: "clock-analog-hours")
        d.set(clockAnalogMinutes, forKey: "clock-analog-minutes")
        d.set(clockAnalogSeconds, forKey: "clock-analog-seconds")
        d.set(ownColorAnalogFace, forKey: "own-color-analog-clock-face")
        d.set(ownColorAnalogHours, forKey: "own-color-analog-hours")
        d.set(ownColorAnalogMinutes, forKey: "own-color-analog-minutes")
        d.set(ownColorAnalogSeconds, forKey: "own-color-analog-seconds")
        d.set(Int(colorAnalogFace), forKey: "color-analog-face")
        d.set(Int(colorAnalogHours), forKey: "color-analog-hours")
        d.set(Int(colorAnalogMinutes), forKey: "color-analog-minutes")
        d.set(Int(colorAnalogSeconds), forKey: "color-analog-seconds")

        d.set(showDigital, forKey: "show-digital")
        d.set(showSecondsDigital, forKey: "show-seconds-digital")
        d.set(format24hrs, forKey: "24hrs")
        d.set(fontDigitalClock, forKey: "font-digital-clock")
        d.set(Int(colorDigitalClock), forKey: "color-digital-clock")

        d.set(showDate, forKey: "show-date")
        d.set(dateFormat, forKey: "date-format")
        d.set(useHijri, forKey: "use-hijri")
        d.set(fontDigitalDate, forKey: "font-digital-date")
        d.set(Int(colorDigitalDate), forKey: "color-digital-date")

        d.set(fontEvents, forKey: "font-events")
        d.set(Int(colorEvents), forKey: "color-events")
        if let data = try? JSONEncoder().encode(events) {
            d.set(String(data: data, encoding: .utf8), forKey: "events")
        }

        d.set(Int(colorBack), forKey: "color-back")
        d.set(backStretch, forKey: "back-stretch")

        d.set(openedSettings, forKey: "opened-settings")
    }

    static func markSettingsOpened() {
        defaults.set(true, forKey: "opened-settings")
    }

    static func setPurchasedSettings(_ purchased: Bool) {
        defaults.set(purchased, forKey: "purchased-settings")
    }
}

// MARK: - Event

/// A daily recurring reminder. Field names match the Gson serialization of the Android app.
struct Event: Codable, Equatable, Identifiable {
    var id = UUID()
    var triggerHour: Int
    var triggerMinute: Int
    var title: String
    var speakText: String
    var playAlarm: Bool
    var showOnScreen: Bool
    var hideAfter: Int // seconds; 0 = show until confirmed

    enum CodingKeys: String, CodingKey {
        case triggerHour, triggerMinute, title, speakText, playAlarm, showOnScreen, hideAfter
    }

    init(triggerHour: Int = 0, triggerMinute: Int = 0, title: String = "", speakText: String = "",
         playAlarm: Bool = false, showOnScreen: Bool = false, hideAfter: Int = 15) {
        self.triggerHour = triggerHour
        self.triggerMinute = triggerMinute
        self.title = title
        self.speakText = speakText
        self.playAlarm = playAlarm
        self.showOnScreen = showOnScreen
        self.hideAfter = hideAfter
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        triggerHour = try c.decodeIfPresent(Int.self, forKey: .triggerHour) ?? 0
        triggerMinute = try c.decodeIfPresent(Int.self, forKey: .triggerMinute) ?? 0
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        speakText = try c.decodeIfPresent(String.self, forKey: .speakText) ?? ""
        playAlarm = try c.decodeIfPresent(Bool.self, forKey: .playAlarm) ?? false
        showOnScreen = try c.decodeIfPresent(Bool.self, forKey: .showOnScreen) ?? false
        hideAfter = try c.decodeIfPresent(Int.self, forKey: .hideAfter) ?? 15
    }

    var displayText: String {
        String(format: "%d:%02d %@", triggerHour, triggerMinute, title)
    }
}

// MARK: - Fonts

struct FontOption: Identifiable, Hashable {
    let id: Int
    let displayName: String
    let fileName: String
    let xCorr: CGFloat
}

enum FontOptions {
    static let dseg7Classic = 0
    static let dseg14Classic = 1
    static let cairoRegular = 2
    static let cairoLight = 3
    static let cairoBold = 4
    static let robotoThin = 5

    static let all: [FontOption] = [
        FontOption(id: dseg7Classic, displayName: "DSEG7 Classic", fileName: "dseg7classic_regular", xCorr: 0.05),
        FontOption(id: dseg14Classic, displayName: "DSEG14 Classic", fileName: "dseg14classic_regular", xCorr: 0.05),
        FontOption(id: cairoRegular, displayName: "Cairo Regular", fileName: "cairo_regular", xCorr: 0.05),
        FontOption(id: cairoLight, displayName: "Cairo Light", fileName: "cairo_light", xCorr: 0.05),
        FontOption(id: cairoBold, displayName: "Cairo Bold", fileName: "cairo_bold", xCorr: 0.05),
        FontOption(id: robotoThin, displayName: "Roboto Thin", fileName: "roboto_thin", xCorr: 0.06),
    ]

    static func option(id: Int) -> FontOption {
        all.first { $0.id == id } ?? all[0]
    }

    nonisolated(unsafe) private static var descriptorCache: [String: CTFontDescriptor] = [:]

    /// Loads a bundled TTF directly from its file (no Info.plist registration required).
    static func font(id: Int, size: CGFloat) -> UIFont {
        let opt = option(id: id)
        if descriptorCache[opt.fileName] == nil,
           let url = Bundle.main.url(forResource: opt.fileName, withExtension: "ttf"),
           let descs = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
           let desc = descs.first {
            descriptorCache[opt.fileName] = desc
        }
        guard let desc = descriptorCache[opt.fileName] else {
            return .systemFont(ofSize: size)
        }
        return CTFontCreateWithFontDescriptor(desc, size, nil) as UIFont
    }

    static func ctFont(id: Int, size: CGFloat) -> CTFont {
        font(id: id, size: size) as CTFont
    }
}

// MARK: - Clock graphics

struct GraphicItem: Identifiable, Hashable {
    let id: Int
    let imageName: String? // nil = custom image
    let title: String
    var demoNoTint = false
}

enum GraphicItems {
    static let customId = -1

    static let clockFaces: [GraphicItem] = [
        GraphicItem(id: 0, imageName: "analog_classic_bg", title: String(localized: "Classic")),
        GraphicItem(id: 1, imageName: "analog_number_bg", title: String(localized: "Numbers")),
        GraphicItem(id: 2, imageName: "analog_square_bg", title: String(localized: "Square")),
    ]
    static let hourHands: [GraphicItem] = [
        GraphicItem(id: 0, imageName: "analog_classic_h", title: String(localized: "Classic")),
        GraphicItem(id: 1, imageName: "analog_rounded_h", title: String(localized: "Rounded")),
        GraphicItem(id: 2, imageName: "analog_elegant_h", title: String(localized: "Elegant")),
        GraphicItem(id: 3, imageName: "analog_outlined_h", title: String(localized: "Outlined")),
        GraphicItem(id: 4, imageName: "analog_rustic_h", title: String(localized: "Rustic")),
    ]
    static let minuteHands: [GraphicItem] = [
        GraphicItem(id: 0, imageName: "analog_classic_m", title: String(localized: "Classic")),
        GraphicItem(id: 1, imageName: "analog_rounded_m", title: String(localized: "Rounded")),
        GraphicItem(id: 2, imageName: "analog_elegant_m", title: String(localized: "Elegant")),
        GraphicItem(id: 3, imageName: "analog_outlined_m", title: String(localized: "Outlined")),
        GraphicItem(id: 4, imageName: "analog_rustic_m", title: String(localized: "Rustic")),
    ]
    static let secondHands: [GraphicItem] = [
        GraphicItem(id: 0, imageName: "analog_classic_s", title: String(localized: "Classic"), demoNoTint: true),
        GraphicItem(id: 4, imageName: "analog_rustic_s", title: String(localized: "Rustic"), demoNoTint: true),
        GraphicItem(id: 5, imageName: "analog_dot_s", title: String(localized: "Dot"), demoNoTint: true),
    ]

    static func image(id: Int, in items: [GraphicItem]) -> UIImage? {
        let item = items.first { $0.id == id } ?? items[0]
        return item.imageName.flatMap { UIImage(named: $0) }
    }
}

// MARK: - Custom image storage

enum ImageSlot: String, CaseIterable {
    case clockFace = "clockface.png"
    case hoursHand = "hour.png"
    case minutesHand = "minute.png"
    case secondsHand = "second.png"
    case background = "bg.png"
}

enum ImageStorage {
    private static var directory: URL {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: ClockSettings.appGroup)
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private static func url(_ slot: ImageSlot) -> URL {
        directory.appendingPathComponent(slot.rawValue)
    }

    static func exists(_ slot: ImageSlot) -> Bool {
        FileManager.default.fileExists(atPath: url(slot).path)
    }

    static func load(_ slot: ImageSlot) -> UIImage? {
        UIImage(contentsOfFile: url(slot).path)
    }

    static func save(_ image: UIImage, to slot: ImageSlot) {
        // limit the size so that huge photos do not waste memory on every redraw
        let maxSide: CGFloat = slot == .background ? 2732 : 1000
        let scaled = image.scaledDown(maxPixelSide: maxSide)
        try? scaled.pngData()?.write(to: url(slot), options: .atomic)
    }

    static func remove(_ slot: ImageSlot) {
        try? FileManager.default.removeItem(at: url(slot))
    }
}

extension UIImage {
    func scaledDown(maxPixelSide: CGFloat) -> UIImage {
        let pixelW = size.width * scale, pixelH = size.height * scale
        let longest = max(pixelW, pixelH)
        let factor = longest > maxPixelSide ? maxPixelSide / longest : 1
        let target = CGSize(width: (pixelW * factor).rounded(), height: (pixelH * factor).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}

// MARK: - Colors

extension UIColor {
    convenience init(argb: UInt32) {
        self.init(red: CGFloat((argb >> 16) & 0xff) / 255,
                  green: CGFloat((argb >> 8) & 0xff) / 255,
                  blue: CGFloat(argb & 0xff) / 255,
                  alpha: 1)
    }

    var argb: UInt32 {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        // convert to sRGB first so that colors from wide-gamut pickers are stored correctly
        let srgb = cgColor.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil)
            .map { UIColor(cgColor: $0) } ?? self
        srgb.getRed(&r, green: &g, blue: &b, alpha: &a)
        func c(_ v: CGFloat) -> UInt32 { UInt32((min(max(v, 0), 1) * 255).rounded()) }
        return 0xff000000 | (c(r) << 16) | (c(g) << 8) | c(b)
    }
}
