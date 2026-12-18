// Uso: swiftc -O clean_record_button.swift -o /tmp/clean && /tmp/clean Design/RecordButton/grabar-export.png Freyja/Assets.xcassets/RecordButton.imageset/RecordButton.png
import CoreGraphics
import ImageIO
import Foundation
import UniformTypeIdentifiers
// Recorta la exportación al círculo del botón (radio 716 px) y descarta lo de fuera.
let input = URL(fileURLWithPath: CommandLine.arguments[1]), output = URL(fileURLWithPath: CommandLine.arguments[2])
let source = CGImageSourceCreateWithURL(input as CFURL, nil)!
let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
let radius = 716.0, side = Int(radius * 2)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 16, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue)!
context.addEllipse(in: CGRect(x: 0, y: 0, width: side, height: side))
context.clip()
let offset = (Double(image.width) - Double(side)) / 2
context.draw(image, in: CGRect(x: -offset, y: -offset, width: Double(image.width), height: Double(image.height)))
let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(destination, context.makeImage()!, nil)
print(CGImageDestinationFinalize(destination))
