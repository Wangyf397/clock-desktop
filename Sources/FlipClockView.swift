import Cocoa
import CoreText
import QuartzCore

// MARK: - 字体工具

enum FlipFonts {
    /// 反推出一个字号，使数字"8"的墨迹高度等于 target。
    static func fontSize(forInkHeight target: CGFloat, style: ClockFontStyle) -> CGFloat {
        guard target > 0 else { return 12 }
        let probe = style.font(size: 200)
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: "8", attributes: [.font: probe]) as CFAttributedString
        )
        let ink = CTLineGetBoundsWithOptions(line, [.useOpticalBounds])
        let height = max(ink.height, 1)
        return min(max(200 * target / height, 8), 4000)
    }
}

// MARK: - 单张数字卡（上下两半 + 翻页动画）

final class FlipDigitLayer: CALayer {

    private enum Half {
        case top, bottom
    }

    private(set) var digit: Int = 0

    private var cardSize: CGSize = .zero
    private var cornerRadiusValue: CGFloat = 0
    private var contentScale: CGFloat = 2
    private var fontStyle: ClockFontStyle = .system
    private var theme: ClockTheme = .classic
    private var glyphFontSize: CGFloat = 0
    private var glyphBaselineOffset: CGFloat = 0
    private var imageCache: [Int: CGImage] = [:]

    private let topStatic = CALayer()
    private let bottomStatic = CALayer()
    private var topFlap: CALayer?
    private var bottomFlap: CALayer?
    private var generation = 0

