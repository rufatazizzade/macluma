#!/usr/bin/env swift
import AppKit
import CoreGraphics

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon.swift <output.icns>\n", stderr)
    exit(1)
}

let outputFile = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: outputFile.deletingLastPathComponent(), withIntermediateDirectories: true)

// Standard PNG-backed ICNS OSType chunks supported by all modern macOS versions
let specs: [(chunkType: String, size: Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("icp6", 64),
    ("ic07", 128),
    ("ic08", 256),
    ("ic09", 512),
    ("ic10", 1024),
    ("ic11", 32),
    ("ic12", 64),
    ("ic13", 256),
    ("ic14", 512)
]

func renderIcon(size: Int) -> Data? {
    let s = CGFloat(size)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    let inset = s * 0.08
    let cardRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = cardRect.width * 0.22
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.clip()

    // Background gradient (deep midnight indigo to vibrant cyan-teal)
    let bgColors = [
        CGColor(red: 0.06, green: 0.09, blue: 0.24, alpha: 1.0),
        CGColor(red: 0.11, green: 0.27, blue: 0.56, alpha: 1.0),
        CGColor(red: 0.12, green: 0.67, blue: 0.68, alpha: 1.0)
    ] as CFArray
    if let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(
            bgGrad,
            start: CGPoint(x: cardRect.minX, y: cardRect.minY),
            end: CGPoint(x: cardRect.maxX, y: cardRect.maxY),
            options: []
        )
    }

    // Soft aurora glow
    let glowColors = [
        CGColor(red: 0.45, green: 0.95, blue: 0.85, alpha: 0.45),
        CGColor(red: 0.45, green: 0.95, blue: 0.85, alpha: 0.0)
    ] as CFArray
    if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            glow,
            startCenter: CGPoint(x: s * 0.68, y: s * 0.72),
            startRadius: 0,
            endCenter: CGPoint(x: s * 0.68, y: s * 0.72),
            endRadius: s * 0.42,
            options: []
        )
    }

    // Stylized mountain / wallpaper horizon wave
    let wave = CGMutablePath()
    wave.move(to: CGPoint(x: cardRect.minX, y: cardRect.minY))
    wave.addLine(to: CGPoint(x: cardRect.minX, y: s * 0.36))
    wave.addCurve(
        to: CGPoint(x: s * 0.54, y: s * 0.42),
        control1: CGPoint(x: s * 0.24, y: s * 0.52),
        control2: CGPoint(x: s * 0.38, y: s * 0.32)
    )
    wave.addCurve(
        to: CGPoint(x: cardRect.maxX, y: s * 0.30),
        control1: CGPoint(x: s * 0.70, y: s * 0.52),
        control2: CGPoint(x: s * 0.82, y: s * 0.40)
    )
    wave.addLine(to: CGPoint(x: cardRect.maxX, y: cardRect.minY))
    wave.closeSubpath()

    ctx.setFillColor(CGColor(red: 0.04, green: 0.08, blue: 0.18, alpha: 0.55))
    ctx.addPath(wave)
    ctx.fillPath()

    // Crisp play triangle emblem in center
    let triSize = s * 0.26
    let cx = s * 0.52
    let cy = s * 0.53
    let playPath = CGMutablePath()
    playPath.move(to: CGPoint(x: cx - triSize * 0.48, y: cy + triSize * 0.56))
    playPath.addLine(to: CGPoint(x: cx + triSize * 0.62, y: cy))
    playPath.addLine(to: CGPoint(x: cx - triSize * 0.48, y: cy - triSize * 0.56))
    playPath.closeSubpath()

    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.015), blur: s * 0.05, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.35))
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.96))
    ctx.addPath(playPath)
    ctx.fillPath()

    ctx.restoreGState()

    // Subtle glass border
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.22))
    ctx.setLineWidth(max(1.0, s * 0.012))
    ctx.addPath(cardPath)
    ctx.strokePath()

    guard let image = ctx.makeImage() else { return nil }
    let rep = NSBitmapImageRep(cgImage: image)
    return rep.representation(using: .png, properties: [:])
}

func appendBigEndianUInt32(_ value: UInt32, to data: inout Data) {
    var big = value.bigEndian
    withUnsafeBytes(of: &big) { data.append(contentsOf: $0) }
}

var body = Data()
var cache: [Int: Data] = [:]

for spec in specs {
    let pngData: Data
    if let cached = cache[spec.size] {
        pngData = cached
    } else if let rendered = renderIcon(size: spec.size) {
        cache[spec.size] = rendered
        pngData = rendered
    } else {
        continue
    }

    body.append(contentsOf: spec.chunkType.utf8)
    appendBigEndianUInt32(UInt32(8 + pngData.count), to: &body)
    body.append(pngData)
}

var icns = Data()
icns.append(contentsOf: "icns".utf8)
appendBigEndianUInt32(UInt32(8 + body.count), to: &icns)
icns.append(body)

try icns.write(to: outputFile, options: .atomic)
