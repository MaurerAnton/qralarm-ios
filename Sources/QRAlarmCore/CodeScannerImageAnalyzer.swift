// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import CoreVideo
import CoreGraphics
import UIKit
import Vision

// MARK: - Scan Overlay Geometry & Frame Cropping (Mirrors ZXingCodeAnalyzer.kt)

public struct ScanOverlayGeometry: Equatable, Sendable {
    public static let scanOverlayRatio: Double = 0.72

    public let left: Int
    public let top: Int
    public let width: Int
    public let height: Int

    public static func centerCropRect(imageWidth: Int, imageHeight: Int) -> ScanOverlayGeometry {
        let minSide = Double(min(imageWidth, imageHeight))
        let size = Int((minSide * scanOverlayRatio).rounded())
        let left = Int((Double(imageWidth - size) / 2.0).rounded())
        let top = Int((Double(imageHeight - size) / 2.0).rounded())
        return ScanOverlayGeometry(
            left: max(0, left),
            top: max(0, top),
            width: max(1, min(size, imageWidth)),
            height: max(1, min(size, imageHeight))
        )
    }

    public func cgRect(in imageSize: CGSize) -> CGRect {
        CGRect(
            x: CGFloat(left),
            y: CGFloat(top),
            width: CGFloat(width),
            height: CGFloat(height)
        )
    }
}

// MARK: - Vision Code Analyzer (Mirrors ZXingCodeAnalyzer.kt)

/// Performs Vision barcode detection on still images and live video frames,
/// reporting codes with strong vs weak error correction classification.
public final class VisionCodeAnalyzer {
    private let codeDetector: CodeDetector
    private let applyCenterCrop: Bool
    private let tryInvertedFallback: Bool

    public init(
        codeDetector: CodeDetector,
        applyCenterCrop: Bool = true,
        tryInvertedFallback: Bool = true
    ) {
        self.codeDetector = codeDetector
        self.applyCenterCrop = applyCenterCrop
        self.tryInvertedFallback = tryInvertedFallback
    }

    public static func symbologies() -> [VNBarcodeSymbology] {
        [
            .qr, .aztec, .dataMatrix, .pdf417,
            .ean13, .ean8, .upce, .code39, .code93, .code128,
            .i2of5, .itf14, .codabar
        ]
    }

    public func analyze(cgImage: CGImage) {
        let targetImage: CGImage
        if applyCenterCrop {
            let crop = ScanOverlayGeometry.centerCropRect(
                imageWidth: cgImage.width,
                imageHeight: cgImage.height
            )
            targetImage = cgImage.cropping(to: crop.cgRect(in: CGSize(width: cgImage.width, height: cgImage.height))) ?? cgImage
        } else {
            targetImage = cgImage
        }

        let found = performVisionRequest(on: targetImage, inverted: false)
        if let first = found.first {
            dispatch(found: first)
            return
        }

        if tryInvertedFallback, let invertedImage = invert(cgImage: targetImage) {
            let invertedFound = performVisionRequest(on: invertedImage, inverted: true)
            if let first = invertedFound.first {
                dispatch(found: first)
            }
        }
    }

    public func analyze(pixelBuffer: CVPixelBuffer) {
        let request = makeBarcodeRequest()
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .right, options: [:])
        do {
            try handler.perform([request])
            if let results = request.results, let first = results.first(where: { !($0.payloadStringValue ?? "").isEmpty }) {
                dispatchObservation(first)
            }
        } catch {
            codeDetector.onError(exception: error)
        }
    }

    private func performVisionRequest(on cgImage: CGImage, inverted: Bool) -> [(value: String, strongECC: Bool)] {
        let request = makeBarcodeRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
            return (request.results ?? []).compactMap { obs in
                guard let value = obs.payloadStringValue, !value.isEmpty else { return nil }
                return (value, isStrongErrorCorrection(obs.symbology))
            }
        } catch {
            codeDetector.onError(exception: error)
            return []
        }
    }

    private func makeBarcodeRequest() -> VNDetectBarcodesRequest {
        let request = VNDetectBarcodesRequest()
        request.symbologies = Self.symbologies()
        return request
    }

    private func dispatch(found: (value: String, strongECC: Bool)) {
        codeDetector.onCodeFound(
            codeValue: found.value,
            hasStrongErrorCorrection: found.strongECC
        )
    }

    private func dispatchObservation(_ observation: VNBarcodeObservation) {
        guard let value = observation.payloadStringValue, !value.isEmpty else { return }
        dispatch(found: (value, isStrongErrorCorrection(observation.symbology)))
    }

    public static func isStrongErrorCorrection(_ symbology: VNBarcodeSymbology) -> Bool {
        switch symbology {
        case .qr, .aztec, .dataMatrix, .pdf417:
            return true
        default:
            return false
        }
    }

    private func isStrongErrorCorrection(_ symbology: VNBarcodeSymbology) -> Bool {
        Self.isStrongErrorCorrection(symbology)
    }

    private func invert(cgImage: CGImage) -> CGImage? {
        let width = cgImage.width
        let height = cgImage.height
        guard width > 0, height > 0 else { return nil }

        var pixelData = [UInt8](repeating: 0, count: width * height)
        guard let context = CGContext(
            data: &pixelData,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else {
            return nil
        }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        for i in 0..<pixelData.count {
            pixelData[i] = 255 - pixelData[i]
        }

        guard let provider = CGDataProvider(data: Data(pixelData) as CFData) else {
            return nil
        }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 8,
            bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }
}

// MARK: - Frame Throttling & Consecutive Match Pipeline

/// Combines frame rate throttling with optional barcode validation for live streams.
public final class BarcodeFrameThrottle {
    private let minimumIntervalMs: Int64
    private var lastProcessedMillis: Int64 = 0

    public init(minimumIntervalMs: Int64 = 100) {
        self.minimumIntervalMs = minimumIntervalMs
    }

    public func shouldProcess(frameMillis: Int64) -> Bool {
        if frameMillis - lastProcessedMillis >= minimumIntervalMs {
            lastProcessedMillis = frameMillis
            return true
        }
        return false
    }

    public func reset() {
        lastProcessedMillis = 0
    }
}
