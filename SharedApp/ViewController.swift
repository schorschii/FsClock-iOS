//
//  ViewController.swift
//  fsclock
//
//  Port of FullscreenActivity.java: hosts the fullscreen clock and the settings button.
//  On tvOS the settings are opened with the Select or Play/Pause button of the remote
//  (Android TV: DPAD_CENTER / MENU).
//

import UIKit
import SwiftUI
import AVFoundation
#if os(iOS)
import AudioToolbox
#endif

class ViewController: UIViewController {

    private let clockView = ClockView()

    #if os(iOS)
    private let settingsButton = UIButton(type: .system)
    private var controlsVisible = false
    private var hideControlsWorkItem: DispatchWorkItem?
    private var savedBrightness: CGFloat?
    #else
    private static let tvHintShownKey = "tv-hint-shown"
    private var alarmPlayer: AVAudioPlayer?
    #endif

    private let speechSynthesizer = AVSpeechSynthesizer()
    private var alarmTimer: Timer?
    private var eventAlert: UIAlertController?
    private var eventAlertDismissWorkItem: DispatchWorkItem?

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        clockView.frame = view.bounds
        clockView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(clockView)
        clockView.onEventTriggered = { [weak self] e in self?.handleEvent(e) }

        #if os(iOS)
        clockView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(toggleControls)))
        clockView.onNightModeChanged = { [weak self] active in self?.applyNightModeBrightness(active) }
        setUpSettingsButton()

        UIDevice.current.isBatteryMonitoringEnabled = true
        NotificationCenter.default.addObserver(self, selector: #selector(updateBattery), name: UIDevice.batteryLevelDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(updateBattery), name: UIDevice.batteryStateDidChangeNotification, object: nil)
        #endif

        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(sceneDidActivate), name: UIScene.didActivateNotification, object: nil)
        nc.addObserver(self, selector: #selector(sceneWillDeactivate), name: UIScene.willDeactivateNotification, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        resumeClock()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        #if os(tvOS)
        showRemoteHintOnce()
        #endif
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        pauseClock()
    }

    @objc private func sceneDidActivate() {
        guard presentedViewController == nil || presentedViewController is UIAlertController else { return }
        resumeClock()
    }

    @objc private func sceneWillDeactivate() {
        pauseClock()
    }

    private func resumeClock() {
        clockView.resume()
        applyDisplaySettings()

        #if os(iOS)
        updateBattery()
        // show the settings button until the user found the settings once
        if clockView.settings.openedSettings || clockView.settings.purchasedSettings {
            setControlsVisible(false, animated: false)
        } else {
            setControlsVisible(true, animated: true)
            blinkSettingsButton()
        }
        #endif
    }

    private func pauseClock() {
        clockView.pause()
        UIApplication.shared.isIdleTimerDisabled = false
        #if os(iOS)
        restoreBrightness()
        #endif
    }

    private func applyDisplaySettings() {
        let s = clockView.settings
        // on tvOS this also prevents the system screensaver
        UIApplication.shared.isIdleTimerDisabled = s.keepScreenOn

        #if os(iOS)
        if #available(iOS 16.0, *) {
            setNeedsUpdateOfSupportedInterfaceOrientations()
            if s.forceLandscape, let scene = view.window?.windowScene {
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscape)) { _ in }
            }
        } else {
            if s.forceLandscape && !UIDevice.current.orientation.isLandscape {
                UIDevice.current.setValue(UIInterfaceOrientation.landscapeRight.rawValue, forKey: "orientation")
            }
            UIViewController.attemptRotationToDeviceOrientation()
        }
        #endif
    }

    // MARK: - Settings

    @objc private func openSettings() {
        guard presentedViewController == nil else { return }
        ClockSettings.markSettingsOpened()
        #if os(iOS)
        hideControlsWorkItem?.cancel()
        #endif
        let settingsView = SettingsView(
            onSave: { [weak self] in
                self?.dismiss(animated: true)
                self?.resumeClock()
            },
            onCancel: { [weak self] in
                self?.dismiss(animated: true)
                self?.resumeClock()
            }
        )
        let host = UIHostingController(rootView: settingsView)
        #if os(iOS)
        host.modalPresentationStyle = .pageSheet
        #endif
        host.isModalInPresentation = true // only leave via Save / Cancel (tvOS: Menu button = Cancel)
        pauseClock()
        present(host, animated: true)
    }

    // MARK: - Events

    private func handleEvent(_ e: Event) {
        if e.playAlarm {
            startAlarmSound()
        }
        let speakText = e.speakText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !speakText.isEmpty {
            speak(speakText)
        }
        let title = e.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty || e.playAlarm {
            showEventAlert(title: title.isEmpty ? e.displayText : title, message: speakText.isEmpty ? nil : speakText)
        }
        if e.hideAfter > 0 {
            let item = DispatchWorkItem { [weak self] in
                self?.stopAlarmSound()
                self?.eventAlert?.dismiss(animated: true)
                self?.eventAlert = nil
            }
            eventAlertDismissWorkItem?.cancel()
            eventAlertDismissWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(e.hideAfter), execute: item)
        }
    }

    private func showEventAlert(title: String, message: String?) {
        eventAlert?.dismiss(animated: false)
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: String(localized: "OK"), style: .default) { [weak self] _ in
            self?.stopAlarmSound()
            self?.eventAlert = nil
        })
        eventAlert = alert
        (presentedViewController ?? self).present(alert, animated: true)
    }

    private func startAlarmSound() {
        stopAlarmSound()
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.duckOthers])
        #if os(iOS)
        playAlarmTone()
        let timer = Timer(timeInterval: 2, target: self, selector: #selector(playAlarmTone), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        alarmTimer = timer
        #else
        // tvOS has no system alert sounds: play a generated beep pattern in a loop
        try? AVAudioSession.sharedInstance().setActive(true)
        alarmPlayer = try? AVAudioPlayer(data: AlarmTone.wavData())
        alarmPlayer?.numberOfLoops = -1
        alarmPlayer?.play()
        #endif
    }

    #if os(iOS)
    @objc private func playAlarmTone() {
        AudioServicesPlayAlertSound(SystemSoundID(1005))
    }
    #endif

    private func stopAlarmSound() {
        alarmTimer?.invalidate()
        alarmTimer = nil
        #if os(tvOS)
        alarmPlayer?.stop()
        alarmPlayer = nil
        #endif
    }

    private func speak(_ text: String) {
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        speechSynthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: AVSpeechSynthesisVoice.currentLanguageCode())
        speechSynthesizer.speak(utterance)
    }

    // MARK: - iOS: settings button, system UI, battery, brightness

    #if os(iOS)
    private func setUpSettingsButton() {
        // Android: floating action button top right
        var config = UIButton.Configuration.filled()
        config.image = UIImage(systemName: "gearshape.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 22))
        config.cornerStyle = .capsule
        config.baseBackgroundColor = .tintColor
        config.baseForegroundColor = .white
        config.contentInsets = NSDirectionalEdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16)
        settingsButton.configuration = config
        settingsButton.accessibilityLabel = String(localized: "Open Settings")
        settingsButton.addTarget(self, action: #selector(openSettings), for: .touchUpInside)
        settingsButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(settingsButton)
        NSLayoutConstraint.activate([
            settingsButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 22),
            settingsButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -22),
        ])
        settingsButton.alpha = 0
        settingsButton.isHidden = true
    }

    override var prefersStatusBarHidden: Bool { !controlsVisible }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        clockView.settings.forceLandscape ? .landscape : .all
    }

    @objc private func toggleControls() {
        setControlsVisible(!controlsVisible, animated: true)
    }

    private func setControlsVisible(_ visible: Bool, animated: Bool) {
        controlsVisible = visible
        hideControlsWorkItem?.cancel()
        if visible { settingsButton.isHidden = false }
        let changes = {
            self.settingsButton.alpha = visible ? 1 : 0
            self.setNeedsStatusBarAppearanceUpdate()
        }
        let completion: (Bool) -> Void = { _ in
            if !self.controlsVisible { self.settingsButton.isHidden = true }
        }
        if animated {
            UIView.animate(withDuration: 0.3, animations: changes, completion: completion)
        } else {
            changes()
            completion(true)
        }
        // automatically hide the controls again after a while
        if visible && clockView.settings.openedSettings {
            let item = DispatchWorkItem { [weak self] in self?.setControlsVisible(false, animated: true) }
            hideControlsWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: item)
        }
    }

    private func blinkSettingsButton() {
        let anim = CABasicAnimation(keyPath: "opacity")
        anim.fromValue = 1
        anim.toValue = 0.2
        anim.duration = 0.5
        anim.autoreverses = true
        anim.repeatCount = 4
        settingsButton.layer.add(anim, forKey: "blink")
    }

    @objc private func updateBattery() {
        let device = UIDevice.current
        let level = device.batteryLevel < 0 ? -1 : Int((device.batteryLevel * 100).rounded())
        let charging = device.batteryState == .charging || device.batteryState == .full
        clockView.updateBattery(charging: charging, level: level)
    }

    private var screen: UIScreen? { view.window?.windowScene?.screen }

    private func applyNightModeBrightness(_ active: Bool) {
        guard let screen else { return }
        if active {
            // set the display brightness to the lowest value and remember the user's value
            if savedBrightness == nil { savedBrightness = screen.brightness }
            screen.brightness = 0.1
        } else {
            restoreBrightness()
        }
    }

    private func restoreBrightness() {
        if let saved = savedBrightness, let screen {
            screen.brightness = saved
        }
        savedBrightness = nil
    }
    #endif

    // MARK: - tvOS: remote

    #if os(tvOS)
    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        // Select or Play/Pause opens the settings; Menu keeps its default behavior (leave the app)
        if presses.contains(where: { $0.type == .select || $0.type == .playPause }) {
            openSettings()
        } else {
            super.pressesEnded(presses, with: event)
        }
    }

    /// Shows how to open the settings on first start (Android: tv_settings_note).
    private func showRemoteHintOnce() {
        let defaults = ClockSettings.defaults
        guard !defaults.bool(forKey: Self.tvHintShownKey) else { return }
        defaults.set(true, forKey: Self.tvHintShownKey)

        let label = PaddedLabel()
        label.text = String(localized: "Hint: Press the Select or Play/Pause button on the remote to open the settings.")
        label.font = .systemFont(ofSize: 32, weight: .medium)
        label.textColor = .white
        label.backgroundColor = UIColor(white: 0.15, alpha: 0.9)
        label.layer.cornerRadius = 16
        label.clipsToBounds = true
        label.numberOfLines = 0
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -40),
            label.widthAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.widthAnchor, multiplier: 0.8),
        ])
        UIView.animate(withDuration: 0.5, delay: 6, options: []) {
            label.alpha = 0
        } completion: { _ in
            label.removeFromSuperview()
        }
    }
    #endif
}