    override init() {
        super.init()
        topStatic.contentsGravity = .resize
        bottomStatic.contentsGravity = .resize
        addSublayer(topStatic)
        addSublayer(bottomStatic)
        var perspective = CATransform3DIdentity
        perspective.m34 = -1.0 / 700.0
        sublayerTransform = perspective
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: 配置

    func configure(cardSize: CGSize,
                   radius: CGFloat,
                   scale: CGFloat,
                   fontStyle: ClockFontStyle,
                   theme: ClockTheme) {
        guard cardSize.width > 1, cardSize.height > 1 else { return }
        let sizeChanged = cardSize != self.cardSize
        let radiusChanged = radius != cornerRadiusValue
        let scaleChanged = scale != contentScale
        let styleChanged = fontStyle != self.fontStyle
        let themeChanged = theme != self.theme
        guard sizeChanged || radiusChanged || scaleChanged || styleChanged || themeChanged else { return }

        self.cardSize = cardSize
        cornerRadiusValue = radius
        contentScale = scale
        self.fontStyle = fontStyle
        self.theme = theme
        glyphFontSize = FlipFonts.fontSize(forInkHeight: cardSize.height * 0.72, style: fontStyle)
        measureGlyph()
        imageCache.removeAll()

        let halfSize = CGSize(width: cardSize.width, height: cardSize.height / 2)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bounds = CGRect(origin: .zero, size: cardSize)
        topStatic.frame = CGRect(x: 0, y: halfSize.height, width: halfSize.width, height: halfSize.height)
        bottomStatic.frame = CGRect(x: 0, y: 0, width: halfSize.width, height: halfSize.height)
        CATransaction.commit()

        topStatic.contents = image(for: digit, half: .top)
        bottomStatic.contents = image(for: digit, half: .bottom)
    }

    /// 设置数字，animated 为 true 时播放翻页。
    func setDigit(_ newValue: Int, animated: Bool) {
        let value = min(max(newValue, 0), 9)
        guard value != digit else { return }
        let previous = digit
        digit = value
        guard cardSize.width > 1 else { return }

        let oldTop = image(for: previous, half: .top)
        let oldBottom = image(for: previous, half: .bottom)
        let newTop = image(for: value, half: .top)
        let newBottom = image(for: value, half: .bottom)

        generation += 1
        let currentGeneration = generation
        topFlap?.removeFromSuperlayer()
        bottomFlap?.removeFromSuperlayer()
        topFlap = nil
        bottomFlap = nil

        guard animated else {
            topStatic.contents = newTop
            bottomStatic.contents = newBottom
            return
        }

        // 上半页换成新数字，等待旧的上半页翻下来把它露出来。
        topStatic.contents = newTop
        // 下半页先保持旧数字，等新的下半页翻上来盖住。
        bottomStatic.contents = oldBottom

        // 旧的上半页：以下沿为轴向下翻。
        let fallingParts = makeFlapLayer(image: oldTop, half: .top)
        let falling = fallingParts.flap
        falling.zPosition = 10

        // 新的下半页：初始立起来（90 度），随后翻平。
        let risingParts = makeFlapLayer(image: newBottom, half: .bottom)
        let rising = risingParts.flap
        rising.zPosition = 9
        rising.transform = CATransform3DMakeRotation(.pi / 2, 1, 0, 0)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        risingParts.shade.opacity = 0.55
        addSublayer(falling)
        addSublayer(rising)
        CATransaction.commit()
        topFlap = falling
        bottomFlap = rising

        CATransaction.begin()
        CATransaction.setAnimationDuration(0.18)
        fallingParts.shade.opacity = 0.55
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeIn))
        falling.transform = CATransform3DMakeRotation(-.pi / 2, 1, 0, 0)
        CATransaction.setCompletionBlock { [weak self, weak falling] in
            guard let self, let falling, self.generation == currentGeneration else { return }
            falling.removeFromSuperlayer()
            if self.topFlap === falling { self.topFlap = nil }
        }
        CATransaction.commit()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self, weak rising] in
            guard let self, let rising, self.generation == currentGeneration else { return }
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.22)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
            rising.transform = CATransform3DIdentity
            risingParts.shade.opacity = 0
            CATransaction.setCompletionBlock { [weak self, weak rising] in
                guard let self, let rising, self.generation == currentGeneration else { return }
                self.bottomStatic.contents = newBottom
                rising.removeFromSuperlayer()
                if self.bottomFlap === rising { self.bottomFlap = nil }
            }
            CATransaction.commit()
        }
    }

    // MARK: 翻页片

    private func makeFlapLayer(image: CGImage?, half: Half) -> (flap: CALayer, shade: CALayer) {
        let layer = CALayer()
        layer.contents = image
        layer.contentsGravity = .resize
        layer.contentsScale = contentScale
        layer.magnificationFilter = .trilinear
        layer.isDoubleSided = false
        let halfHeight = cardSize.height / 2
        layer.bounds = CGRect(x: 0, y: 0, width: cardSize.width, height: halfHeight)
        layer.anchorPoint = half == .top ? CGPoint(x: 0.5, y: 0) : CGPoint(x: 0.5, y: 1)
        layer.position = CGPoint(x: cardSize.width / 2, y: halfHeight)

        let shade = CALayer()
        shade.backgroundColor = NSColor.black.cgColor
        shade.opacity = 0
        shade.frame = layer.bounds
        layer.addSublayer(shade)
        return (layer, shade)
    }

    // MARK: 离屏绘制

    private func image(for digit: Int, half: Half) -> CGImage? {
        let key = digit * 2 + (half == .top ? 0 : 1)
        if let cached = imageCache[key] { return cached }
        guard let rendered = render(digit: digit, half: half) else { return nil }
        imageCache[key] = rendered
        return rendered
    }

    private func measureGlyph() {
        let font = fontStyle.font(size: glyphFontSize)
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: "8", attributes: [.font: font]) as CFAttributedString
        )
        let ink = CTLineGetBoundsWithOptions(line, [.useOpticalBounds])
        glyphBaselineOffset = ink.midY
    }

    private func render(digit: Int, half: Half) -> CGImage? {
        let width = cardSize.width
        let height = cardSize.height / 2
        guard width > 1, height > 1 else { return nil }

        let pixelWidth = Int((width * contentScale).rounded())
        let pixelHeight = Int((height * contentScale).rounded())
        guard pixelWidth > 1, pixelHeight > 1,
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil,
                                      width: pixelWidth,
                                      height: pixelHeight,
                                      bitsPerComponent: 8,
                                      bytesPerRow: 0,
                                      space: colorSpace,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }

        context.scaleBy(x: contentScale, y: contentScale)
        context.setShouldAntialias(true)
        context.setAllowsAntialiasing(true)

        let radius = min(cornerRadiusValue, min(width, height) / 2)
        let cardPath = cardHalfPath(half: half, width: width, height: height, radius: radius)

        // 卡片底色
        context.addPath(cardPath)
        context.setFillColor(theme.card.cgColor)
        context.fillPath()

        // 靠近翻页轴的地方压暗，做出折页的阴影（只压底色，不压数字）
        let dark = NSColor(white: 0, alpha: 0.55).cgColor
        let clear = NSColor(white: 0, alpha: 0).cgColor
        let colors: [CGColor] = (half == .top) ? [dark, clear] : [clear, dark]
        if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: [0, 1]) {
            context.saveGState()
            context.addPath(cardPath)
            context.clip()
            context.drawLinearGradient(gradient,
                                       start: CGPoint(x: 0, y: 0),
                                       end: CGPoint(x: 0, y: height),
                                       options: [])
            context.restoreGState()
        }

        // 外沿一圈极淡的高光，让卡片边缘更立体
        context.addPath(outerEdgePath(half: half, width: width, height: height, radius: radius))
        context.setStrokeColor(NSColor(white: 1, alpha: 0.07).cgColor)
        context.setLineWidth(1)
        context.strokePath()

        // 数字
        let font = fontStyle.font(size: glyphFontSize)
        let color = theme.digit
        let attributed = NSAttributedString(string: String(digit), attributes: [
            .font: font,
            .foregroundColor: color
        ])
        let line = CTLineCreateWithAttributedString(attributed as CFAttributedString)
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        let advance = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
        let centerY: CGFloat = (half == .top) ? 0 : height
        context.textPosition = CGPoint(x: (width - advance) / 2, y: centerY - glyphBaselineOffset)
        CTLineDraw(line, context)

        // 折页缝隙
        context.setStrokeColor(NSColor(white: 0, alpha: 0.40).cgColor)
        context.setLineWidth(1)
        let seamY: CGFloat = (half == .top) ? 0.5 : height - 0.5
        context.move(to: CGPoint(x: 0, y: seamY))
        context.addLine(to: CGPoint(x: width, y: seamY))
        context.strokePath()

        return context.makeImage()
    }

    /// 半张卡的填充路径：外侧两个角是圆角，折页一侧是直角。
    private func cardHalfPath(half: Half, width: CGFloat, height: CGFloat, radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        if half == .top {
            path.move(to: CGPoint(x: 0, y: 0))
            path.addLine(to: CGPoint(x: 0, y: height - radius))
            path.addArc(tangent1End: CGPoint(x: 0, y: height),
                        tangent2End: CGPoint(x: radius, y: height),
                        radius: radius)
            path.addLine(to: CGPoint(x: width - radius, y: height))
            path.addArc(tangent1End: CGPoint(x: width, y: height),
                        tangent2End: CGPoint(x: width, y: height - radius),
                        radius: radius)
            path.addLine(to: CGPoint(x: width, y: 0))
        } else {
            path.move(to: CGPoint(x: 0, y: height))
            path.addLine(to: CGPoint(x: 0, y: radius))
            path.addArc(tangent1End: CGPoint(x: 0, y: 0),
                        tangent2End: CGPoint(x: radius, y: 0),
                        radius: radius)
            path.addLine(to: CGPoint(x: width - radius, y: 0))
            path.addArc(tangent1End: CGPoint(x: width, y: 0),
                        tangent2End: CGPoint(x: width, y: radius),
                        radius: radius)
            path.addLine(to: CGPoint(x: width, y: height))
        }
        path.closeSubpath()
        return path
    }

    /// 只描外侧边缘，折页那一侧不描线，避免静止时出现双线。
    private func outerEdgePath(half: Half, width: CGFloat, height: CGFloat, radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        if half == .top {
            path.move(to: CGPoint(x: 0, y: 0))
            path.addLine(to: CGPoint(x: 0, y: height - radius))
            path.addArc(tangent1End: CGPoint(x: 0, y: height),
                        tangent2End: CGPoint(x: radius, y: height),
                        radius: radius)
            path.addLine(to: CGPoint(x: width - radius, y: height))
            path.addArc(tangent1End: CGPoint(x: width, y: height),
                        tangent2End: CGPoint(x: width, y: height - radius),
                        radius: radius)
            path.addLine(to: CGPoint(x: width, y: 0))
        } else {
            path.move(to: CGPoint(x: 0, y: height))
            path.addLine(to: CGPoint(x: 0, y: radius))
            path.addArc(tangent1End: CGPoint(x: 0, y: 0),
                        tangent2End: CGPoint(x: radius, y: 0),
                        radius: radius)
            path.addLine(to: CGPoint(x: width - radius, y: 0))
            path.addArc(tangent1End: CGPoint(x: width, y: 0),
                        tangent2End: CGPoint(x: width, y: radius),
                        radius: radius)
            path.addLine(to: CGPoint(x: width, y: height))
        }
        return path
    }
}

