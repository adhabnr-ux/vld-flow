// Renders VLD FLOW's 1024px app icon: Abraham Lincoln and Stephen A. Douglas,
// the two debaters of 1858 that Lincoln-Douglas debate is named for, side by
// side in one navy and ivory duotone. Douglas, on the right, looks toward Lincoln.
// Usage: swift icon.swift <lincoln> <douglas> <out.png>
// Portraits are public domain; see assets/CREDITS.md.
import AppKit
import CoreImage

let args = CommandLine.arguments
guard args.count == 4,
	let lincoln = CIImage(contentsOf: URL(fileURLWithPath: args[1])),
	let douglas = CIImage(contentsOf: URL(fileURLWithPath: args[2]))
else {
	FileHandle.standardError.write("usage: icon.swift <lincoln> <douglas> <out.png>\n".data(using: .utf8)!)
	exit(1)
}

let navy = CIColor(red: 0.06, green: 0.10, blue: 0.22)
let ivory = CIColor(red: 0.98, green: 0.94, blue: 0.86)
let gold = NSColor(srgbRed: 0.86, green: 0.70, blue: 0.40, alpha: 1)
let ci = CIContext()

/// Crop (rect given top-down, in source pixels), flatten onto black, duotone,
/// and scale to fill `size`.
func panel(_ image: CIImage, topDown r: CGRect, size: CGSize) -> CGImage {
	let h = image.extent.height
	let crop = CGRect(x: r.minX, y: h - r.maxY, width: r.width, height: r.height)
	var img = image.composited(over: CIImage(color: .black).cropped(to: image.extent)).cropped(to: crop)
	img = img.transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY))
	img = img.applyingFilter("CIPhotoEffectMono")
		.applyingFilter("CIColorControls", parameters: [kCIInputContrastKey: 1.12, kCIInputBrightnessKey: 0.02])
		.applyingFilter("CIFalseColor", parameters: ["inputColor0": navy, "inputColor1": ivory])
	img = img.applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: size.height / crop.height, kCIInputAspectRatioKey: (size.width / crop.width) / (size.height / crop.height)])
	return ci.createCGImage(img, from: CGRect(origin: .zero, size: size))!
}

// macOS icon grid: 824px rounded square centered in 1024, radius 185.
let size: CGFloat = 1024, art: CGFloat = 824, inset = (size - art) / 2
let half = CGSize(width: art / 2, height: art)
// Same head size and eye line (31% down) in both panels.
let left = panel(lincoln, topDown: CGRect(x: 191, y: 44, width: 188, height: 375), size: half)
let right = panel(douglas, topDown: CGRect(x: 340, y: 0, width: 1020, height: 2040), size: half)

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let g = NSGraphicsContext.current!.cgContext
let tile = CGRect(x: inset, y: inset, width: art, height: art)
let shape = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

// Soft contact shadow, as on Apple's own icons.
g.saveGState()
g.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: NSColor.black.withAlphaComponent(0.35).cgColor)
g.addPath(shape); g.setFillColor(NSColor(ciColor: navy).cgColor); g.fillPath()
g.restoreGState()

g.saveGState()
g.addPath(shape); g.clip()
g.draw(left, in: CGRect(x: inset, y: inset, width: half.width, height: half.height))
g.draw(right, in: CGRect(x: inset + half.width, y: inset, width: half.width, height: half.height))

// Lower fade to navy so the year sits on a calm surface.
let fade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
	NSColor(ciColor: navy).cgColor,
	NSColor(ciColor: navy).cgColor,
	NSColor(ciColor: navy).withAlphaComponent(0).cgColor
] as CFArray, locations: [0, 0.45, 1])!
g.drawLinearGradient(fade, start: CGPoint(x: 0, y: inset), end: CGPoint(x: 0, y: inset + 340), options: [])

// The line between them.
g.setFillColor(gold.cgColor)
g.fill(CGRect(x: size / 2 - 4, y: inset + 210, width: 8, height: art - 210))

// 1858, the year of the seven debates.
let font = NSFont(name: "Didot-Bold", size: 120) ?? NSFont.boldSystemFont(ofSize: 120)
let text = NSAttributedString(string: "1858", attributes: [.font: font, .foregroundColor: gold, .kern: 6])
let ts = text.size()
text.draw(at: CGPoint(x: (size - ts.width) / 2, y: inset + 40))
g.restoreGState()

// Hairline edge so the tile holds its shape on dark Docks.
g.addPath(shape); g.setStrokeColor(NSColor.white.withAlphaComponent(0.12).cgColor); g.setLineWidth(3); g.strokePath()

NSGraphicsContext.current = nil
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[3]))
