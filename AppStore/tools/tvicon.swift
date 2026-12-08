// Dessine l'icône Apple TV (en couches) et les images Top Shelf de RustMusic, d'après l'icône iOS :
// le casque (Phosphor « headphones », plein) en dégradé vert sur un fond presque noir.
//
//     swift AppStore/tools/tvicon.swift
//
// Écrit dans RustMusic/Assets.xcassets/App Icon & Top Shelf Image.brandassets :
// - App Icon (400 × 240, @1x et @2x) et App Icon - App Store (1280 × 768) : trois couches, le fond
//   (Back), un halo (Middle) et le casque (Front), que tvOS décale au survol (effet de relief) ;
// - Top Shelf Image (1920 × 720) et Top Shelf Image Wide (2320 × 720), @1x et @2x : le casque et
//   « RustMusic » (police Sora du projet).

import AppKit
import CoreText
import Foundation

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let brand = root.appendingPathComponent("RustMusic/Assets.xcassets/App Icon & Top Shelf Image.brandassets")
let soraURL = root.appendingPathComponent("RustMusic/Resources/Fonts/Sora.ttf")

// MARK: - Couleurs (relevées sur l'icône iOS)

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: a)
}
let bgCenter = rgb(0x131c18)
let bgEdge = rgb(0x040706)
let greenTop = rgb(0x4ade80)
let greenBottom = rgb(0x16a34a)

// MARK: - Le casque (tracé SVG de Phosphor, viewBox 256)

let headphonesSVG = "M232,128v56a24,24 0,0 1,-24 24h-16a24,24 0,0 1,-24 -24v-40a24,24 0,0 1,24 -24h23.65A87.71,87.71 0,0 0,128.68 40H128a88,88 0,0 0,-87.64 80H64a24,24 0,0 1,24 24v40a24,24 0,0 1,-24 24H48a24,24 0,0 1,-24 -24v-56a104.11,104.11 0,0 1,177.89 -73.34A103.4,103.4 0,0 1,232 128Z"

/// Un tracé SVG (M, L, H, V, A, Z, en absolu ou relatif) en CGPath, dans le repère du SVG (y vers le bas).
func svgPath(_ d: String) -> CGPath {
    var tokens: [String] = []
    var current = ""
    for ch in d {
        if ch.isLetter {
            if !current.isEmpty { tokens.append(current); current = "" }
            tokens.append(String(ch))
        } else if ch == "," || ch == " " {
            if !current.isEmpty { tokens.append(current); current = "" }
        } else if ch == "-" && !current.isEmpty && !current.hasSuffix("e") {
            tokens.append(current); current = "-"
        } else {
            current.append(ch)
        }
    }
    if !current.isEmpty { tokens.append(current) }

    let path = CGMutablePath()
    var i = 0
    var cmd = "M"
    var p = CGPoint.zero
    var start = CGPoint.zero
    func num() -> CGFloat { defer { i += 1 }; return CGFloat(Double(tokens[i])!) }
    while i < tokens.count {
        if Double(tokens[i]) == nil { cmd = tokens[i]; i += 1; if cmd == "Z" || cmd == "z" { path.closeSubpath(); p = start; continue } }
        let rel = cmd == cmd.lowercased()
        switch cmd.uppercased() {
        case "M":
            let x = num(), y = num()
            p = rel ? CGPoint(x: p.x + x, y: p.y + y) : CGPoint(x: x, y: y)
            start = p
            path.move(to: p)
            cmd = rel ? "l" : "L"
        case "L":
            let x = num(), y = num()
            p = rel ? CGPoint(x: p.x + x, y: p.y + y) : CGPoint(x: x, y: y)
            path.addLine(to: p)
        case "H":
            let x = num(); p.x = rel ? p.x + x : x; path.addLine(to: p)
        case "V":
            let y = num(); p.y = rel ? p.y + y : y; path.addLine(to: p)
        case "A":
            let rx = num(), ry = num(), rot = num(), large = num() != 0, sweep = num() != 0
            let x = num(), y = num()
            let end = rel ? CGPoint(x: p.x + x, y: p.y + y) : CGPoint(x: x, y: y)
            addArc(path, from: p, to: end, rx: rx, ry: ry, rotation: rot, large: large, sweep: sweep)
            p = end
        default:
            fatalError("Commande SVG non gérée : \(cmd)")
        }
    }
    return path
}

