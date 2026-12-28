#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum IconVariant {
    case light
    case dark
    case tinted
    case macOS
}

func makeColor(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
    CGColor(srgbRed: r, green: g, blue: b, alpha: a)
}

func renderIcon(size: Int, variant: IconVariant) -> NSImage {
    let s = CGFloat(size)
    let image = NSImage(size: NSSize(width: s, height: s))
    image.lockFocus()
    guard let ctx = NSGraphicsContext.current?.cgContext else {
        fatalError("No CGContext")
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    let colorSpace = CGColorSpaceCreateDeviceRGB()

    // Background canvas (macOS uses transparent canvas with an inset rounded squircle)
    let bgRect: CGRect
    if variant == .macOS {
        let inset = s * 0.09765625 // standard macOS icon inset (~100px at 1024)
        bgRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
        let cornerRadius = bgRect.width * 0.2237
        let bgPath = CGPath(roundedRect: bgRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.018), blur: s * 0.036, color: makeColor(0, 0, 0, 0.28))
        ctx.addPath(bgPath)
        ctx.setFillColor(makeColor(0.93, 0.94, 0.96, 1.0))
        ctx.fillPath()
        ctx.restoreGState()
        ctx.addPath(bgPath)
        ctx.clip()
    } else {
        bgRect = CGRect(x: 0, y: 0, width: s, height: s)
    }

    let bgColors: [CGColor]
    switch variant {
    case .light, .macOS:
        bgColors = [makeColor(0.955, 0.958, 0.972, 1.0), makeColor(0.870, 0.882, 0.910, 1.0)]
    case .dark:
        bgColors = [makeColor(0.135, 0.145, 0.170, 1.0), makeColor(0.075, 0.080, 0.098, 1.0)]
    case .tinted:
        bgColors = [makeColor(0.18, 0.18, 0.18, 1.0), makeColor(0.10, 0.10, 0.10, 1.0)]
    }
    if let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors as CFArray, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            bgGradient,
            start: CGPoint(x: bgRect.midX, y: bgRect.maxY),
            end: CGPoint(x: bgRect.midX, y: bgRect.minY),
            options: []
        )
    }

    // Subtle hairline border for macOS tile
    if variant == .macOS {
        let cornerRadius = bgRect.width * 0.2237
        let borderPath = CGPath(roundedRect: bgRect.insetBy(dx: s * 0.002, dy: s * 0.002), cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
        ctx.addPath(borderPath)
        ctx.setStrokeColor(makeColor(1, 1, 1, 0.65))
        ctx.setLineWidth(s * 0.004)
        ctx.strokePath()
    }

    // Document geometry inside bgRect
    let docWidth = bgRect.width * 0.62
    let docHeight = bgRect.height * 0.74
    let docX = bgRect.midX - docWidth / 2
    let docY = bgRect.midY - docHeight / 2
    let fold = docWidth * 0.285
    let cornerR = docWidth * 0.072

    // Build dog-eared document path (flipped macOS coordinates: y increases upward)
    let left = docX
    let right = docX + docWidth
    let bottom = docY
    let top = docY + docHeight

    func makeDocumentPath() -> CGMutablePath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: left + cornerR, y: top))
        p.addLine(to: CGPoint(x: right - fold, y: top))
        p.addLine(to: CGPoint(x: right, y: top - fold))
        p.addLine(to: CGPoint(x: right, y: bottom + cornerR))
        p.addArc(tangent1End: CGPoint(x: right, y: bottom), tangent2End: CGPoint(x: right - cornerR, y: bottom), radius: cornerR)
        p.addLine(to: CGPoint(x: left + cornerR, y: bottom))
        p.addArc(tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: left, y: bottom + cornerR), radius: cornerR)
        p.addLine(to: CGPoint(x: left, y: top - cornerR))
        p.addArc(tangent1End: CGPoint(x: left, y: top), tangent2End: CGPoint(x: left + cornerR, y: top), radius: cornerR)
        p.closeSubpath()
        return p
    }

    let docPath = makeDocumentPath()

    // Document drop shadow
    ctx.saveGState()
    let shadowAlpha: CGFloat = (variant == .light || variant == .macOS) ? 0.16 : 0.45
    ctx.setShadow(
        offset: CGSize(width: 0, height: -bgRect.height * 0.022),
        blur: bgRect.height * 0.055,
        color: makeColor(0.05, 0.07, 0.12, shadowAlpha)
    )
    ctx.addPath(docPath)
    switch variant {
    case .light, .macOS:
        ctx.setFillColor(makeColor(1.0, 1.0, 1.0, 1.0))
    case .dark:
        ctx.setFillColor(makeColor(0.185, 0.198, 0.232, 1.0))
    case .tinted:
        ctx.setFillColor(makeColor(0.88, 0.88, 0.88, 1.0))
    }
    ctx.fillPath()
    ctx.restoreGState()

    // Document fill gradient + clip
    ctx.saveGState()
    ctx.addPath(docPath)
    ctx.clip()

    let paperColors: [CGColor]
    switch variant {
    case .light, .macOS:
        paperColors = [makeColor(1.0, 1.0, 1.0, 1.0), makeColor(0.972, 0.975, 0.984, 1.0)]
    case .dark:
        paperColors = [makeColor(0.215, 0.230, 0.268, 1.0), makeColor(0.155, 0.167, 0.198, 1.0)]
    case .tinted:
        paperColors = [makeColor(0.92, 0.92, 0.92, 1.0), makeColor(0.80, 0.80, 0.80, 1.0)]
    }
    if let paperGradient = CGGradient(colorsSpace: colorSpace, colors: paperColors as CFArray, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            paperGradient,
            start: CGPoint(x: docX, y: top),
            end: CGPoint(x: docX, y: bottom),
            options: []
        )
    }

    // Minimalist subtle JSON brace / code lines in upper-middle body
    let lineColor: CGColor
    switch variant {
    case .light, .macOS:
        lineColor = makeColor(0.76, 0.785, 0.835, 1.0)
    case .dark:
        lineColor = makeColor(0.36, 0.39, 0.45, 1.0)
    case .tinted:
        lineColor = makeColor(0.50, 0.50, 0.50, 1.0)
    }
    let lineH = docHeight * 0.028
    let lineX = left + docWidth * 0.145
    let lineSpecs: [(yFrac: CGFloat, wFrac: CGFloat, indent: CGFloat)] = [
        (0.71, 0.30, 0.00),
        (0.625, 0.52, 0.06),
        (0.54, 0.44, 0.06),
        (0.455, 0.36, 0.00)
    ]
    ctx.setFillColor(lineColor)
    for spec in lineSpecs {
        let rect = CGRect(
            x: lineX + docWidth * spec.indent,
            y: bottom + docHeight * spec.yFrac,
            width: docWidth * spec.wFrac,
            height: lineH
        )
        let p = CGPath(roundedRect: rect, cornerWidth: lineH / 2, cornerHeight: lineH / 2, transform: nil)
        ctx.addPath(p)
        ctx.fillPath()
    }

    // Bottom crisp dark label band across the bottom of the document for ".json"
    let bandHeight = docHeight * 0.315
    let bandRect = CGRect(x: left, y: bottom, width: docWidth, height: bandHeight)
    switch variant {
    case .light, .macOS:
        ctx.setFillColor(makeColor(0.115, 0.135, 0.180, 1.0))
    case .dark:
        ctx.setFillColor(makeColor(0.085, 0.095, 0.120, 1.0))
    case .tinted:
        ctx.setFillColor(makeColor(0.14, 0.14, 0.14, 1.0))
    }
    ctx.fill(bandRect)

    // Top subtle divider line above band
    ctx.setFillColor(makeColor(1, 1, 1, variant == .dark ? 0.12 : 0.08))
    ctx.fill(CGRect(x: left, y: bottom + bandHeight - max(1, s * 0.002), width: docWidth, height: max(1, s * 0.002)))

    // Dog-ear shadow cast onto paper
    let foldShadowPath = CGMutablePath()
    foldShadowPath.move(to: CGPoint(x: right - fold, y: top - fold))
    foldShadowPath.addLine(to: CGPoint(x: right, y: top - fold))
    foldShadowPath.addLine(to: CGPoint(x: right, y: top - fold - fold * 0.24))
    foldShadowPath.closeSubpath()
    ctx.addPath(foldShadowPath)
    ctx.setFillColor(makeColor(0, 0, 0, variant == .dark ? 0.28 : 0.09))
    ctx.fillPath()

    // Dog-ear folded corner flap
    let foldCornerR = fold * 0.14
    let foldPath = CGMutablePath()
    foldPath.move(to: CGPoint(x: right - fold, y: top))
    foldPath.addLine(to: CGPoint(x: right - fold, y: top - fold + foldCornerR))
    foldPath.addArc(
        tangent1End: CGPoint(x: right - fold, y: top - fold),
        tangent2End: CGPoint(x: right - fold + foldCornerR, y: top - fold),
        radius: foldCornerR
    )
    foldPath.addLine(to: CGPoint(x: right, y: top - fold))
    foldPath.closeSubpath()

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: -bgRect.width * 0.006, height: -bgRect.height * 0.008),
        blur: bgRect.width * 0.018,
        color: makeColor(0, 0, 0, variant == .dark ? 0.42 : 0.14)
    )
    ctx.addPath(foldPath)
    switch variant {
    case .light, .macOS:
        ctx.setFillColor(makeColor(0.885, 0.898, 0.925, 1.0))
    case .dark:
        ctx.setFillColor(makeColor(0.285, 0.305, 0.355, 1.0))
    case .tinted:
        ctx.setFillColor(makeColor(0.68, 0.68, 0.68, 1.0))
    }
    ctx.fillPath()
    ctx.restoreGState()

    // Crisp ".json" monospace typography centered across bottom band
    let fontSize = docWidth * 0.245
    let monoFont = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .bold)
    let textColor: NSColor
    switch variant {
    case .light, .macOS:
        textColor = NSColor(srgbRed: 0.975, green: 0.980, blue: 0.992, alpha: 1.0)
    case .dark:
        textColor = NSColor(srgbRed: 0.940, green: 0.955, blue: 0.985, alpha: 1.0)
    case .tinted:
        textColor = NSColor(srgbRed: 0.95, green: 0.95, blue: 0.95, alpha: 1.0)
    }

    let attrs: [NSAttributedString.Key: Any] = [
        .font: monoFont,
        .foregroundColor: textColor,
        .kern: -fontSize * 0.03
    ]
    let label = NSAttributedString(string: ".json", attributes: attrs)
    let textSize = label.size()
    let textOrigin = CGPoint(
        x: bandRect.midX - textSize.width / 2,
        y: bandRect.midY - textSize.height / 2 + fontSize * 0.09
    )
    label.draw(at: textOrigin)

    ctx.restoreGState()

    // Crisp document outer hairline stroke
    ctx.addPath(docPath)
    switch variant {
    case .light, .macOS:
        ctx.setStrokeColor(makeColor(0.12, 0.14, 0.18, 0.10))
    case .dark:
        ctx.setStrokeColor(makeColor(1, 1, 1, 0.12))
    case .tinted:
        ctx.setStrokeColor(makeColor(1, 1, 1, 0.20))
    }
    ctx.setLineWidth(max(1, bgRect.width * 0.004))
    ctx.strokePath()

    image.unlockFocus()
    return image
}

