//
//  TextMetrics.swift
//  fsclock
//
//  Small CoreText helpers that mimic Android's Paint.getTextBounds() / measureText()
//  so that the auto-sizing logic of the Android views can be ported 1:1.
//

import UIKit

/// Tight glyph bounds relative to the baseline, in Android's y-down convention
/// (`top` is negative above the baseline, `bottom` is positive below it).
struct TextBounds {
    var left: CGFloat = 0
    var top: CGFloat = 0
    var right: CGFloat = 0
    var bottom: CGFloat = 0
    var width: CGFloat { right - left }
    var height: CGFloat { bottom - top }
}

enum TextMetrics {

    static func line(_ text: String, font: UIFont, color: UIColor = .white) -> CTLine {
        let attr = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
        return CTLineCreateWithAttributedString(attr)
    }

    /// Equivalent of Paint.getTextBounds().
    static func bounds(_ text: String, font: UIFont) -> TextBounds {
        let r = CTLineGetBoundsWithOptions(line(text, font: font), .useGlyphPathBounds)
        if r.isNull || r.isEmpty { return TextBounds() }
        return TextBounds(left: r.minX, top: -r.maxY, right: r.maxX, bottom: -r.minY)
    }

    /// Equivalent of Paint.measureText() (advance width).
    static func advance(_ text: String, font: UIFont) -> CGFloat {
        CGFloat(CTLineGetTypographicBounds(line(text, font: font), nil, nil, nil))
    }

    /// Draws text with its baseline origin at `point` (UIKit coordinates).
    static func draw(_ text: String, font: UIFont, color: UIColor, at point: CGPoint, in ctx: CGContext) {
        let l = line(text, font: font, color: color)
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.translateBy(x: point.x, y: point.y)
        ctx.scaleBy(x: 1, y: -1)
        ctx.textPosition = .zero
        CTLineDraw(l, ctx)
        ctx.restoreGState()
    }
}