// MARK: - 冒号

final class ColonLayer: CALayer {
    private let shape = CAShapeLayer()

    override init() {
        super.init()
        shape.fillColor = NSColor.white.cgColor
        addSublayer(shape)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(width: CGFloat, height: CGFloat, color: NSColor, scale: CGFloat) {
        guard width > 0, height > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bounds = CGRect(x: 0, y: 0, width: width, height: height)
        shape.frame = bounds
        let dot = height * 0.075
        let spacing = height * 0.17
        let centerX = width / 2
        let centerY = height / 2
        let path = CGMutablePath()
        path.addEllipse(in: CGRect(x: centerX - dot / 2,
                                   y: centerY + spacing / 2 - dot / 2,
                                   width: dot,
                                   height: dot))
        path.addEllipse(in: CGRect(x: centerX - dot / 2,
                                   y: centerY - spacing / 2 - dot / 2,
                                   width: dot,
                                   height: dot))
        shape.path = path
        shape.fillColor = color.cgColor
        contentsScale = scale
        shape.contentsScale = scale
        CATransaction.commit()
    }
}

// MARK: - 整个时钟视图

final class FlipClockView: NSView {

    var onDismiss: (() -> Void)?

    private struct Metrics {
        var mainCard: CGSize = .zero
        var secondCard: CGSize = .zero
        var gapSmall: CGFloat = 0
        var gapColon: CGFloat = 0
        var colonWidth: CGFloat = 0
        var gapSeconds: CGFloat = 0
        var gapSecondsSmall: CGFloat = 0
        var originX: CGFloat = 0
        var mainY: CGFloat = 0
        var dateFontSize: CGFloat = 0
        var dateCenterX: CGFloat = 0
        var dateCenterY: CGFloat = 0
    }

