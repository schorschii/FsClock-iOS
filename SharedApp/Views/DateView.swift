//
//  DateView.swift
//  fsclock
//
//  Port of DateView.java: draws (multi-line) text centered and as large as possible.
//

import UIKit

final class DateView: UIView {

    private static let testTextSize: CGFloat = 128

    private(set) var text = ""
    var color: UIColor = .white { didSet { setNeedsDisplay() } }
    private var fontId = FontOptions.cairoRegular

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
    }
    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    func setFont(id: Int) {
        fontId = id
        setNeedsDisplay()
    }

    func setText(_ newText: String) {
        if newText != text {
            text = newText
            setNeedsDisplay()
        }
    }

    private func font(size: CGFloat) -> UIFont {
        FontOptions.font(id: fontId, size: max(size, 1))
    }

    private func sizeForWidth(_ desiredWidth: CGFloat, text: String) -> CGFloat? {
        let b = TextMetrics.bounds(text, font: font(size: Self.testTextSize))
        guard b.width + b.left > 0 else { return nil }
        return Self.testTextSize * desiredWidth / (b.width + b.left) * 0.97
    }

    private func sizeForHeight(_ desiredHeight: CGFloat, lines: [String]) -> CGFloat? {
        let b = TextMetrics.bounds(lines.joined(separator: " "), font: font(size: Self.testTextSize))
        guard b.height + b.bottom > 0 else { return nil }
        return Self.testTextSize * desiredHeight / ((b.height + b.bottom) * CGFloat(lines.count)) * 0.90
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let w = bounds.width, h = bounds.height
        let lines = text.components(separatedBy: "\n")
        guard w > 0, h > 0, !text.isEmpty else { return }

        // determine font size by width (longest line)
        var size = CGFloat.greatestFiniteMagnitude
        for line in lines {
            if let s = sizeForWidth(w, text: line) { size = min(size, s) }
        }
        // determine font size by lines height
        if let s = sizeForHeight(h, lines: lines) { size = min(size, s) }
        guard size.isFinite, size > 0 else { return }
        let f = font(size: size)

        // get full text height
        var textHeight: CGFloat = 0
        for line in lines {
            let b = TextMetrics.bounds(line, font: f)
            textHeight += b.height + b.bottom
        }

        // draw all lines, vertically centered
        var y = (h / 2) - (textHeight / 2)
        for line in lines {
            let b = TextMetrics.bounds(line, font: f)
            TextMetrics.draw(line, font: f, color: color,
                             at: CGPoint(x: w/2 - b.width/2 - b.left, y: y + (b.height - b.bottom)), in: ctx)
            y += f.pointSize + b.bottom
        }
    }
}