/// Arc elliptique SVG (paramétrage par les extrémités) en courbes de Bézier.
func addArc(_ path: CGMutablePath, from p0: CGPoint, to p1: CGPoint, rx: CGFloat, ry: CGFloat, rotation: CGFloat, large: Bool, sweep: Bool) {
    var rx = abs(rx), ry = abs(ry)
    let phi = rotation * .pi / 180
    let cosP = cos(phi), sinP = sin(phi)
    let dx = (p0.x - p1.x) / 2, dy = (p0.y - p1.y) / 2
    let x1 = cosP * dx + sinP * dy, y1 = -sinP * dx + cosP * dy
    let lambda = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
    if lambda > 1 { rx *= sqrt(lambda); ry *= sqrt(lambda) }
    let num = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
    let den = rx * rx * y1 * y1 + ry * ry * x1 * x1
    var coef = sqrt(max(0, num / den))
    if large == sweep { coef = -coef }
    let cx1 = coef * rx * y1 / ry, cy1 = -coef * ry * x1 / rx
    let cx = cosP * cx1 - sinP * cy1 + (p0.x + p1.x) / 2
    let cy = sinP * cx1 + cosP * cy1 + (p0.y + p1.y) / 2
    func angle(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
        let a = atan2(ux * vy - uy * vx, ux * vx + uy * vy)
        return a
    }
    let theta1 = angle(1, 0, (x1 - cx1) / rx, (y1 - cy1) / ry)
    var dTheta = angle((x1 - cx1) / rx, (y1 - cy1) / ry, (-x1 - cx1) / rx, (-y1 - cy1) / ry)
    if !sweep && dTheta > 0 { dTheta -= 2 * .pi }
    if sweep && dTheta < 0 { dTheta += 2 * .pi }
    let segments = Int(ceil(abs(dTheta) / (.pi / 2)))
    let delta = dTheta / CGFloat(segments)
    let t = 4 / 3 * tan(delta / 4)
    var a = theta1
    func point(_ ang: CGFloat) -> CGPoint {
        CGPoint(x: cx + rx * cos(ang) * cosP - ry * sin(ang) * sinP, y: cy + rx * cos(ang) * sinP + ry * sin(ang) * cosP)
    }
    func deriv(_ ang: CGFloat) -> CGPoint {
        CGPoint(x: -rx * sin(ang) * cosP - ry * cos(ang) * sinP, y: -rx * sin(ang) * sinP + ry * cos(ang) * cosP)
    }
    for _ in 0..<segments {
        let b = a + delta
        let pa = point(a), pb = point(b), da = deriv(a), db = deriv(b)
        path.addCurve(
            to: pb,
            control1: CGPoint(x: pa.x + t * da.x, y: pa.y + t * da.y),
            control2: CGPoint(x: pb.x - t * db.x, y: pb.y - t * db.y)
        )
        a = b
    }
}

let headphones = svgPath(headphonesSVG)
let glyphBox = headphones.boundingBoxOfPath // ≈ 24…232 × 24…208

// MARK: - Dessin

func bitmap(_ w: Int, _ h: Int, _ draw: (CGContext) -> Void) -> Data {
    let ctx = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    // Repère du haut vers le bas, comme le SVG
    ctx.translateBy(x: 0, y: CGFloat(h))
    ctx.scaleBy(x: 1, y: -1)
    draw(ctx)
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    return rep.representation(using: .png, properties: [:])!
}

/// Fond presque noir, un peu plus clair au centre (légèrement au-dessus).
func drawBackground(_ ctx: CGContext, _ w: CGFloat, _ h: CGFloat) {
    let gradient = CGGradient(colorsSpace: nil, colors: [bgCenter, bgEdge] as CFArray, locations: [0, 1])!
    ctx.setFillColor(bgEdge)
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    let center = CGPoint(x: w / 2, y: h * 0.42)
    ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: hypot(w, h) * 0.62, options: .drawsAfterEndLocation)
}

/// Le casque, de hauteur `height`, centré sur `center`, en dégradé vert de haut en bas.
func drawHeadphones(_ ctx: CGContext, center: CGPoint, height: CGFloat) {
    let scale = height / glyphBox.height
    var t = CGAffineTransform(translationX: center.x, y: center.y)
        .scaledBy(x: scale, y: scale)
        .translatedBy(x: -glyphBox.midX, y: -glyphBox.midY)
    let path = headphones.copy(using: &t)!
    let box = path.boundingBoxOfPath
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    let gradient = CGGradient(colorsSpace: nil, colors: [greenTop, greenBottom] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: box.midX, y: box.minY), end: CGPoint(x: box.midX, y: box.maxY), options: [])
    ctx.restoreGState()
}

/// Halo vert très doux derrière le casque.
func drawGlow(_ ctx: CGContext, center: CGPoint, radius: CGFloat) {
    let gradient = CGGradient(colorsSpace: nil, colors: [rgb(0x22c55e, 0.30), rgb(0x22c55e, 0.10), rgb(0x22c55e, 0)] as CFArray, locations: [0, 0.45, 1])!
    ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
}

// MARK: - Fichiers du catalogue

let info: [String: Any] = ["author": "xcode", "version": 1]

func writeJSON(_ object: [String: Any], to dir: URL) {
    try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let data = try! JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
    try! data.write(to: dir.appendingPathComponent("Contents.json"))
}

func writePNG(_ data: Data, _ dir: URL, _ name: String) {
    try! data.write(to: dir.appendingPathComponent(name))
}

