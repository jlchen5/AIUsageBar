import AppKit
import SwiftUI
import AIUsageCore

/// Resolves real macOS .app icons when installed locally, and renders crisp Retina vector
/// brand icons for CLI / API / relay services and the macOS menu bar.
@MainActor
final class BrandIconRenderer {
    static let shared = BrandIconRenderer()

    private var appIconCache: [BrandIdentity: NSImage] = [:]
    private var missingAppIcon: Set<BrandIdentity> = []

    /// Returns a crisp icon suitable for provider cards and discovery rows.
    func cardIcon(for brand: BrandIdentity, size: CGFloat = 30) -> NSImage {
        if let realAppIcon = loadInstalledAppIcon(for: brand) {
            return resize(realAppIcon, to: size)
        }
        return drawVectorBrandIcon(for: brand, size: size, forMenuBar: false, alertLevel: .normal)
    }

    /// Returns a 17x17 Retina NSImage for MenuBarExtra label, matching the active AI app
    /// with an optional subtle warning/critical dot in the bottom-right corner.
    func menuBarIcon(for brand: BrandIdentity, alertLevel: UsageAlertLevel) -> NSImage {
        let size: CGFloat = 17
        let base: NSImage
        if let realAppIcon = loadInstalledAppIcon(for: brand) {
            base = resize(realAppIcon, to: size)
        } else {
            base = drawVectorBrandIcon(for: brand, size: size, forMenuBar: true, alertLevel: .normal)
        }

        guard alertLevel != .normal else {
            base.isTemplate = false
            return base
        }

        let badged = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            base.draw(in: rect)
            let dotSize: CGFloat = 5.5
            let dotRect = NSRect(x: rect.width - dotSize, y: 0.5, width: dotSize, height: dotSize)
            NSColor.black.withAlphaComponent(0.35).setFill()
            NSBezierPath(ovalIn: dotRect.insetBy(dx: -0.7, dy: -0.7)).fill()
            (alertLevel == .critical ? NSColor.systemRed : NSColor.systemOrange).setFill()
            NSBezierPath(ovalIn: dotRect).fill()
            return true
        }
        badged.isTemplate = false
        return badged
    }

    // MARK: - Native Installed .app Icon Resolution

    private func loadInstalledAppIcon(for brand: BrandIdentity) -> NSImage? {
        if let cached = appIconCache[brand] { return cached }
        if missingAppIcon.contains(brand) { return nil }

        // 1. Try resolving via macOS LaunchServices bundle identifier (finds app anywhere on disk)
        for bundleID in candidateBundleIDs(for: brand) {
            if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
                let icon = NSWorkspace.shared.icon(forFile: appURL.path)
                appIconCache[brand] = icon
                return icon
            }
        }

        // 2. Fallback to standard /Applications and ~/Applications paths
        let fm = FileManager.default
        for raw in candidateAppPaths(for: brand) {
            let expanded = DateParsing.expandTilde(raw)
            if fm.fileExists(atPath: expanded) {
                let icon = NSWorkspace.shared.icon(forFile: expanded)
                appIconCache[brand] = icon
                return icon
            }
        }
        missingAppIcon.insert(brand)
        return nil
    }

    private func candidateBundleIDs(for brand: BrandIdentity) -> [String] {
        switch brand {
        case .antigravity:
            return ["com.google.antigravity", "com.google.antigravity.app", "com.google.antigravity.ide"]
        case .gemini:
            return ["com.google.GeminiMacOS", "com.google.gemini"]
        case .cursor:
            return ["com.todesktop.230313mzl4w4u92"]
        case .claude:
            return ["com.anthropic.claudefordesktop"]
        case .openai:
            return ["com.openai.chat"]
        case .windsurf:
            return ["com.exafunction.windsurf"]
        case .trae:
            return ["com.trae.app", "cn.trae.app"]
        case .ollama:
            return ["com.electron.ollama"]
        case .lmstudio:
            return ["ai.elementlabs.lmstudio"]
        default:
            return []
        }
    }

    private func candidateAppPaths(for brand: BrandIdentity) -> [String] {
        switch brand {
        case .antigravity:
            return [
                "/Applications/Antigravity.app",
                "~/Applications/Antigravity.app",
                "/Applications/Google Antigravity.app",
                "~/Applications/Google Antigravity.app"
            ]
        case .gemini:
            return [
                "/Applications/Gemini.app",
                "~/Applications/Gemini.app",
                "/Applications/Google Gemini.app"
            ]
        case .cursor:
            return ["/Applications/Cursor.app", "~/Applications/Cursor.app"]
        case .claude:
            return ["/Applications/Claude.app", "~/Applications/Claude.app"]
        case .openai:
            return ["/Applications/ChatGPT.app", "~/Applications/ChatGPT.app"]
        case .windsurf:
            return ["/Applications/Windsurf.app", "~/Applications/Windsurf.app"]
        case .trae:
            return ["/Applications/Trae.app", "~/Applications/Trae.app"]
        case .ollama:
            return ["/Applications/Ollama.app", "~/Applications/Ollama.app"]
        case .lmstudio:
            return ["/Applications/LM Studio.app", "~/Applications/LM Studio.app"]
        default:
            return []
        }
    }

    private func resize(_ source: NSImage, to size: CGFloat) -> NSImage {
        let out = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            NSGraphicsContext.current?.imageInterpolation = .high
            source.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1.0)
            return true
        }
        out.isTemplate = false
        return out
    }

    // MARK: - Crisp Brand Vector Renderer

    private func drawVectorBrandIcon(
        for brand: BrandIdentity,
        size: CGFloat,
        forMenuBar: Bool,
        alertLevel: UsageAlertLevel
    ) -> NSImage {
        let img = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)

            let inset: CGFloat = forMenuBar ? 0.5 : 0.8
            let box = rect.insetBy(dx: inset, dy: inset)
            let cornerRadius = box.width * 0.24
            let rounded = NSBezierPath(roundedRect: box, xRadius: cornerRadius, yRadius: cornerRadius)

            // Background gradient per brand
            let (topColor, bottomColor) = self.brandGradient(for: brand)
            if let gradient = NSGradient(starting: topColor, ending: bottomColor) {
                gradient.draw(in: rounded, angle: -45)
            } else {
                topColor.setFill()
                rounded.fill()
            }

            // Subtle inner highlight border
            NSColor.white.withAlphaComponent(0.18).setStroke()
            rounded.lineWidth = forMenuBar ? 0.6 : 0.9
            rounded.stroke()

            // Centerpiece brand glyph
            let cx = box.midX
            let cy = box.midY
            let r = box.width * 0.30

            switch brand {
            case .gemini:
                self.drawFourPointStar(ctx: ctx, center: CGPoint(x: cx, y: cy), radius: r * 1.15, color: .white)

            case .antigravity:
                self.drawAntigravityDelta(ctx: ctx, center: CGPoint(x: cx, y: cy), radius: r * 1.15, lineWidth: max(1.6, size * 0.12))

            case .claude:
                self.drawClaudeSunburst(ctx: ctx, center: CGPoint(x: cx, y: cy), radius: r * 1.12)

            case .openai:
                self.drawOpenAIRosette(ctx: ctx, center: CGPoint(x: cx, y: cy), radius: r * 1.05, lineWidth: max(1.1, size * 0.075))

            case .cursor:
                self.drawCursorArrow(ctx: ctx, center: CGPoint(x: cx, y: cy), radius: r * 1.1)

            case .deepseek:
                self.drawWaveEmblem(ctx: ctx, center: CGPoint(x: cx, y: cy), radius: r * 1.05, lineWidth: max(1.3, size * 0.09))

            case .moonshot:
                self.drawCrescentMoon(ctx: ctx, center: CGPoint(x: cx, y: cy), radius: r * 1.0)

            case .openrouter:
                self.drawRouterNodes(ctx: ctx, center: CGPoint(x: cx, y: cy), radius: r * 1.0, lineWidth: max(1.1, size * 0.08))

            case .relay:
                self.drawRelayBars(ctx: ctx, center: CGPoint(x: cx, y: cy), radius: r * 1.05)

            case .copilot:
                self.drawCopilotVisor(ctx: ctx, center: CGPoint(x: cx, y: cy), radius: r * 1.1, lineWidth: max(1.2, size * 0.08))

            case .windsurf, .trae, .ollama, .lmstudio:
                self.drawMonogram(self.monogramText(for: brand), in: box, size: size)

            case .generic:
                self.drawGaugeArc(ctx: ctx, center: CGPoint(x: cx, y: cy), radius: r * 1.05, lineWidth: max(1.4, size * 0.095))
            }

            return true
        }
        img.isTemplate = false
        return img
    }

    private func brandGradient(for brand: BrandIdentity) -> (NSColor, NSColor) {
        switch brand {
        case .gemini:
            return (NSColor(hex: "#4285F4"), NSColor(hex: "#9B72CB"))
        case .antigravity:
            return (NSColor(hex: "#182235"), NSColor(hex: "#0B1120"))
        case .claude:
            return (NSColor(hex: "#E07A57"), NSColor(hex: "#C45B38"))
        case .openai:
            return (NSColor(hex: "#10A37F"), NSColor(hex: "#0B7A5E"))
        case .cursor:
            return (NSColor(hex: "#1E293B"), NSColor(hex: "#3B82F6"))
        case .deepseek:
            return (NSColor(hex: "#4D6BFE"), NSColor(hex: "#2B44C8"))
        case .moonshot:
            return (NSColor(hex: "#334155"), NSColor(hex: "#0F172A"))
        case .openrouter:
            return (NSColor(hex: "#6366F1"), NSColor(hex: "#4338CA"))
        case .relay:
            return (NSColor(hex: "#0EA5E9"), NSColor(hex: "#0369A1"))
        case .copilot:
            return (NSColor(hex: "#7C3AED"), NSColor(hex: "#4C1D95"))
        case .windsurf:
            return (NSColor(hex: "#06B6D4"), NSColor(hex: "#0E7490"))
        case .trae:
            return (NSColor(hex: "#14B8A6"), NSColor(hex: "#0F766E"))
        case .ollama:
            return (NSColor(hex: "#475569"), NSColor(hex: "#1E293B"))
        case .lmstudio:
            return (NSColor(hex: "#6366F1"), NSColor(hex: "#312E81"))
        case .generic:
            return (NSColor(hex: "#1E293B"), NSColor(hex: "#0F172A"))
        }
    }

    private func monogramText(for brand: BrandIdentity) -> String {
        switch brand {
        case .windsurf: return "W"
        case .trae: return "T"
        case .ollama: return "O"
        case .lmstudio: return "LM"
        default: return "AI"
        }
    }

    private func drawAntigravityDelta(ctx: CGContext, center: CGPoint, radius: CGFloat, lineWidth: CGFloat) {
        // Distinct Antigravity floating prism/A-arc mark in Google signature blue-green-yellow-red
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setLineWidth(lineWidth)

        let top = CGPoint(x: center.x, y: center.y + radius * 0.85)
        let left = CGPoint(x: center.x - radius * 0.78, y: center.y - radius * 0.72)
        let right = CGPoint(x: center.x + radius * 0.78, y: center.y - radius * 0.72)
        let midCtrl = CGPoint(x: center.x, y: center.y + radius * 0.15)

        // Left leg (Google Blue -> Green)
        ctx.setStrokeColor(NSColor(hex: "#4285F4").cgColor)
        ctx.move(to: left)
        ctx.addQuadCurve(to: top, control: CGPoint(x: center.x - radius * 0.35, y: center.y + radius * 0.2))
        ctx.strokePath()

        // Right leg (Google Red -> Yellow)
        ctx.setStrokeColor(NSColor(hex: "#EA4335").cgColor)
        ctx.move(to: top)
        ctx.addQuadCurve(to: right, control: CGPoint(x: center.x + radius * 0.35, y: center.y + radius * 0.2))
        ctx.strokePath()

        // Inner floating arc (Google Green / Yellow accent)
        ctx.setStrokeColor(NSColor(hex: "#34A853").cgColor)
        ctx.setLineWidth(max(1.2, lineWidth * 0.78))
        ctx.move(to: CGPoint(x: center.x - radius * 0.42, y: center.y - radius * 0.32))
        ctx.addQuadCurve(to: CGPoint(x: center.x + radius * 0.42, y: center.y - radius * 0.32), control: midCtrl)
        ctx.strokePath()

        ctx.restoreGState()
    }

    private func drawFourPointStar(ctx: CGContext, center: CGPoint, radius: CGFloat, color: NSColor) {
        let path = CGMutablePath()
        let inner = radius * 0.24
        path.move(to: CGPoint(x: center.x, y: center.y + radius))
        path.addQuadCurve(to: CGPoint(x: center.x + radius, y: center.y), control: CGPoint(x: center.x + inner, y: center.y + inner))
        path.addQuadCurve(to: CGPoint(x: center.x, y: center.y - radius), control: CGPoint(x: center.x + inner, y: center.y - inner))
        path.addQuadCurve(to: CGPoint(x: center.x - radius, y: center.y), control: CGPoint(x: center.x - inner, y: center.y - inner))
        path.addQuadCurve(to: CGPoint(x: center.x, y: center.y + radius), control: CGPoint(x: center.x - inner, y: center.y + inner))
        path.closeSubpath()
        ctx.setFillColor(color.cgColor)
        ctx.addPath(path)
        ctx.fillPath()
    }

    private func drawClaudeSunburst(ctx: CGContext, center: CGPoint, radius: CGFloat) {
        ctx.saveGState()
        ctx.setStrokeColor(NSColor.white.cgColor)
        ctx.setLineCap(.round)
        let rayCount = 10
        ctx.setLineWidth(max(1.2, radius * 0.22))
        for i in 0..<rayCount {
            let angle = CGFloat(i) * (.pi * 2.0 / CGFloat(rayCount))
            let outerR = (i % 2 == 0) ? radius : radius * 0.78
            let innerR = radius * 0.24
            ctx.move(to: CGPoint(x: center.x + cos(angle) * innerR, y: center.y + sin(angle) * innerR))
            ctx.addLine(to: CGPoint(x: center.x + cos(angle) * outerR, y: center.y + sin(angle) * outerR))
        }
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawOpenAIRosette(ctx: CGContext, center: CGPoint, radius: CGFloat, lineWidth: CGFloat) {
        ctx.saveGState()
        ctx.setStrokeColor(NSColor.white.cgColor)
        ctx.setLineWidth(lineWidth)
        let petalR = radius * 0.48
        let offset = radius * 0.46
        for i in 0..<6 {
            let angle = CGFloat(i) * (.pi / 3.0)
            let px = center.x + cos(angle) * offset
            let py = center.y + sin(angle) * offset
            ctx.strokeEllipse(in: CGRect(x: px - petalR, y: py - petalR, width: petalR * 2, height: petalR * 2))
        }
        ctx.restoreGState()
    }

    private func drawCursorArrow(ctx: CGContext, center: CGPoint, radius: CGFloat) {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: center.x - radius * 0.55, y: center.y + radius * 0.85))
        path.addLine(to: CGPoint(x: center.x + radius * 0.85, y: center.y - radius * 0.05))
        path.addLine(to: CGPoint(x: center.x + radius * 0.10, y: center.y - radius * 0.15))
        path.addLine(to: CGPoint(x: center.x - radius * 0.20, y: center.y - radius * 0.85))
        path.closeSubpath()
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.addPath(path)
        ctx.fillPath()
    }

    private func drawWaveEmblem(ctx: CGContext, center: CGPoint, radius: CGFloat, lineWidth: CGFloat) {
        ctx.saveGState()
        ctx.setStrokeColor(NSColor.white.cgColor)
        ctx.setLineWidth(lineWidth)
        ctx.setLineCap(.round)
        for dy in [-radius * 0.32, radius * 0.32] {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: center.x - radius, y: center.y + dy))
            path.addCurve(
                to: CGPoint(x: center.x + radius, y: center.y + dy),
                control1: CGPoint(x: center.x - radius * 0.35, y: center.y + dy + radius * 0.55),
                control2: CGPoint(x: center.x + radius * 0.35, y: center.y + dy - radius * 0.55)
            )
            ctx.addPath(path)
        }
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawCrescentMoon(ctx: CGContext, center: CGPoint, radius: CGFloat) {
        ctx.saveGState()
        let moon = NSBezierPath()
        moon.appendArc(withCenter: center, radius: radius, startAngle: 35, endAngle: 325, clockwise: false)
        moon.appendArc(
            withCenter: CGPoint(x: center.x + radius * 0.42, y: center.y + radius * 0.12),
            radius: radius * 0.82,
            startAngle: 300,
            endAngle: 60,
            clockwise: true
        )
        moon.close()
        NSColor.white.setFill()
        moon.fill()
        ctx.restoreGState()
    }

    private func drawRouterNodes(ctx: CGContext, center: CGPoint, radius: CGFloat, lineWidth: CGFloat) {
        ctx.saveGState()
        let left = CGPoint(x: center.x - radius * 0.72, y: center.y)
        let topRight = CGPoint(x: center.x + radius * 0.68, y: center.y + radius * 0.58)
        let bottomRight = CGPoint(x: center.x + radius * 0.68, y: center.y - radius * 0.58)
        ctx.setStrokeColor(NSColor.white.cgColor)
        ctx.setLineWidth(lineWidth)
        ctx.setLineCap(.round)
        ctx.move(to: left); ctx.addLine(to: topRight)
        ctx.move(to: left); ctx.addLine(to: bottomRight)
        ctx.strokePath()
        ctx.setFillColor(NSColor.white.cgColor)
        let dotR = radius * 0.28
        for pt in [left, topRight, bottomRight] {
            ctx.fillEllipse(in: CGRect(x: pt.x - dotR, y: pt.y - dotR, width: dotR * 2, height: dotR * 2))
        }
        ctx.restoreGState()
    }

    private func drawRelayBars(ctx: CGContext, center: CGPoint, radius: CGFloat) {
        ctx.saveGState()
        ctx.setFillColor(NSColor.white.cgColor)
        let barW = radius * 1.5
        let barH = max(1.6, radius * 0.34)
        for dy in [-radius * 0.5, 0, radius * 0.5] {
            let r = CGRect(x: center.x - barW / 2, y: center.y + dy - barH / 2, width: barW, height: barH)
            let p = CGPath(roundedRect: r, cornerWidth: barH / 2, cornerHeight: barH / 2, transform: nil)
            ctx.addPath(p)
        }
        ctx.fillPath()
        ctx.restoreGState()
    }

    private func drawCopilotVisor(ctx: CGContext, center: CGPoint, radius: CGFloat, lineWidth: CGFloat) {
        ctx.saveGState()
        let visorRect = CGRect(x: center.x - radius, y: center.y - radius * 0.45, width: radius * 2, height: radius * 0.9)
        let visor = NSBezierPath(roundedRect: visorRect, xRadius: radius * 0.45, yRadius: radius * 0.45)
        NSColor.white.setStroke()
        visor.lineWidth = lineWidth
        visor.stroke()
        let eyeR = radius * 0.16
        NSColor.white.setFill()
        for dx in [-radius * 0.38, radius * 0.38] {
            NSBezierPath(ovalIn: CGRect(x: center.x + dx - eyeR, y: center.y - eyeR, width: eyeR * 2, height: eyeR * 2)).fill()
        }
        ctx.restoreGState()
    }

    private func drawGaugeArc(ctx: CGContext, center: CGPoint, radius: CGFloat, lineWidth: CGFloat) {
        ctx.saveGState()
        ctx.setStrokeColor(NSColor(hex: "#38BDF8").cgColor)
        ctx.setLineWidth(lineWidth)
        ctx.setLineCap(.round)
        ctx.addArc(center: center, radius: radius, startAngle: -.pi * 0.2, endAngle: .pi * 1.2, clockwise: false)
        ctx.strokePath()
        drawFourPointStar(ctx: ctx, center: center, radius: radius * 0.5, color: .white)
        ctx.restoreGState()
    }

    private func drawMonogram(_ text: String, in box: NSRect, size: CGFloat) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size * (text.count > 1 ? 0.38 : 0.50), weight: .bold),
            .foregroundColor: NSColor.white
        ]
        let str = NSAttributedString(string: text, attributes: attrs)
        let strSize = str.size()
        let pt = NSPoint(x: box.midX - strSize.width / 2, y: box.midY - strSize.height / 2)
        str.draw(at: pt)
    }
}

struct BrandIconView: View {
    let brand: BrandIdentity
    var size: CGFloat = 30

    var body: some View {
        Image(nsImage: BrandIconRenderer.shared.cardIcon(for: brand, size: size))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
    }
}

private extension NSColor {
    convenience init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = CGFloat((int >> 16) & 0xFF) / 255.0
        let g = CGFloat((int >> 8) & 0xFF) / 255.0
        let b = CGFloat(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: 1.0)
    }
}
