//
//  FsClockWidgets.swift
//  fsclockWidget
//
//  Port of FsClockWidgetDigitalProvider / FsClockWidgetAnalogProvider.
//  Appearance (fonts, colors, clock designs, custom images) is shared with the app via the App Group.
//

import WidgetKit
import SwiftUI

@main
struct FsClockWidgetBundle: WidgetBundle {
    var body: some Widget {
        DigitalClockWidget()
        AnalogClockWidget()
    }
}

// MARK: - Timeline

struct ClockEntry: TimelineEntry {
    let date: Date
    let settings: ClockSettings
}

struct ClockProvider: TimelineProvider {

    /// Number of one-minute entries per timeline (the widget reloads afterwards).
    private static let entryCount = 60

    func placeholder(in context: Context) -> ClockEntry {
        ClockEntry(date: Date(), settings: ClockSettings())
    }

    func getSnapshot(in context: Context, completion: @escaping (ClockEntry) -> Void) {
        completion(ClockEntry(date: Date(), settings: ClockSettings.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ClockEntry>) -> Void) {
        let settings = ClockSettings.load()
        let now = Date()
        let cal = Calendar.current
        let minuteStart = cal.dateInterval(of: .minute, for: now)?.start ?? now
        var entries = [ClockEntry(date: now, settings: settings)]
        for i in 1..<Self.entryCount {
            if let d = cal.date(byAdding: .minute, value: i, to: minuteStart) {
                entries.append(ClockEntry(date: d, settings: settings))
            }
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

// MARK: - Digital

struct DigitalClockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DigitalClockWidget", provider: ClockProvider()) { entry in
            DigitalClockWidgetView(entry: entry)
        }
        .configurationDisplayName("Digital Clock Widget")
        .description("Shows the time and date in the style of the fullscreen clock.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
        .contentMarginsDisabled()
    }
}

struct DigitalClockWidgetView: View {
    let entry: ClockEntry
    @Environment(\.widgetFamily) private var family

    private var s: ClockSettings { entry.settings }

    private var timeText: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = s.format24hrs ? "HH:mm" : "h:mm"
        return f.string(from: entry.date)
    }

    private var dateText: String {
        let f = DateFormatter()
        f.locale = .current
        f.calendar = s.useHijri ? Calendar(identifier: .islamicUmmAlQura) : Calendar(identifier: .gregorian)
        f.dateFormat = s.dateFormat
        let text = f.string(from: entry.date)
        return text.isEmpty ? "---" : text
    }

    var body: some View {
        VStack(spacing: family == .systemSmall ? 6 : 10) {
            Text(timeText)
                .font(Font(FontOptions.ctFont(id: s.fontDigitalClock, size: 200)))
                .foregroundStyle(Color(uiColor: UIColor(argb: s.colorDigitalClock)))
                .lineLimit(1)
                .minimumScaleFactor(0.05)
                .accentableIfAvailable()
            if s.showDate {
                Text(dateText)
                    .font(Font(FontOptions.ctFont(id: s.fontDigitalDate, size: 100)))
                    .foregroundStyle(Color(uiColor: UIColor(argb: s.colorDigitalDate)))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.05)
                    .frame(maxHeight: family == .systemSmall ? 30 : 50)
            }
        }
        .padding(family == .systemSmall ? 12 : 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .widgetBackground(Color(uiColor: UIColor(argb: s.colorBack)))
    }
}

// MARK: - Analog

struct AnalogClockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AnalogClockWidget", provider: ClockProvider()) { entry in
            AnalogClockWidgetView(entry: entry)
        }
        .configurationDisplayName("Analog Clock Widget")
        .description("Shows an analog clock with the clock face and hands chosen in the app.")
        .supportedFamilies([.systemSmall, .systemLarge, .systemExtraLarge])
        .contentMarginsDisabled()
    }
}

struct AnalogClockWidgetView: View {
    let entry: ClockEntry

    private var s: ClockSettings { entry.settings }

    /// Custom image from the app (scaled down to save widget memory) or built-in design.
    private func image(_ slot: ImageSlot, id: Int, items: [GraphicItem]) -> UIImage? {
        if let custom = ImageStorage.load(slot) {
            return custom.scaledDown(maxPixelSide: 600)
        }
        return GraphicItems.image(id: id, in: items)
    }

    @ViewBuilder
    private func layer(_ img: UIImage?, ownColor: Bool, color: UInt32, degrees: Double) -> some View {
        if let img {
            Group {
                if ownColor {
                    Image(uiImage: img)
                        .resizable()
                        .renderingMode(.template)
                        .fullColorAccentedIfAvailable()
                        .foregroundStyle(Color(uiColor: UIColor(argb: color)))
                } else {
                    Image(uiImage: img)
                        .resizable()
                        .renderingMode(.original)
                        .fullColorAccentedIfAvailable()
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .rotationEffect(.degrees(degrees))
        }
    }

    var body: some View {
        let c = Calendar.current.dateComponents([.hour, .minute], from: entry.date)
        let hour = Double((c.hour ?? 0) % 12), minute = Double(c.minute ?? 0)
        let hourDeg = (hour + minute / 60) * 360 / 12
        let minuteDeg = minute * 360 / 60

        ZStack {
            layer(image(.clockFace, id: s.clockAnalogFace, items: GraphicItems.clockFaces),
                  ownColor: s.ownColorAnalogFace, color: s.colorAnalogFace, degrees: 0)
            layer(image(.hoursHand, id: s.clockAnalogHours, items: GraphicItems.hourHands),
                  ownColor: s.ownColorAnalogHours, color: s.colorAnalogHours, degrees: hourDeg)
            layer(image(.minutesHand, id: s.clockAnalogMinutes, items: GraphicItems.minuteHands),
                  ownColor: s.ownColorAnalogMinutes, color: s.colorAnalogMinutes, degrees: minuteDeg)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .widgetBackground(Color(uiColor: UIColor(argb: s.colorBack)))
    }
}

// MARK: - Compatibility (iOS 15.6+)

extension View {
    /// containerBackground on iOS 17+, plain background before.
    @ViewBuilder
    func widgetBackground(_ color: Color) -> some View {
        if #available(iOS 17.0, *) {
            containerBackground(color, for: .widget)
        } else {
            background(color)
        }
    }

    @ViewBuilder
    func accentableIfAvailable() -> some View {
        if #available(iOS 16.0, *) {
            widgetAccentable()
        } else {
            self
        }
    }
}

extension Image {
    @ViewBuilder
    func fullColorAccentedIfAvailable() -> some View {
        if #available(iOS 18.0, *) {
            widgetAccentedRenderingMode(.fullColor)
        } else {
            self
        }
    }
}
