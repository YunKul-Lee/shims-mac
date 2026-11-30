#!/usr/bin/env swift
// Shims 앱 아이콘을 그린다: 짙은 파랑 배경 + 45° 기울인 살구색 반창고.
// 색·모양을 바꾸면 이 스크립트를 다시 실행한다.
//
//     swift scripts/make-app-icon.swift
//
// Sources/Shims/Assets.xcassets/AppIcon.appiconset에 크기별 PNG와 Contents.json을 쓴다.
import AppKit

func hex(_ v: Int) -> NSColor {
    NSColor(srgbRed: CGFloat((v >> 16) & 0xff) / 255, green: CGFloat((v >> 8) & 0xff) / 255,
            blue: CGFloat(v & 0xff) / 255, alpha: 1)
}

/// 1024px 아이콘: 둥근 사각형 배경 + 45° 기울인 반창고(밴드·가운데 패드·구멍을 직접 그림).
func renderBandageIcon(background: NSColor, band: NSColor, pad: NSColor, hole: NSColor, to path: String) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    // macOS 아이콘 격자: 824×824, 모서리 반경 약 185, 아래쪽 그림자
    let body = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowOffset = NSSize(width: 0, height: -10)
    shadow.shadowBlurRadius = 24
    shadow.set()
    background.setFill()
    body.fill()
    NSGraphicsContext.restoreGraphicsState()
    // 위쪽을 살짝 밝게
    NSGradient(starting: background.blended(withFraction: 0.12, of: .white)!, ending: background)!
        .draw(in: body, angle: -90)

    // 반창고: 가운데 기준으로 45° 회전
    let transform = NSAffineTransform()
    transform.translateX(by: 512, yBy: 512)
    transform.rotate(byDegrees: 45)
    transform.concat()

    let length: CGFloat = 760, width: CGFloat = 250
    // 밴드 그림자 (배경에서 살짝 뜨게)
    NSGraphicsContext.saveGraphicsState()
    let bandShadow = NSShadow()
    bandShadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
    bandShadow.shadowOffset = NSSize(width: 8, height: -8)
    bandShadow.shadowBlurRadius = 18
    bandShadow.set()
    band.setFill()
    NSBezierPath(roundedRect: NSRect(x: -length / 2, y: -width / 2, width: length, height: width),
                 xRadius: width / 2, yRadius: width / 2).fill()
    NSGraphicsContext.restoreGraphicsState()

    // 가운데 패드
    let padW: CGFloat = 240, padH: CGFloat = 178
    pad.setFill()
    NSBezierPath(roundedRect: NSRect(x: -padW / 2, y: -padH / 2, width: padW, height: padH),
                 xRadius: 34, yRadius: 34).fill()

    // 밴드 양쪽 구멍 (2줄 × 2개씩)
    hole.setFill()
    let r: CGFloat = 17
    for side: CGFloat in [-1, 1] {
        for dx: CGFloat in [180, 245] {
            for dy: CGFloat in [-42, 42] {
                NSBezierPath(ovalIn: NSRect(x: side * dx - r, y: dy - r, width: r * 2, height: r * 2)).fill()
            }
        }
    }

    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

let iconSet = "Sources/Shims/Assets.xcassets/AppIcon.appiconset"
try! FileManager.default.createDirectory(atPath: iconSet, withIntermediateDirectories: true)
let master = iconSet + "/icon_1024.png"
renderBandageIcon(
    background: hex(0x2456A6), band: hex(0xE8B98A), pad: hex(0xF5DCC0), hole: hex(0xC9935F), to: master
)

// macOS 아이콘 크기: 16·32·128·256·512 pt, 각각 1x·2x
var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        if pixels == 1024 {
            try? FileManager.default.removeItem(atPath: iconSet + "/" + name)
            try! FileManager.default.copyItem(atPath: master, toPath: iconSet + "/" + name)
        } else {
            let sips = Process()
            sips.executableURL = URL(fileURLWithPath: "/usr/bin/sips")
            sips.arguments = ["-z", "\(pixels)", "\(pixels)", master, "--out", iconSet + "/" + name]
            sips.standardOutput = FileHandle.nullDevice
            try! sips.run()
            sips.waitUntilExit()
        }
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
try! FileManager.default.removeItem(atPath: master)

let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
let json = try! JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
try! json.write(to: URL(fileURLWithPath: iconSet + "/Contents.json"))
let catalog: [String: Any] = ["info": ["author": "xcode", "version": 1]]
try! JSONSerialization.data(withJSONObject: catalog, options: [.prettyPrinted, .sortedKeys])
    .write(to: URL(fileURLWithPath: "Sources/Shims/Assets.xcassets/Contents.json"))
print("wrote \(iconSet)")
