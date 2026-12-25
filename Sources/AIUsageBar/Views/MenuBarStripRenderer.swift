import AppKit
import SwiftUI
import AIUsageCore

/// Renders multiple AI provider icons and their live metrics side-by-side into a single
/// crisp Retina NSImage so macOS MenuBarExtra displays every selected AI app reliably.
@MainActor
enum MenuBarStripRenderer {
    static func render(
        items: [MenuBarProviderItem],
        isCompactMode: Bool,
        fallbackBrand: BrandIdentity,
        fallbackText: String,
        fallbackAlert: UsageAlertLevel,
        isDarkMode: Bool
    ) -> NSImage {
        let height: CGFloat = 20
        let iconSize: CGFloat = 15.5

        // In multi-app mode, if user unchecked EVERY item from the menu bar,
        // show ONLY the clean AIUsageBar icon (no stale provider icon or numbers).
        if !isCompactMode && items.isEmpty {
            let icon = BrandIconRenderer.shared.menuBarIcon(for: .generic, alertLevel: .normal)
            let img = NSImage(size: NSSize(width: iconSize + 4, height: height), flipped: false) { _ in
                NSGraphicsContext.current?.imageInterpolation = .high
                icon.draw(in: NSRect(x: 2, y: (height - iconSize) / 2.0, width: iconSize, height: iconSize))
                return true
            }
            img.isTemplate = false
            return img
        }

        let displayItems: [MenuBarProviderItem]
        if isCompactMode {
            displayItems = [
                MenuBarProviderItem(
                    id: "compact",
                    name: fallbackBrand.displayName,
                    brand: fallbackBrand,
                    valueText: fallbackText,
                    alertLevel: fallbackAlert
                )
            ]
        } else {
            displayItems = items
        }

        let iconTextGap: CGFloat = 3.5
        let itemSpacing: CGFloat = 9.0
        let horizontalPad: CGFloat = 2.0

        let textColor: NSColor = isDarkMode
            ? NSColor.white.withAlphaComponent(0.95)
            : NSColor.black.withAlphaComponent(0.88)
        let separatorColor: NSColor = isDarkMode
            ? NSColor.white.withAlphaComponent(0.22)
            : NSColor.black.withAlphaComponent(0.18)

        let baseFont = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: baseFont,
            .foregroundColor: textColor
        ]

        struct MeasuredItem {
            let icon: NSImage
            let label: NSAttributedString
            let textSize: NSSize
            let width: CGFloat
        }

        var measured: [MeasuredItem] = []
        var totalWidth: CGFloat = horizontalPad * 2

        for (idx, item) in displayItems.enumerated() {
            let icon = BrandIconRenderer.shared.menuBarIcon(for: item.brand, alertLevel: item.alertLevel)
            let itemAttrs: [NSAttributedString.Key: Any]
            if item.alertLevel == .critical {
                itemAttrs = [.font: baseFont, .foregroundColor: NSColor.systemRed]
            } else if item.alertLevel == .warning {
                itemAttrs = [.font: baseFont, .foregroundColor: NSColor.systemOrange]
            } else {
                itemAttrs = attrs
            }
            let attrStr = NSAttributedString(string: item.valueText, attributes: itemAttrs)
            let size = attrStr.size()
            let w = iconSize + iconTextGap + ceil(size.width)
            measured.append(MeasuredItem(icon: icon, label: attrStr, textSize: size, width: w))
            totalWidth += w
            if idx < displayItems.count - 1 {
                totalWidth += itemSpacing
            }
        }

        let image = NSImage(size: NSSize(width: max(22, ceil(totalWidth)), height: height), flipped: false) { _ in
            NSGraphicsContext.current?.imageInterpolation = .high
            var x = horizontalPad

            for (idx, m) in measured.enumerated() {
                let iconY = (height - iconSize) / 2.0
                m.icon.draw(in: NSRect(x: x, y: iconY, width: iconSize, height: iconSize))
                x += iconSize + iconTextGap

                let textY = (height - m.textSize.height) / 2.0 - 0.5
                m.label.draw(at: NSPoint(x: x, y: textY))
                x += ceil(m.textSize.width)

                if idx < measured.count - 1 {
                    let sepX = x + itemSpacing / 2.0
                    separatorColor.setFill()
                    let sepRect = NSRect(x: sepX - 0.5, y: 5.5, width: 1.0, height: height - 11.0)
                    NSBezierPath(roundedRect: sepRect, xRadius: 0.5, yRadius: 0.5).fill()
                    x += itemSpacing
                }
            }
            return true
        }
        image.isTemplate = false
        return image
    }
}
