//
//  ClockView.swift
//  fsclock
//
//  Port of FsClockView.java: analog clock, digital clock, date, events and status bar.
//

import UIKit
#if os(iOS)
import EventKit
#endif

final class ClockView: UIView {

    static let burnInPreventionDeviation: CGFloat = 18
    static let burnInPreventionChange: TimeInterval = 100
    private static let eventWindowMinutes = 60
    #if os(tvOS)
    private static let eventsFontSize: CGFloat = 45
    #else
    private static let eventsFontSize: CGFloat = 25
    #endif

    // MARK: callbacks
    /// Called when an internal event is due.
    var onEventTriggered: ((Event) -> Void)?
    /// Called whenever night mode becomes active / inactive.
    var onNightModeChanged: ((Bool) -> Void)?

    // MARK: views
    private let backgroundImageView = UIImageView()
    private let mainView = UIView()
    private let eventsLabel = UILabel()
    private let analogContainer = UIView()
    private let faceView = UIImageView()
    private let hoursHand = UIImageView()
    private let minutesHand = UIImageView()
    private let secondsHand = UIImageView()
    private let digitalClock = DigitalClockView()
    private let dateView = DateView()
    private let bottomBar = UIStackView()
    private let batteryView = UIStackView()
    private let batteryImage = UIImageView()
    private let batteryLabel = UILabel()
    private let dimView = UIView()

    // MARK: state
    private(set) var settings = ClockSettings()
    private var highRefreshRate = false
    private var clockTimer: Timer?
    private var slowTimer: Timer?
    private var burnInTimer: Timer?
    private var burnInOffset = CGPoint.zero
    private var lastTriggeredMinute: Int?
    private var nightModeActive: Bool?
    #if os(iOS)
    private let eventStore = EKEventStore()
    #endif