/// Une pile de trois couches : `scales` = [(échelle, largeur, hauteur)].
func imageStack(_ name: String, width: Int, height: Int, scales: [Int]) {
    let stack = brand.appendingPathComponent("\(name).imagestack")
    let layers = ["Front", "Middle", "Back"]
    writeJSON(["info": info, "layers": layers.map { ["filename": "\($0).imagestacklayer"] }], to: stack)
    for layer in layers {
        let layerDir = stack.appendingPathComponent("\(layer).imagestacklayer")
        writeJSON(["info": info], to: layerDir)
        let set = layerDir.appendingPathComponent("Content.imageset")
        var images: [[String: Any]] = []
        for s in scales {
            let w = width * s, h = height * s
            let W = CGFloat(w), H = CGFloat(h)
            let center = CGPoint(x: W / 2, y: H * 0.5)
            let file = "\(layer.lowercased())@\(s)x.png"
            let png = bitmap(w, h) { ctx in
                switch layer {
                case "Back": drawBackground(ctx, W, H)
                case "Middle": drawGlow(ctx, center: center, radius: H * 0.55)
                default: drawHeadphones(ctx, center: center, height: H * 0.46)
                }
            }
            try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
            writePNG(png, set, file)
            images.append(["idiom": "tv", "scale": "\(s)x", "filename": file])
        }
        writeJSON(["info": info, "images": images], to: set)
    }
}

/// Le mot « RustMusic » en Sora, blanc, de hauteur de capitale ≈ `size` × 0,7.
func wordmark(_ size: CGFloat) -> CTLine {
    let descriptors = CTFontManagerCreateFontDescriptorsFromURL(soraURL as CFURL) as! [CTFontDescriptor]
    var font = CTFontCreateWithFontDescriptor(descriptors[0], size, nil)
    // Sora variable : la graisse 700
    let wght: UInt32 = 0x77676874
    font = CTFontCreateCopyWithAttributes(font, size, nil, CTFontDescriptorCreateWithAttributes([kCTFontVariationAttribute: [wght: 700]] as CFDictionary))
    let attrs: [NSAttributedString.Key: Any] = [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): rgb(0xf4f6f5),
        NSAttributedString.Key(kCTKernAttributeName as String): -size * 0.02,
    ]
    return CTLineCreateWithAttributedString(NSAttributedString(string: "RustMusic", attributes: attrs))
}

/// Une image Top Shelf : fond, halo, casque et « RustMusic » centrés ensemble.
func topShelf(_ name: String, width: Int, height: Int) {
    let set = brand.appendingPathComponent("\(name).imageset")
    var images: [[String: Any]] = []
    for s in [1, 2] {
        let W = CGFloat(width * s), H = CGFloat(height * s)
        let iconH = H * 0.36
        let iconW = iconH * glyphBox.width / glyphBox.height
        let fontSize = H * 0.2
        let line = wordmark(fontSize)
        let textW = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        let gap = H * 0.09
        let total = iconW + gap + textW
        let left = (W - total) / 2
        let iconCenter = CGPoint(x: left + iconW / 2, y: H / 2)
        let file = "\(name.replacingOccurrences(of: " ", with: "-").lowercased())@\(s)x.png"
        let png = bitmap(Int(W), Int(H)) { ctx in
            drawBackground(ctx, W, H)
            drawGlow(ctx, center: iconCenter, radius: H * 0.5)
            drawHeadphones(ctx, center: iconCenter, height: iconH)
            // Le texte : repère de Core Text (y vers le haut) le temps de le poser
            ctx.saveGState()
            ctx.textMatrix = .identity
            ctx.translateBy(x: left + iconW + gap, y: H / 2)
            ctx.scaleBy(x: 1, y: -1)
            var ascent: CGFloat = 0, descent: CGFloat = 0
            _ = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
            // Centré sur la hauteur des capitales
            let capHeight = fontSize * 0.7
            ctx.textPosition = CGPoint(x: 0, y: -capHeight / 2)
            CTLineDraw(line, ctx)
            ctx.restoreGState()
        }
        try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
        writePNG(png, set, file)
        images.append(["idiom": "tv", "scale": "\(s)x", "filename": file])
    }
    writeJSON(["info": info, "images": images], to: set)
}

try? FileManager.default.removeItem(at: brand)
writeJSON([
    "info": info,
    "assets": [
        ["filename": "App Icon - App Store.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "1280x768"],
        ["filename": "App Icon.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "400x240"],
        ["filename": "Top Shelf Image Wide.imageset", "idiom": "tv", "role": "top-shelf-image-wide", "size": "2320x720"],
        ["filename": "Top Shelf Image.imageset", "idiom": "tv", "role": "top-shelf-image", "size": "1920x720"],
    ],
], to: brand)
imageStack("App Icon", width: 400, height: 240, scales: [1, 2])
imageStack("App Icon - App Store", width: 1280, height: 768, scales: [1])
topShelf("Top Shelf Image", width: 1920, height: 720)
topShelf("Top Shelf Image Wide", width: 2320, height: 720)
print("Écrit : \(brand.path)")
