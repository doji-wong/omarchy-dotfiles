import AppKit
import CoreGraphics
import XCTest
@testable import BackgroundComputerUse

final class CursorScreenshotCompositorTests: XCTestCase {
    func testModelFacingPointUsesAppKitBottomLeftToTopLeftMapping() {
        let windowFrame = CGRect(x: 100, y: 200, width: 400, height: 300)
        let modelSize = CGSize(width: 800, height: 600)

        let topLeftPoint = CursorScreenshotCompositor.modelFacingPoint(
            for: CGPoint(x: windowFrame.minX, y: windowFrame.maxY),
            in: windowFrame,
            modelImageSize: modelSize
        )
        XCTAssertEqual(topLeftPoint.x, 0, accuracy: 0.01)
        XCTAssertEqual(topLeftPoint.y, 0, accuracy: 0.01)

        let bottomLeftPoint = CursorScreenshotCompositor.modelFacingPoint(
            for: CGPoint(x: windowFrame.minX, y: windowFrame.minY),
            in: windowFrame,
            modelImageSize: modelSize
        )
        XCTAssertEqual(bottomLeftPoint.x, 0, accuracy: 0.01)
        XCTAssertEqual(bottomLeftPoint.y, modelSize.height, accuracy: 0.01)

        let centerPoint = CursorScreenshotCompositor.modelFacingPoint(
            for: CGPoint(x: windowFrame.midX, y: windowFrame.midY),
            in: windowFrame,
            modelImageSize: modelSize
        )
        XCTAssertEqual(centerPoint.x, modelSize.width / 2, accuracy: 0.01)
        XCTAssertEqual(centerPoint.y, modelSize.height / 2, accuracy: 0.01)
    }

    func testCompositorDrawsPixelsNearExpectedMappedCursorPosition() throws {
        let baseImage = try XCTUnwrap(makeSolidImage(width: 240, height: 160, color: .black))
        let windowFrame = CGRect(x: 10, y: 20, width: 120, height: 80)
        let cursorPoint = CGPoint(x: 70, y: 60)
        let expectedPoint = CursorScreenshotCompositor.modelFacingPoint(
            for: cursorPoint,
            in: windowFrame,
            modelImageSize: CGSize(width: 240, height: 160)
        )
        let accent = CursorAccentPalette.derive(from: NSColor.presenceCursorColor(hex: "#FF6A00"))
        let snapshot = CursorSnapshot(
            cursorID: "aspi",
            attachedWindowNumber: 11,
            attachedWindowLevelRawValue: 0,
            position: cursorPoint,
            angle: CursorMotionConstants.arrowHomeAngle,
            scale: 1,
            alpha: 1,
            glyph: .arrow,
            previousGlyph: nil,
            morphProgress: 1,
            isPressed: false,
            accent: accent,
            baseColor: accent.fill,
            pivotLocal: CursorPivotKind.tip.pathPoint,
            labelText: "Aspi",
            labelAlpha: 1,
            labelScale: 1,
            labelShimmerEnabled: false,
            labelShimmerPhase: 0,
            trailHistories: [],
            trailVisible: true,
            caretPhase: 0,
            spinnerPhase: 0,
            anticipationTilt: 0,
            effects: []
        )

        let compositedImage = try XCTUnwrap(
            CursorScreenshotCompositor.compositedImage(
                baseImage: baseImage,
                windowFrameAppKit: windowFrame,
                snapshots: [snapshot]
            )
        )

        let bitmap = NSBitmapImageRep(cgImage: compositedImage)
        let expectedRegion = CGRect(
            x: expectedPoint.x - 7,
            y: expectedPoint.y - 7,
            width: 15,
            height: 15
        )
        let controlRegion = CGRect(x: 0, y: 0, width: 20, height: 20)

        XCTAssertGreaterThan(nonBlackPixelCount(inTopLeftRegion: expectedRegion, bitmap: bitmap), 10)
        XCTAssertEqual(nonBlackPixelCount(inTopLeftRegion: controlRegion, bitmap: bitmap), 0)
    }

    func testCompositorDoesNotMirrorCursorVerticallyInScreenshot() throws {
        let baseImage = try XCTUnwrap(makeSolidImage(width: 240, height: 160, color: .black))
        let windowFrame = CGRect(x: 10, y: 20, width: 120, height: 80)
        let cursorPoint = CGPoint(x: 70, y: 90)
        let expectedPoint = CursorScreenshotCompositor.modelFacingPoint(
            for: cursorPoint,
            in: windowFrame,
            modelImageSize: CGSize(width: 240, height: 160)
        )
        let accent = CursorAccentPalette.derive(from: NSColor.presenceCursorColor(hex: "#FF6A00"))
        let snapshot = CursorSnapshot(
            cursorID: "aspi",
            attachedWindowNumber: 11,
            attachedWindowLevelRawValue: 0,
            position: cursorPoint,
            angle: CursorMotionConstants.arrowHomeAngle,
            scale: 1,
            alpha: 1,
            glyph: .arrow,
            previousGlyph: nil,
            morphProgress: 1,
            isPressed: false,
            accent: accent,
            baseColor: accent.fill,
            pivotLocal: CursorPivotKind.tip.pathPoint,
            labelText: "",
            labelAlpha: 0,
            labelScale: 1,
            labelShimmerEnabled: false,
            labelShimmerPhase: 0,
            trailHistories: [],
            trailVisible: false,
            caretPhase: 0,
            spinnerPhase: 0,
            anticipationTilt: 0,
            effects: []
        )

        let compositedImage = try XCTUnwrap(
            CursorScreenshotCompositor.compositedImage(
                baseImage: baseImage,
                windowFrameAppKit: windowFrame,
                snapshots: [snapshot]
            )
        )

        let bitmap = NSBitmapImageRep(cgImage: compositedImage)
        let expectedRegion = CGRect(
            x: expectedPoint.x - 10,
            y: expectedPoint.y - 10,
            width: 24,
            height: 28
        )
        let mirroredRegion = CGRect(
            x: expectedPoint.x - 10,
            y: CGFloat(bitmap.pixelsHigh) - expectedPoint.y - 18,
            width: 24,
            height: 28
        )

        XCTAssertGreaterThan(nonBlackPixelCount(inTopLeftRegion: expectedRegion, bitmap: bitmap), 10)
        XCTAssertEqual(nonBlackPixelCount(inTopLeftRegion: mirroredRegion, bitmap: bitmap), 0)
    }

    private func makeSolidImage(width: Int, height: Int, color: NSColor) -> CGImage? {
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        context.setFillColor(color.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    private func nonBlackPixelCount(
        inTopLeftRegion region: CGRect,
        bitmap: NSBitmapImageRep
    ) -> Int {
        let minX = max(Int(region.minX.rounded(.down)), 0)
        let maxX = min(Int(region.maxX.rounded(.up)), bitmap.pixelsWide)
        let minY = max(Int(region.minY.rounded(.down)), 0)
        let maxY = min(Int(region.maxY.rounded(.up)), bitmap.pixelsHigh)
        guard minX < maxX, minY < maxY else {
            return 0
        }

        var count = 0
        for y in minY..<maxY {
            for x in minX..<maxX {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else {
                    continue
                }
                if color.redComponent > 0 || color.greenComponent > 0 || color.blueComponent > 0 {
                    count += 1
                }
            }
        }
        return count
    }

}