    private lazy var timeFormatter = makeFormatter("HH:mm")
    private lazy var secondsFormatter = makeFormatter("ss")
    private lazy var eventTimeFormatter = makeFormatter("HH:mm")
    private let dateFormatter = DateFormatter()

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func makeFormatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = format
        return f
    }

    private func commonInit() {
        backgroundColor = .black
        clipsToBounds = true

        backgroundImageView.clipsToBounds = true
        addSubview(backgroundImageView)

        addSubview(mainView)

        eventsLabel.textAlignment = .center
        eventsLabel.numberOfLines = 0
        eventsLabel.adjustsFontSizeToFitWidth = true
        eventsLabel.minimumScaleFactor = 0.5
        mainView.addSubview(eventsLabel)

        mainView.addSubview(analogContainer)
        for v in [faceView, hoursHand, minutesHand, secondsHand] {
            v.contentMode = .scaleToFill
            analogContainer.addSubview(v)
        }

        mainView.addSubview(digitalClock)
        mainView.addSubview(dateView)

        batteryImage.contentMode = .scaleAspectFit
        batteryImage.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 18)
        batteryLabel.font = .systemFont(ofSize: 20)
        batteryView.axis = .horizontal
        batteryView.spacing = 4
        batteryView.alignment = .center
        batteryView.addArrangedSubview(batteryImage)
        batteryView.addArrangedSubview(batteryLabel)
        batteryView.isHidden = true

        bottomBar.axis = .horizontal
        bottomBar.spacing = 12
        bottomBar.alignment = .center
        bottomBar.addArrangedSubview(batteryView)
        addSubview(bottomBar)

        dimView.backgroundColor = .black
        dimView.alpha = 0
        dimView.isUserInteractionEnabled = false
        addSubview(dimView)

        loadSettings()
        updateClock()
    }

    // MARK: - Lifecycle

    func resume() {
        loadSettings()
        startTimers()
        updateClock()
        updateEventView()
    }

    func pause() {
        clockTimer?.invalidate()
        slowTimer?.invalidate()
        burnInTimer?.invalidate()
        clockTimer = nil
        slowTimer = nil
        burnInTimer = nil
    }

    private func startTimers() {
        pause()

        let interval: TimeInterval = highRefreshRate ? 0.1 : 1.0
        // start at the next full second so that the displayed second changes in time
        let now = Date()
        let firstFire = highRefreshRate ? now : Date(timeIntervalSinceReferenceDate: ceil(now.timeIntervalSinceReferenceDate) + 0.01)
        let clock = Timer(fireAt: firstFire, interval: interval, target: self, selector: #selector(clockTick), userInfo: nil, repeats: true)
        clock.tolerance = interval * 0.1
        RunLoop.main.add(clock, forMode: .common)
        clockTimer = clock

        let slow = Timer(timeInterval: 1, target: self, selector: #selector(slowTick), userInfo: nil, repeats: true)
        slow.tolerance = 0.1
        RunLoop.main.add(slow, forMode: .common)
        slowTimer = slow

        let burnIn = Timer(fireAt: Date().addingTimeInterval(1), interval: Self.burnInPreventionChange,
                           target: self, selector: #selector(burnInTick), userInfo: nil, repeats: true)
        RunLoop.main.add(burnIn, forMode: .common)
        burnInTimer = burnIn
    }

    @objc private func clockTick() {
        updateClock()
    }

    private var slowTickCounter = 0
    @objc private func slowTick() {
        checkEvents()
        refreshNightMode()
        slowTickCounter += 1
        if slowTickCounter % 10 == 0 {
            updateEventView()
        }
    }

    @objc private func burnInTick() {
        let target: CGPoint
        if settings.burnInPrevention {
            let d = Self.burnInPreventionDeviation
            target = CGPoint(x: CGFloat.random(in: -d..<d).rounded(), y: CGFloat.random(in: -d..<d).rounded())
        } else {
            // reset position after setting changed
            target = .zero
        }
        guard target != burnInOffset else { return }
        burnInOffset = target
        UIView.animate(withDuration: 1) {
            self.mainView.transform = CGAffineTransform(translationX: target.x, y: target.y)
            self.bottomBar.transform = CGAffineTransform(translationX: target.x, y: 0)
        }
    }

    // MARK: - Settings

    func loadSettings() {
        settings = ClockSettings.load()
        let s = settings

        nightModeActive = nil
        refreshNightMode()

        timeFormatter.dateFormat = s.format24hrs ? "HH:mm" : "h:mm"
        eventTimeFormatter.dateFormat = s.format24hrs ? "HH:mm" : "h:mm"

        dateFormatter.locale = .current
        dateFormatter.calendar = s.useHijri ? Calendar(identifier: .islamicUmmAlQura) : Calendar(identifier: .gregorian)
        dateFormatter.dateFormat = s.dateFormat

        analogContainer.isHidden = !s.showAnalog
        digitalClock.isHidden = !s.showDigital
        dateView.isHidden = !s.showDate
        digitalClock.alignBottom = s.showDate
        secondsHand.isHidden = !s.showSecondsAnalog
        digitalClock.showSec = s.showSecondsDigital
        highRefreshRate = s.smoothHands && s.showSecondsAnalog

        // fonts
        digitalClock.setFont(id: s.fontDigitalClock)
        dateView.setFont(id: s.fontDigitalDate)
        eventsLabel.font = FontOptions.font(id: s.fontEvents, size: Self.eventsFontSize)

        // colors
        let colorEvents = UIColor(argb: s.colorEvents)
        digitalClock.color = UIColor(argb: s.colorDigitalClock)
        dateView.color = UIColor(argb: s.colorDigitalDate)
        eventsLabel.textColor = colorEvents
        batteryLabel.textColor = colorEvents
        batteryImage.tintColor = colorEvents

        // background
        backgroundColor = UIColor(argb: s.colorBack)
        backgroundImageView.image = ImageStorage.load(.background)
        backgroundImageView.contentMode = s.backStretch ? .scaleToFill : .scaleAspectFill

        // analog clock images (custom image > built-in design)
        func apply(_ view: UIImageView, slot: ImageSlot, id: Int, items: [GraphicItem], ownColor: Bool, color: UInt32) {
            let img = ImageStorage.load(slot) ?? GraphicItems.image(id: id, in: items)
            if ownColor {
                view.image = img?.withRenderingMode(.alwaysTemplate)
                view.tintColor = UIColor(argb: color)
            } else {
                view.image = img?.withRenderingMode(.alwaysOriginal)
            }
        }
        apply(faceView, slot: .clockFace, id: s.clockAnalogFace, items: GraphicItems.clockFaces,
              ownColor: s.ownColorAnalogFace, color: s.colorAnalogFace)
        apply(hoursHand, slot: .hoursHand, id: s.clockAnalogHours, items: GraphicItems.hourHands,
              ownColor: s.ownColorAnalogHours, color: s.colorAnalogHours)
        apply(minutesHand, slot: .minutesHand, id: s.clockAnalogMinutes, items: GraphicItems.minuteHands,
              ownColor: s.ownColorAnalogMinutes, color: s.colorAnalogMinutes)
        apply(secondsHand, slot: .secondsHand, id: s.clockAnalogSeconds, items: GraphicItems.secondHands,
              ownColor: s.ownColorAnalogSeconds, color: s.colorAnalogSeconds)

        updateClock()
        updateEventView()
        setNeedsLayout()
    }

    // MARK: - Clock

    private func updateClock() {
        let now = Date()

        if settings.showDate {
            dateView.setText(dateFormatter.string(from: now))
        }

        if settings.showDigital {
            digitalClock.setText(timeFormatter.string(from: now), secondsFormatter.string(from: now))
        }

        if settings.showAnalog {
            let c = Calendar.current.dateComponents([.hour, .minute, .second, .nanosecond], from: now)
            let hour = CGFloat((c.hour ?? 0) % 12)
            let minute = CGFloat(c.minute ?? 0)
            let second = CGFloat(c.second ?? 0)
            let millis = CGFloat((c.nanosecond ?? 0) / 1_000_000)
            let hrsRotation = (hour + minute / 60) * 360 / 12
            let minRotation: CGFloat
            let secRotation: CGFloat
            if settings.smoothHands {
                secRotation = (second + millis / 1000) * 360 / 60
                minRotation = (minute + second / 60) * 360 / 60
            } else {
                secRotation = second * 360 / 60
                minRotation = minute * 360 / 60
            }
            hoursHand.transform = CGAffineTransform(rotationAngle: hrsRotation * .pi / 180)
            minutesHand.transform = CGAffineTransform(rotationAngle: minRotation * .pi / 180)
            secondsHand.transform = CGAffineTransform(rotationAngle: secRotation * .pi / 180)
        }
    }

    // MARK: - Night mode

    private func refreshNightMode() {
        let active = settings.isNightModeActive()
        guard active != nightModeActive else { return }
        nightModeActive = active
        // dim the colors of all UI elements (Android multiplies with 0x40 = 25% brightness)
        dimView.alpha = active ? 0.75 : 0
        onNightModeChanged?(active)
    }

    // MARK: - Events

    private func checkEvents() {
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let hour = c.hour ?? 0, minute = c.minute ?? 0
        let minuteKey = hour * 60 + minute
        // trigger each event once in its minute (robust against timer drift)
        guard lastTriggeredMinute != minuteKey else { return }
        let due = settings.events.filter { $0.triggerHour == hour && $0.triggerMinute == minute }
        lastTriggeredMinute = minuteKey
        for e in due {
            onEventTriggered?(e)
        }
    }

    func updateEventView() {
        eventsLabel.isHidden = true
        eventsLabel.text = nil
        defer { setNeedsLayout() }

        // 1. check app internal events
        let now = Date()
        let c = Calendar.current.dateComponents([.hour, .minute], from: now)
        let nowMinutes = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        var lastDiff = Self.eventWindowMinutes
        var found: Event?
        for e in settings.events where e.showOnScreen {
            let diff = (e.triggerHour * 60 + e.triggerMinute) - nowMinutes
            // if multiple events are in the current time window: show nearest event
            if diff > 0 && diff < Self.eventWindowMinutes && diff < lastDiff {
                lastDiff = diff
                found = e
            }
        }
        if let found {
            eventsLabel.text = found.displayText
            eventsLabel.isHidden = false
            return
        }

        // 2. check system calendar events (until midnight)
        #if os(iOS)
        guard EKEventStore.hasCalendarReadAccess else { return }
        let midnight = Calendar.current.startOfDay(for: now.addingTimeInterval(86400))
        let predicate = eventStore.predicateForEvents(withStart: now, end: midnight, calendars: nil)
        let next = eventStore.events(matching: predicate)
            .filter { !$0.isAllDay && $0.startDate >= now && $0.startDate <= midnight }
            .min { $0.startDate < $1.startDate }
        if let next {
            eventsLabel.text = eventTimeFormatter.string(from: next.startDate) + " " + (next.title ?? "")
            eventsLabel.isHidden = false
        }
        #endif
    }

    // MARK: - Battery

    func updateBattery(charging: Bool, level: Int) {
        let visible = level >= 0
            && ((!charging && settings.showBatteryInfo) || (charging && settings.showBatteryInfoWhenCharging))
        batteryView.isHidden = !visible
        guard visible else { return }
        batteryLabel.text = "\(level)%"
        // iOS 16 symbol names with fallbacks for older versions
        let symbol: (String, String)
        if charging {
            symbol = ("battery.100percent.bolt", "battery.100.bolt")
        } else if level < 10 {
            symbol = ("battery.0percent", "battery.0")
        } else if level < 40 {
            symbol = ("battery.25percent", "battery.25")
        } else if level < 65 {
            symbol = ("battery.50percent", "battery.25")
        } else if level < 90 {
            symbol = ("battery.75percent", "battery.100")
        } else {
            symbol = ("battery.100percent", "battery.100")
        }
        batteryImage.image = UIImage(systemName: symbol.0) ?? UIImage(systemName: symbol.1)
        setNeedsLayout()
    }

    // MARK: - Layout

    private static let marginMain: CGFloat = 50
    private static let marginClock: CGFloat = 20
    private static let divider: CGFloat = 35

    override func layoutSubviews() {
        super.layoutSubviews()

        backgroundImageView.frame = bounds
        dimView.frame = bounds

        let safe = safeAreaInsets
        let m = Self.marginMain
        let content = bounds.inset(by: UIEdgeInsets(top: max(m, safe.top), left: max(m, safe.left),
                                                    bottom: max(m, safe.bottom), right: max(m, safe.right)))
        // use bounds/center instead of frame because of the burn-in transform
        mainView.bounds = CGRect(origin: .zero, size: content.size)
        mainView.center = CGPoint(x: content.midX, y: content.midY)

        let landscape = bounds.width > bounds.height
        if landscape {
            layoutLandscape(size: content.size, contentOriginY: content.minY)
        } else {
            layoutPortrait(size: content.size)
        }

        // bottom status bar
        let barSize = bottomBar.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
        let barBottom = bounds.maxY - max(safe.bottom, 4) - (landscape ? 10 : 0)
        bottomBar.bounds = CGRect(origin: .zero, size: barSize)
        bottomBar.center = CGPoint(x: bounds.midX, y: barBottom - barSize.height / 2)

        updateClock()
    }

    private func layoutAnalog(_ frame: CGRect) {
        analogContainer.frame = frame
        let square = CGRect(origin: .zero, size: frame.size)
        for v in [faceView, hoursHand, minutesHand, secondsHand] {
            v.bounds = square
            v.center = CGPoint(x: square.midX, y: square.midY)
        }
    }

    /// Lays out digital clock and date stacked vertically within `frame`.
    private func layoutDigitalAndDate(_ frame: CGRect, digitalWeight: CGFloat, dateWeight: CGFloat, gap: CGFloat) {
        let showDigital = settings.showDigital, showDate = settings.showDate
        if showDigital && showDate {
            let avail = frame.height - gap
            let hDigital = avail * digitalWeight / (digitalWeight + dateWeight)
            digitalClock.frame = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: hDigital)
            dateView.frame = CGRect(x: frame.minX, y: frame.minY + hDigital + gap,
                                    width: frame.width, height: avail - hDigital)
        } else if showDigital {
            digitalClock.frame = frame
        } else if showDate {
            dateView.frame = frame
        }
    }

    private func layoutPortrait(size: CGSize) {
        let width = size.width
        let gap = Self.divider
        let showTexts = settings.showDigital || settings.showDate

        var eventsHeight: CGFloat = 0
        if !eventsLabel.isHidden {
            eventsHeight = ceil(eventsLabel.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height)
        }

        var gaps: CGFloat = 0
        var visibleCount = 0
        if !eventsLabel.isHidden { visibleCount += 1 }
        if settings.showAnalog { visibleCount += 1 }
        if showTexts { visibleCount += 1 }
        if visibleCount > 1 { gaps = gap * CGFloat(visibleCount - 1) }

        let availForClocks = max(0, size.height - eventsHeight - gaps)
        var analogSide: CGFloat = 0
        if settings.showAnalog {
            analogSide = max(0, width - 2 * Self.marginClock)
            // leave enough space for the digital clock and date
            analogSide = min(analogSide, showTexts ? availForClocks * 0.6 : availForClocks)
        }
        let textsHeight = showTexts ? max(0, availForClocks - analogSide) : 0

        // vertically center the whole stack (LinearLayout gravity="center")
        let total = eventsHeight + analogSide + textsHeight + gaps
        var y = max(0, (size.height - total) / 2)

        if !eventsLabel.isHidden {
            eventsLabel.frame = CGRect(x: 0, y: y, width: width, height: eventsHeight)
            y += eventsHeight + gap
        }
        if settings.showAnalog {
            layoutAnalog(CGRect(x: (width - analogSide) / 2, y: y, width: analogSide, height: analogSide))
            y += analogSide + gap
        }
        if showTexts {
            layoutDigitalAndDate(CGRect(x: 0, y: y, width: width, height: textsHeight),
                                 digitalWeight: 1, dateWeight: 1, gap: 0)
        }
    }

    private func layoutLandscape(size: CGSize, contentOriginY: CGFloat) {
        let gap = Self.divider
        let showTexts = settings.showDigital || settings.showDate

        // events are displayed at the top of the screen, outside of the clock row
        if !eventsLabel.isHidden {
            let top = max(safeAreaInsets.top, 0) + 15
            let h = ceil(eventsLabel.sizeThatFits(CGSize(width: size.width, height: .greatestFiniteMagnitude)).height)
            eventsLabel.frame = CGRect(x: 0, y: top - contentOriginY, width: size.width, height: h)
        }

        var analogWidth: CGFloat = 0
        var textsWidth: CGFloat = 0
        if settings.showAnalog && showTexts {
            let avail = size.width - gap
            analogWidth = avail / 3
            textsWidth = avail - analogWidth
        } else if settings.showAnalog {
            analogWidth = size.width
        } else if showTexts {
            textsWidth = size.width
        }

        if settings.showAnalog {
            let side = min(analogWidth, size.height)
            layoutAnalog(CGRect(x: (analogWidth - side) / 2, y: (size.height - side) / 2, width: side, height: side))
        }
        if showTexts {
            let x = settings.showAnalog ? analogWidth + gap : 0
            layoutDigitalAndDate(CGRect(x: x, y: 25, width: textsWidth, height: max(0, size.height - 50)),
                                 digitalWeight: 10, dateWeight: 8, gap: gap)
        }
    }
}

#if os(iOS)
extension EKEventStore {
    /// Whether events can be read (full access on iOS 17+, authorized before).
    static var hasCalendarReadAccess: Bool {
        let status = authorizationStatus(for: .event)
        if #available(iOS 17.0, *) {
            return status == .fullAccess
        } else {
            return status == .authorized
        }
    }

    static func requestCalendarReadAccess() async -> Bool {
        let store = EKEventStore()
        if #available(iOS 17.0, *) {
            return (try? await store.requestFullAccessToEvents()) ?? false
        } else {
            return (try? await store.requestAccess(to: .event)) ?? false
        }
    }
}
#endif