#if os(tvOS)
private final class PaddedLabel: UILabel {
    private let insets = UIEdgeInsets(top: 20, left: 32, bottom: 20, right: 32)

    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.inset(by: insets))
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: size.width + insets.left + insets.right, height: size.height + insets.top + insets.bottom)
    }
}

/// Generates a short alarm beep pattern as WAV data (three beeps followed by a pause).
enum AlarmTone {
    static func wavData() -> Data {
        let sampleRate = 44100
        var samples: [Int16] = []
        func tone(_ seconds: Double, frequency: Double) {
            let count = Int(seconds * Double(sampleRate))
            for i in 0..<count {
                // short fade in/out to avoid clicks
                let fade = min(1, Double(min(i, count - i)) / 400)
                let v = sin(2 * .pi * frequency * Double(i) / Double(sampleRate)) * 0.6 * fade
                samples.append(Int16(v * Double(Int16.max)))
            }
        }
        func silence(_ seconds: Double) {
            samples.append(contentsOf: [Int16](repeating: 0, count: Int(seconds * Double(sampleRate))))
        }
        for _ in 0..<3 {
            tone(0.15, frequency: 1760)
            silence(0.1)
        }
        silence(0.8)

        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        let dataSize = samples.count * 2
        data.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36 + dataSize))
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8)); append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(UInt32(sampleRate)); append(UInt32(sampleRate * 2)); append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); append(UInt32(dataSize))
        for s in samples { append(s) }
        return data
    }
}
#endif
