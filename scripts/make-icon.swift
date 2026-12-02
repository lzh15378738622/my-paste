// 生成 Paste App 图标(Big Sur+ squircle 风格):蓝色渐变底 + 剪贴板历史堆叠卡片。
// 用法:swift scripts/make-icon.swift   (从仓库根目录运行)
// 产物:build/icon_1024.png(预览用)、Resources/AppIcon.icns(构建注入)
import AppKit
import CoreGraphics

let size = 1024

func makeContext(_ w: Int, _ h: Int) -> CGContext {
    CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
}

let ctx = makeContext(size, size)

func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func srgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: r, green: g, blue: b, alpha: a)
}

// 1. squircle 背景 + 蓝色对角渐变
ctx.saveGState()
ctx.addPath(rounded(CGRect(x: 0, y: 0, width: size, height: size), 232))
ctx.clip()
let gradient = CGGradient(
    colorsSpace: nil,
    colors: [srgb(0.30, 0.55, 0.98), srgb(0.12, 0.31, 0.86)] as CFArray,
    locations: [0, 1]
)!
ctx.drawLinearGradient(
    gradient,
    start: CGPoint(x: 0, y: CGFloat(size)),
    end: CGPoint(x: CGFloat(size), y: 0),
    options: []
)
// 顶部柔和高光
let glow = CGGradient(
    colorsSpace: nil,
    colors: [srgb(1, 1, 1, 0.22), srgb(1, 1, 1, 0)] as CFArray,
    locations: [0, 1]
)!
ctx.drawLinearGradient(
    glow,
    start: CGPoint(x: 0, y: CGFloat(size)),
    end: CGPoint(x: 0, y: CGFloat(size) * 0.45),
    options: []
)
ctx.restoreGState()

// 2. 后面两张错位的半透明卡片(历史堆叠意象)
ctx.setFillColor(srgb(1, 1, 1, 0.22))
ctx.addPath(rounded(CGRect(x: 286, y: 352, width: 424, height: 448), 52))
ctx.fillPath()
ctx.setFillColor(srgb(1, 1, 1, 0.42))
ctx.addPath(rounded(CGRect(x: 262, y: 324, width: 424, height: 448), 52))
ctx.fillPath()

// 3. 前景白色剪贴板卡片(带投影)
let cardRect = CGRect(x: 238, y: 296, width: 424, height: 448)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -16), blur: 44, color: srgb(0.04, 0.12, 0.35, 0.38))
ctx.setFillColor(srgb(1, 1, 1))
ctx.addPath(rounded(cardRect, 52))
ctx.fillPath()
ctx.restoreGState()

// 4. 剪贴板顶部夹子
ctx.setFillColor(srgb(0.80, 0.85, 0.92))
ctx.addPath(rounded(CGRect(x: cardRect.midX - 52, y: cardRect.maxY - 30, width: 104, height: 62), 20))
ctx.fillPath()
ctx.setFillColor(srgb(0.92, 0.95, 0.98))
ctx.addPath(rounded(CGRect(x: cardRect.midX - 40, y: cardRect.maxY - 22, width: 80, height: 40), 14))
ctx.fillPath()

// 5. 三条内容行(圆角条),首行带高亮点(当前选中项)
let barColor = srgb(0.56, 0.63, 0.76)
for (i, w) in [252.0, 190.0, 224.0].enumerated() {
    let y = cardRect.maxY - 128 - CGFloat(i) * 84
    ctx.setFillColor(barColor)
    ctx.addPath(rounded(CGRect(x: cardRect.minX + 62, y: y, width: CGFloat(w), height: 40), 20))
    ctx.fillPath()
}
ctx.setFillColor(srgb(0.16, 0.44, 0.96))
ctx.fillEllipse(in: CGRect(x: cardRect.minX + 28, y: cardRect.maxY - 128 + 7, width: 26, height: 26))

guard let fullImage = ctx.makeImage() else { fatalError("渲染失败") }

// 6. 导出 1024 预览 + iconset 全尺寸
let fm = FileManager.default
try! fm.createDirectory(atPath: "build/AppIcon.iconset", withIntermediateDirectories: true)

func writePNG(_ image: CGImage, _ path: String) {
    let rep = NSBitmapImageRep(cgImage: image)
    let png = rep.representation(using: .png, properties: [:])!
    try! png.write(to: URL(fileURLWithPath: path))
}

func scaled(_ px: Int) -> CGImage {
    let c = makeContext(px, px)
    c.interpolationQuality = .high
    c.draw(fullImage, in: CGRect(x: 0, y: 0, width: px, height: px))
    return c.makeImage()!
}

writePNG(fullImage, "build/icon_1024.png")
let entries: [(String, Int)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
]
for (name, px) in entries {
    writePNG(scaled(px), "build/AppIcon.iconset/\(name)")
}

// 7. iconutil 生成 icns 到 Resources/
let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", "build/AppIcon.iconset", "-o", "Resources/AppIcon.icns"]
try! fm.createDirectory(atPath: "Resources", withIntermediateDirectories: true)
try! task.run()
task.waitUntilExit()
print("icon 生成完毕: build/icon_1024.png + Resources/AppIcon.icns (exit=\(task.terminationStatus))")
