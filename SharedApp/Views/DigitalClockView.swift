//
//  DigitalClockView.swift
//  fsclock
//
//  Port of DigitalClockView.java: draws "HH:mm" large and the seconds small,
//  automatically sized to fill the available width (or height).
//

import UIKit

final class DigitalClockView: UIView {

    // seconds are always 2 digits, while minutes can be 0:00 or 00:00
    private static let secMeasureDummy = "00"
    private static let testTextSize: CGFloat = 48

    private(set) var textMin = "00:00"
    private(set) var textSec = "00"

    var showSec = true { didSet { if oldValue != showSec { setNeedsDisplay() } } }
    var alignBottom = true { didSet { if oldValue != alignBottom { setNeedsDisplay() } } }
    var color: UIColor = .white { didSet { setNeedsDisplay() } }
    private var fontId = FontOptions.dseg7Classic
    private var xCorr: CGFloat = 0.05

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }
    private func commonInit() {
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        semanticContentAttribute = .forceLeftToRight
    }

    func setFont(id: Int) {
        fontId = id
        xCorr = FontOptions.option(id: id).xCorr
        setNeedsDisplay()
    }

    func setText(_ min: String, _ sec: String) {
        if min != textMin || sec != textSec {
            textMin = min
            textSec = sec
            setNeedsDisplay()
        }
    }

    private func font(size: CGFloat) -> UIFont {
        FontOptions.font(id: fontId, size: max(size, 1))
    }

    private func fontForWidth(_ desiredWidth: CGFloat, text: String) -> UIFont {
        let width = TextMetrics.advance(text, font: font(size: Self.testTextSize))
        guard width > 0 else { return font(size: Self.testTextSize) }
        return font(size: Self.testTextSize * desiredWidth / width)
    }

    private func fontForHeight(_ desiredHeight: CGFloat, text: String) -> UIFont {
        let b = TextMetrics.bounds(text, font: font(size: Self.testTextSize))
        guard b.height > 0 else { return font(size: Self.testTextSize) }
        return font(size: Self.testTextSize * desiredHeight / b.height * 0.97)
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let w = bounds.width, h = bounds.height
        guard w > 0, h > 0 else { return }

        var minSize: CGFloat = 0.72
        var secSize: CGFloat = 0.24
        var minDummy = "0:00"
        if textMin.count > 4 {
            minSize = 0.8
            secSize = 0.19
            minDummy = "00:00"
        }

        var fontMin = fontForWidth(showSec ? w * minSize : w, text: minDummy)
        var boundsMin = TextMetrics.bounds(minDummy, font: fontMin)
        var fontSec = fontForWidth(w * secSize, text: Self.secMeasureDummy)
        var boundsSec = TextMetrics.bounds(Self.secMeasureDummy, font: fontSec)
        if boundsMin.height > h {
            fontMin = fontForHeight(h, text: minDummy)
            boundsMin = TextMetrics.bounds(minDummy, font: fontMin)
            fontSec = fontForHeight(h / 2, text: Self.secMeasureDummy)
            boundsSec = TextMetrics.bounds(Self.secMeasureDummy, font: fontSec)
        }

        let y = alignBottom ? h - 4 : (h / 2) + (boundsMin.height / 2)
        let xc = xCorr * fontMin.pointSize
        if showSec {
            let fullWidth = boundsMin.width + boundsSec.width + xc
            TextMetrics.draw(textMin, font: fontMin, color: color,
                             at: CGPoint(x: w/2 - fullWidth/2 - boundsMin.left - xc, y: y), in: ctx)
            TextMetrics.draw(textSec, font: fontSec, color: color,
                             at: CGPoint(x: w/2 - fullWidth/2 + boundsMin.width + xc, y: y), in: ctx)
        } else {
            TextMetrics.draw(textMin, font: fontMin, color: color,
                             at: CGPoint(x: w/2 - boundsMin.width/2 - boundsMin.left/2 - xc, y: y), in: ctx)
        }
    }
}
