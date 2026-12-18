import Foundation
import CoreGraphics
import CoreText

/// 画像への書き込み（矢印、四角、文字、ハイライト、モザイク）。座標は画像の画素（左上が原点）。
public struct Annotation: Equatable, Identifiable, Sendable {
    public enum Tool: String, CaseIterable, Sendable {
        case arrow, rectangle, text, highlight, mosaic
    }

    public struct RGBA: Equatable, Sendable {
        public var r: Double, g: Double, b: Double, a: Double
        public init(r: Double, g: Double, b: Double, a: Double = 1) { self.r = r; self.g = g; self.b = b; self.a = a }
        public static let red = RGBA(r: 0.95, g: 0.2, b: 0.2)
        var cgColor: CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
    }

    public var id = UUID()
    public var tool: Tool
    public var start: CGPoint
    public var end: CGPoint
    public var color: RGBA
    public var lineWidth: Double
    public var text: String

    public init(tool: Tool, start: CGPoint, end: CGPoint, color: RGBA = .red, lineWidth: Double = 4, text: String = "") {
        self.tool = tool; self.start = start; self.end = end; self.color = color; self.lineWidth = lineWidth; self.text = text
    }

    public var rect: CGRect {
        CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(start.x - end.x), height: abs(start.y - end.y))
    }
}

/// 元に戻す・やり直しのできる書き込みの一覧。
public struct AnnotationDocument: Equatable, Sendable {
    public private(set) var items: [Annotation] = []
    private var undoStack: [[Annotation]] = []
    private var redoStack: [[Annotation]] = []

    public init() {}

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }

    public mutating func add(_ a: Annotation) { commit { $0.append(a) } }
    public mutating func remove(id: UUID) { commit { $0.removeAll { $0.id == id } } }
    public mutating func removeAll() { guard !items.isEmpty else { return }; commit { $0.removeAll() } }

    public mutating func undo() {
        guard let prev = undoStack.popLast() else { return }
        redoStack.append(items)
        items = prev
    }

    public mutating func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(items)
        items = next
    }

    private mutating func commit(_ change: (inout [Annotation]) -> Void) {
        undoStack.append(items)
        redoStack.removeAll()
        change(&items)
    }
}

public enum AnnotationRenderer {
    /// 書き込みを画像に焼き込む。
    public static func render(_ image: CGImage, annotations: [Annotation]) -> CGImage? {
        let w = image.width, h = image.height
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let full = CGRect(x: 0, y: 0, width: w, height: h)
        ctx.draw(image, in: full)
        // 左上を原点にする。
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: 1, y: -1)
        for a in annotations {
            switch a.tool {
            case .mosaic: mosaic(ctx, source: image, rect: a.rect)
            case .highlight:
                ctx.setFillColor(a.color.with(alpha: 0.35).cgColor)
                ctx.fill(a.rect)
            case .rectangle:
                ctx.setStrokeColor(a.color.cgColor)
                ctx.setLineWidth(a.lineWidth)
                ctx.stroke(a.rect)
            case .arrow: arrow(ctx, a)
            case .text: text(ctx, a, imageHeight: h)
            }
        }
        return ctx.makeImage()
    }

    static func arrow(_ ctx: CGContext, _ a: Annotation) {
        let dx = a.end.x - a.start.x, dy = a.end.y - a.start.y
        let len = hypot(dx, dy)
        guard len > 1 else { return }
        let head = max(a.lineWidth * 4, 12)
        let ux = dx / len, uy = dy / len
        let base = CGPoint(x: a.end.x - ux * head, y: a.end.y - uy * head)
        ctx.setStrokeColor(a.color.cgColor)
        ctx.setFillColor(a.color.cgColor)
        ctx.setLineWidth(a.lineWidth)
        ctx.setLineCap(.round)
        ctx.move(to: a.start)
        ctx.addLine(to: base)
        ctx.strokePath()
        let px = -uy * head * 0.5, py = ux * head * 0.5
        ctx.move(to: a.end)
        ctx.addLine(to: CGPoint(x: base.x + px, y: base.y + py))
        ctx.addLine(to: CGPoint(x: base.x - px, y: base.y - py))
        ctx.closePath()
        ctx.fillPath()
    }

    static func text(_ ctx: CGContext, _ a: Annotation, imageHeight: Int) {
        guard !a.text.isEmpty else { return }
        let size = max(a.lineWidth * 5, 12)
        let font = CTFontCreateWithName("HiraginoSans-W6" as CFString, size, nil)
        let attr = NSAttributedString(string: a.text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): a.color.cgColor,
        ])
        let line = CTLineCreateWithAttributedString(attr)
        ctx.saveGState()
        // 文字は上下を戻して描く。start が文字の左上。
        ctx.translateBy(x: a.start.x, y: a.start.y + size)
        ctx.scaleBy(x: 1, y: -1)
        ctx.textPosition = .zero
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    /// 範囲の画素を粗います目にする。
    static func mosaic(_ ctx: CGContext, source: CGImage, rect: CGRect) {
        let bounds = CGRect(x: 0, y: 0, width: source.width, height: source.height)
        let r = rect.integral.intersection(bounds)
        guard r.width >= 2, r.height >= 2, let crop = source.cropping(to: r) else { return }
        let block = max(6, Int(min(r.width, r.height) / 12))
        let sw = max(1, Int(r.width) / block), sh = max(1, Int(r.height) / block)
        guard let small = CGContext(data: nil, width: sw, height: sh, bitsPerComponent: 8, bytesPerRow: 0,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        small.interpolationQuality = .medium
        small.draw(crop, in: CGRect(x: 0, y: 0, width: sw, height: sh))
        guard let tiny = small.makeImage() else { return }
        ctx.saveGState()
        ctx.interpolationQuality = .none
        // 今の座標は上下が逆なので、画像を描くときだけ戻す。
        ctx.translateBy(x: r.minX, y: r.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(tiny, in: CGRect(x: 0, y: 0, width: r.width, height: r.height))
        ctx.restoreGState()
    }
}

extension Annotation.RGBA {
    func with(alpha: Double) -> Annotation.RGBA { Annotation.RGBA(r: r, g: g, b: b, a: alpha) }
}
