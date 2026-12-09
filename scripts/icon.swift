// Renders the app icon at 1024px from Flower's favicon (black disc, white
// flower). Usage: swift icon.swift <favicon.png> <out.png> [r g b]
// With r g b (0-1), the black disc is recolored, which tells Flower Plus from the original Flower.
import AppKit
import CoreImage

let args = CommandLine.arguments
guard args.count >= 3, let source = CIImage(contentsOf: URL(fileURLWithPath: args[1])) else {
	FileHandle.standardError.write("usage: icon.swift <favicon.png> <out.png> [r g b]\n".data(using: .utf8)!)
	exit(1)
}

var image = source
if args.count >= 6, let r = Double(args[3]), let g = Double(args[4]), let b = Double(args[5]) {
	let falseColor = CIFilter(name: "CIFalseColor")!
	falseColor.setValue(image, forKey: kCIInputImageKey)
	falseColor.setValue(CIColor(red: r, green: g, blue: b), forKey: "inputColor0")
	falseColor.setValue(CIColor(red: 1, green: 1, blue: 1), forKey: "inputColor1")
	image = falseColor.outputImage!
}

// macOS icon grid: the artwork sits inside a 1024 canvas with ~100px margin.
let size: CGFloat = 1024, art: CGFloat = 824
let scale = art / image.extent.width
let lanczos = CIFilter(name: "CILanczosScaleTransform")!
lanczos.setValue(image, forKey: kCIInputImageKey)
lanczos.setValue(scale, forKey: kCIInputScaleKey)
lanczos.setValue(1.0, forKey: kCIInputAspectRatioKey)
let scaled = lanczos.outputImage!.transformed(by: CGAffineTransform(translationX: (size - art) / 2, y: (size - art) / 2))

let context = CIContext()
let canvas = CGRect(x: 0, y: 0, width: size, height: size)
guard let cg = context.createCGImage(scaled.cropped(to: canvas), from: canvas) else { exit(1) }
let rep = NSBitmapImageRep(cgImage: cg)
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]))
