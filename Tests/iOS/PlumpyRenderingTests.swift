import XCTest
import SwiftUI
import UIKit

final class PlumpyRenderingTests: XCTestCase {
    @MainActor
    private func render(_ name: String, color: Color, primaryAlpha: Double) throws -> CGImage {
        let bundle = Bundle(for: PlumpyRenderingTests.self)
        let source = try XCTUnwrap(UIImage(named: name, in: bundle, compatibleWith: nil))
        XCTAssertTrue(source.isSymbolImage, "\(name) must remain a native vector symbol")
        let view = Image(name, bundle: bundle)
            .renderingMode(.original)
            .symbolRenderingMode(.palette)
            .foregroundStyle(color.opacity(primaryAlpha), color.opacity(0.34902))
            .font(.system(size: 80))
            .padding(20)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        renderer.isOpaque = false
        return try XCTUnwrap(renderer.cgImage)
    }

    private func rgba(_ image: CGImage) throws -> [UInt8] {
        let width = image.width, height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(CGContext(data: buffer.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return bytes
    }

    @MainActor
    func testOriginalColorsAndOpacity() throws {
        for (name, color, alpha, white) in [
            ("cc_wifi_plumpy_black", Color.black, 1.0, false),
            ("cc_wifi_plumpy_white", Color.white, 1.0, true),
            ("cc_wifi_plumpy_active", Color.black, 0.75, false)
        ] {
            let image = try render(name, color: color, primaryAlpha: alpha)
            let bytes = try rgba(image)
            var histogram = [Int](repeating: 0, count: 256)
            var colorErrors = 0
            for i in stride(from: 0, to: bytes.count, by: 4) {
                let a = Int(bytes[i + 3])
                histogram[a] += 1
                if a > 20 {
                    let expected = white ? a : 0
                    if abs(Int(bytes[i]) - expected) > 4 || abs(Int(bytes[i+1]) - expected) > 4 || abs(Int(bytes[i+2]) - expected) > 4 { colorErrors += 1 }
                }
            }
            let mainAlpha = Int((alpha * 255).rounded())
            func population(_ target: Int) -> Int {
                histogram[max(0, target-2)...min(255,target+2)].reduce(0,+)
            }
            let mainCount = population(mainAlpha), middleCount = population(89)
            print("PLUMPY \(name): primary=\(mainCount) secondary=\(middleCount) colorErrors=\(colorErrors)")
            XCTAssertGreaterThan(mainCount, 100, "Primary alpha incorrect for \(name)")
            XCTAssertGreaterThan(middleCount, 100, "Secondary alpha incorrect for \(name)")
            XCTAssertEqual(colorErrors, 0, "Unexpected RGB for \(name)")
            XCTAssertLessThanOrEqual(histogram[(min(mainAlpha + 3, 255))...255].reduce(0,+), alpha == 1 ? bytes.count : 20, "Alpha exceeds requested opacity")
        }
    }
}