func savePNG(_ image: NSImage, to url: URL, pixelSize: Int, opaque: Bool) throws {
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    let bitmapInfo: UInt32 = opaque
        ? CGImageAlphaInfo.noneSkipLast.rawValue
        : CGImageAlphaInfo.premultipliedLast.rawValue
    guard let ctx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: bitmapInfo
    ) else {
        fatalError("Failed to create CGContext")
    }

    let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    image.draw(in: NSRect(x: 0, y: 0, width: pixelSize, height: pixelSize))
    NSGraphicsContext.restoreGraphicsState()

    guard let cgImage = ctx.makeImage(),
          let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fatalError("Failed to create PNG destination")
    }
    CGImageDestinationAddImage(dest, cgImage, nil)
    guard CGImageDestinationFinalize(dest) else {
        fatalError("Failed to write PNG")
    }
}

let args = CommandLine.arguments
let outDir = URL(fileURLWithPath: args.count > 1 ? args[1] : "App/Assets.xcassets/AppIcon.appiconset")
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let light1024 = renderIcon(size: 1024, variant: .light)
let dark1024 = renderIcon(size: 1024, variant: .dark)
let tinted1024 = renderIcon(size: 1024, variant: .tinted)
let mac1024 = renderIcon(size: 1024, variant: .macOS)