    private let contentLayer = CALayer()
    private let colonLayer = ColonLayer()
    private var digitLayers: [FlipDigitLayer] = []
    private var metrics = Metrics()
    private var contentScale: CGFloat = 2

    private var use24Hour = Settings.shared.use24Hour
    private var showSeconds = Settings.shared.showSeconds
    private var fontStyle = ClockFontStyle(rawValue: Settings.shared.fontStyle) ?? .system
    private var theme = ClockTheme(rawValue: Settings.shared.theme) ?? .classic

    private let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月d日 EEEE"
        return formatter
    }()

    private var lastClockText = ""
    private var dateText = ""
    private var meridiem = ""
    private var clockTimer: Timer?
    private var driftTimer: Timer?
    private var driftPhase: CGFloat = 0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = theme.background.cgColor
        layer?.masksToBounds = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay

        contentLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        layer?.addSublayer(contentLayer)
        contentLayer.addSublayer(colonLayer)
        buildDigitLayers()

        contentScale = NSScreen.main?.backingScaleFactor ?? 2
        layer?.contentsScale = contentScale
        contentLayer.contentsScale = contentScale

        dateText = dateFormatter.string(from: Date())
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.updateClock(animated: true)
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        clockTimer = timer

        refreshSettings()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        clockTimer?.invalidate()
        driftTimer?.invalidate()
    }

    override var isOpaque: Bool { true }

    private func buildDigitLayers() {
        for layer in digitLayers { layer.removeFromSuperlayer() }
        digitLayers = (0..<(showSeconds ? 6 : 4)).map { _ in FlipDigitLayer() }
        for layer in digitLayers { contentLayer.addSublayer(layer) }
    }

    // MARK: 生命周期

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window {
            contentScale = window.backingScaleFactor
        }
        layout()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        if let window {
            contentScale = window.backingScaleFactor
        }
        layout()
    }

    override func layout() {
        super.layout()
        guard bounds.width > 1, bounds.height > 1 else { return }
        layer?.contentsScale = contentScale
        contentLayer.contentsScale = contentScale
        contentLayer.bounds = CGRect(origin: .zero, size: bounds.size)
        contentLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        computeMetrics()
        applyMetrics()
        needsDisplay = true
    }

    // MARK: 计时

    private func updateClock(animated: Bool) {
        let now = Date()
        let components = Calendar.current.dateComponents([.hour, .minute, .second], from: now)
        let rawHour = components.hour ?? 0
        let minute = components.minute ?? 0
        let second = components.second ?? 0

        var hour = rawHour
        if !use24Hour {
            hour = rawHour % 12
            if hour == 0 { hour = 12 }
        }

        var values = [hour / 10, hour % 10, minute / 10, minute % 10]
        var key = String(format: "%02d%02d", hour, minute)
        if showSeconds {
            values.append(second / 10)
            values.append(second % 10)
            key += String(format: "%02d", second)
        }

        if key != lastClockText {
            let shouldAnimate = animated && !lastClockText.isEmpty
            for (index, value) in values.enumerated() where index < digitLayers.count {
                digitLayers[index].setDigit(value, animated: shouldAnimate)
            }
            lastClockText = key
        }

        let newDateText = dateFormatter.string(from: now)
        let newMeridiem = use24Hour ? "" : (rawHour < 12 ? "AM" : "PM")
        if newDateText != dateText || newMeridiem != meridiem {
            dateText = newDateText
            meridiem = newMeridiem
            needsDisplay = true
        }
    }

    // MARK: 布局

    private func computeMetrics() {
        let width = bounds.width
        let height = bounds.height
        let hasSeconds = showSeconds

        let widthUnits: CGFloat = hasSeconds ? 5.327 : 4.16
        let targetWidth = width * (hasSeconds ? 0.66 : 0.62)
        let mainHeight = max(24, min(targetWidth / widthUnits, height * 0.34))
        let mainWidth = mainHeight * 0.95
        let gapSmall = mainHeight * 0.04
        let gapColon = mainHeight * 0.06
        let colonWidth = mainHeight * 0.16
        let gapSeconds = mainHeight * 0.10

        let secondHeight = mainHeight * 0.55
        let secondWidth = secondHeight * 0.95
        let gapSecondsSmall = secondHeight * 0.04

        let totalWidth = 4 * mainWidth + 2 * gapSmall + 2 * gapColon + colonWidth
            + (hasSeconds ? gapSeconds + 2 * secondWidth + gapSecondsSmall : 0)
        let mainGroupWidth = 4 * mainWidth + 2 * gapSmall + 2 * gapColon + colonWidth

        let originX = (width - totalWidth) / 2
        let mainY = height * 0.53 - mainHeight / 2

        metrics = Metrics(
            mainCard: CGSize(width: mainWidth, height: mainHeight),
            secondCard: CGSize(width: secondWidth, height: secondHeight),
            gapSmall: gapSmall,
            gapColon: gapColon,
            colonWidth: colonWidth,
            gapSeconds: gapSeconds,
            gapSecondsSmall: gapSecondsSmall,
            originX: originX,
            mainY: mainY,
            dateFontSize: mainHeight * 0.075,
            dateCenterX: originX + mainGroupWidth / 2,
            dateCenterY: mainY + mainHeight + mainHeight * 0.16
        )
    }

    private func applyMetrics() {
        guard metrics.mainCard.width > 0, !digitLayers.isEmpty else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        let main = metrics.mainCard
        let second = metrics.secondCard
        let mainRadius = main.height * 0.04
        let secondRadius = second.height * 0.04

        let x0 = metrics.originX
        let x1 = x0 + main.width + metrics.gapSmall
        let colonX = x1 + main.width + metrics.gapColon
        let x2 = colonX + metrics.colonWidth + metrics.gapColon
        let x3 = x2 + main.width + metrics.gapSmall
        let mainPositions = [x0, x1, x2, x3]

        for index in 0..<min(4, digitLayers.count) {
            let layer = digitLayers[index]
            layer.configure(cardSize: main,
                            radius: mainRadius,
                            scale: contentScale,
                            fontStyle: fontStyle,
                            theme: theme)
            layer.frame = CGRect(x: mainPositions[index],
                                 y: metrics.mainY,
                                 width: main.width,
                                 height: main.height)
        }

        colonLayer.configure(width: metrics.colonWidth,
                             height: main.height,
                             color: theme.digit.withAlphaComponent(0.62),
                             scale: contentScale)
        colonLayer.frame = CGRect(x: colonX,
                                  y: metrics.mainY,
                                  width: metrics.colonWidth,
                                  height: main.height)

        if digitLayers.count >= 6 {
            let secondsX0 = x3 + main.width + metrics.gapSeconds
            let secondsX1 = secondsX0 + second.width + metrics.gapSecondsSmall
            let secondPositions = [secondsX0, secondsX1]
            for offset in 0..<2 {
                let layer = digitLayers[4 + offset]
                layer.configure(cardSize: second,
                                radius: secondRadius,
                                scale: contentScale,
                                fontStyle: fontStyle,
                                theme: theme)
                layer.frame = CGRect(x: secondPositions[offset],
                                     y: metrics.mainY,
                                     width: second.width,
                                     height: second.height)
            }
        }

        contentLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
    }

    // MARK: 日期

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.setFillColor(theme.background.cgColor)
        context.fill(bounds)

        guard !dateText.isEmpty, metrics.dateFontSize > 0 else { return }
        let text = meridiem.isEmpty ? dateText : "\(dateText)  \(meridiem)"
        let font = NSFont.systemFont(ofSize: metrics.dateFontSize, weight: .medium)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: theme.date,
            .kern: metrics.dateFontSize * 0.05
        ]
        let string = NSAttributedString(string: text, attributes: attributes)
        let textSize = string.size()
        let rect = CGRect(x: metrics.dateCenterX - textSize.width / 2,
                          y: metrics.dateCenterY - textSize.height / 2,
                          width: textSize.width,
                          height: textSize.height)
        string.draw(in: rect)
    }

    // MARK: 设置

    func refreshSettings() {
        if Settings.shared.drift {
            if driftTimer == nil {
                let timer = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
                    self?.advanceDrift()
                }
                timer.tolerance = 0.4
                RunLoop.main.add(timer, forMode: .common)
                driftTimer = timer
            }
        } else {
            driftTimer?.invalidate()
            driftTimer = nil
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            contentLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
            CATransaction.commit()
        }
    }

    func setShowSeconds(_ on: Bool) {
        guard on != showSeconds else { return }
        showSeconds = on
        buildDigitLayers()
        lastClockText = ""
        layout()
        updateClock(animated: false)
    }

    func setUse24Hour(_ on: Bool) {
        guard on != use24Hour else { return }
        use24Hour = on
        lastClockText = ""
        updateClock(animated: false)
    }

    func applyAppearance(fontStyle: ClockFontStyle, theme: ClockTheme) {
        let changed = fontStyle != self.fontStyle || theme != self.theme
        self.fontStyle = fontStyle
        self.theme = theme
        layer?.backgroundColor = theme.background.cgColor
        needsDisplay = true
        guard changed else { return }
        layout()
    }

    private func advanceDrift() {
        guard Settings.shared.drift, metrics.mainCard.height > 0, bounds.width > 0 else { return }
        driftPhase += 0.37
        let amplitude = min(3.0, metrics.mainCard.height * 0.012)
        let dx = sin(driftPhase) * amplitude
        let dy = cos(driftPhase * 0.77) * amplitude * 0.7
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        contentLayer.position = CGPoint(x: bounds.midX + dx, y: bounds.midY + dy)
        CATransaction.commit()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {
        onDismiss?()
    }
}
