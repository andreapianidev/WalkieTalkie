#!/usr/bin/env swift
// Disegna i due codici QR dell'invito (res/drawable/qr_*.xml) e li rilegge.
// Fatti una volta qui, l'app non ha bisogno di una libreria per i QR.
//   swift scripts/genera_qr.swift        (dalla cartella Android)

import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation

let codes = [
    ("qr_google_play", "https://play.google.com/store/apps/details?id=com.immaginet.talky.android"),
    ("qr_app_store", "https://apps.apple.com/app/id6748584483"),
]
let context = CIContext()

for (name, url) in codes {
    let filter = CIFilter.qrCodeGenerator()
    filter.message = Data(url.utf8)
    filter.correctionLevel = "M"
    let image = filter.outputImage!
    let size = Int(image.extent.width)
    var pixels = [UInt8](repeating: 0, count: size * size * 4)
    context.render(image, toBitmap: &pixels, rowBytes: size * 4, bounds: image.extent,
                   format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())

    // Un tracciato per riga, con i moduli vicini uniti: lint vuole tracciati corti.
    var rows: [String] = []
    for y in 0..<size {
        var path = ""
        var x = 0
        while x < size {
            var end = x
            while end < size && pixels[(y * size + end) * 4] < 128 { end += 1 }
            if end > x { path += "M\(x),\(y)h\(end - x)v1H\(x)z" }
            x = end + 1
        }
        if !path.isEmpty {
            rows.append("    <path android:fillColor=\"#FF000000\" android:pathData=\"\(path)\" />")
        }
    }
    let xml = """
    <?xml version="1.0" encoding="utf-8"?>
    <!-- Generato da scripts/genera_qr.swift: \(url.replacingOccurrences(of: "&", with: "&amp;")) -->
    <vector xmlns:android="http://schemas.android.com/apk/res/android"
        android:width="200dp"
        android:height="200dp"
        android:viewportWidth="\(size)"
        android:viewportHeight="\(size)">
    \(rows.joined(separator: "\n"))
    </vector>

    """
    try! xml.write(toFile: "app/src/main/res/drawable/\(name).xml", atomically: true, encoding: .utf8)

    // Riletto ingrandito e con il margine bianco che l'app gli mette attorno.
    let big = image.samplingNearest().transformed(by: CGAffineTransform(scaleX: 10, y: 10))
    let framed = big.composited(over: CIImage(color: .white).cropped(to: big.extent.insetBy(dx: -40, dy: -40)))
    let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: context, options: nil)!
    let read = (detector.features(in: framed).first as? CIQRCodeFeature)?.messageString
    precondition(read == url, "\(name): letto \(read ?? "niente")")
    print("\(name): \(size)x\(size), riletto \(url)")
}