try savePNG(light1024, to: outDir.appendingPathComponent("AppIcon-iOS-Light.png"), pixelSize: 1024, opaque: true)
try savePNG(dark1024, to: outDir.appendingPathComponent("AppIcon-iOS-Dark.png"), pixelSize: 1024, opaque: true)
try savePNG(tinted1024, to: outDir.appendingPathComponent("AppIcon-iOS-Tinted.png"), pixelSize: 1024, opaque: true)

let macSizes: [(size: Int, scale: Int, filename: String)] = [
    (16, 1, "AppIcon-mac-16.png"),
    (16, 2, "AppIcon-mac-32.png"),
    (32, 1, "AppIcon-mac-32-1x.png"),
    (32, 2, "AppIcon-mac-64.png"),
    (128, 1, "AppIcon-mac-128.png"),
    (128, 2, "AppIcon-mac-256.png"),
    (256, 1, "AppIcon-mac-256-1x.png"),
    (256, 2, "AppIcon-mac-512.png"),
    (512, 1, "AppIcon-mac-512-1x.png"),
    (512, 2, "AppIcon-mac-1024.png"),
]

for item in macSizes {
    let px = item.size * item.scale
    try savePNG(mac1024, to: outDir.appendingPathComponent(item.filename), pixelSize: px, opaque: false)
}

let contentsJSON = """
{
  "images" : [
    {
      "filename" : "AppIcon-iOS-Light.png",
      "idiom" : "universal",
      "platform" : "ios",
      "size" : "1024x1024"
    },
    {
      "appearances" : [
        {
          "appearance" : "luminosity",
          "value" : "dark"
        }
      ],
      "filename" : "AppIcon-iOS-Dark.png",
      "idiom" : "universal",
      "platform" : "ios",
      "size" : "1024x1024"
    },
    {
      "appearances" : [
        {
          "appearance" : "luminosity",
          "value" : "tinted"
        }
      ],
      "filename" : "AppIcon-iOS-Tinted.png",
      "idiom" : "universal",
      "platform" : "ios",
      "size" : "1024x1024"
    },
    {
      "filename" : "AppIcon-mac-16.png",
      "idiom" : "mac",
      "scale" : "1x",
      "size" : "16x16"
    },
    {
      "filename" : "AppIcon-mac-32.png",
      "idiom" : "mac",
      "scale" : "2x",
      "size" : "16x16"
    },
    {
      "filename" : "AppIcon-mac-32-1x.png",
      "idiom" : "mac",
      "scale" : "1x",
      "size" : "32x32"
    },
    {
      "filename" : "AppIcon-mac-64.png",
      "idiom" : "mac",
      "scale" : "2x",
      "size" : "32x32"
    },
    {
      "filename" : "AppIcon-mac-128.png",
      "idiom" : "mac",
      "scale" : "1x",
      "size" : "128x128"
    },
    {
      "filename" : "AppIcon-mac-256.png",
      "idiom" : "mac",
      "scale" : "2x",
      "size" : "128x128"
    },
    {
      "filename" : "AppIcon-mac-256-1x.png",
      "idiom" : "mac",
      "scale" : "1x",
      "size" : "256x256"
    },
    {
      "filename" : "AppIcon-mac-512.png",
      "idiom" : "mac",
      "scale" : "2x",
      "size" : "256x256"
    },
    {
      "filename" : "AppIcon-mac-512-1x.png",
      "idiom" : "mac",
      "scale" : "1x",
      "size" : "512x512"
    },
    {
      "filename" : "AppIcon-mac-1024.png",
      "idiom" : "mac",
      "scale" : "2x",
      "size" : "512x512"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
"""
try contentsJSON.write(to: outDir.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
print("Generated AppIcon assets in \(outDir.path)")
