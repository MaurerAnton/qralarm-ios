// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit
import Vision

// MARK: - Barcode Format & Error Correction Strength

public enum SupportedBarcodeFormat: String, CaseIterable, Sendable {
    case qr
    case aztec
    case dataMatrix
    case pdf417
    case maxiCode
    case ean13
    case ean8
    case upce
    case code39
    case code93
    case code128
    case itf
    case codabar

    /// Mirrors ZXingCodeAnalyzer.hasStrongErrorCorrection()
    public var hasStrongErrorCorrection: Bool {
        switch self {
        case .qr, .aztec, .dataMatrix, .pdf417, .maxiCode:
            return true
        case .ean13, .ean8, .upce, .code39, .code93, .code128, .itf, .codabar:
            return false
        }
    }
}

// MARK: - QR Code Generator (CoreImage CIQRCodeGenerator + CoreGraphics Printer/Exporter)

public enum QRCodeGenerationError: Error, Equatable {
    case invalidInput
    case filterFailed
    case imageEncodingFailed
}

public final class QRCodeGenerator {
    public static let defaultCodeValue = "QRAlarm-Default-Code"

    public init() {}

    /// Generates a high-contrast QR code image using CoreImage's CIQRCodeGenerator filter.
    public func generateQRCode(
        from value: String,
        size: CGSize = CGSize(width: 512, height: 512),
        correctionLevel: String = "M"
    ) throws -> UIImage {
        guard !value.isEmpty else {
            throw QRCodeGenerationError.invalidInput
        }
        let data = Data(value.utf8)
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else {
            throw QRCodeGenerationError.filterFailed
        }
        filter.setValue(data, forKey: "inputMessage")
        filter.setValue(correctionLevel, forKey: "inputCorrectionLevel")

        guard let outputImage = filter.outputImage else {
            throw QRCodeGenerationError.filterFailed
        }

        let extent = outputImage.extent
        let scaleX = size.width / max(extent.width, 1)
        let scaleY = size.height / max(extent.height, 1)
        let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))

        let context = CIContext()
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else {
            throw QRCodeGenerationError.filterFailed
        }

        // Render onto an opaque white background with quiet zone for crisp printing.
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let padding: CGFloat = 24
        let canvasSize = CGSize(width: size.width + padding * 2, height: size.height + padding * 2)
        let renderer = UIGraphicsImageRenderer(size: canvasSize, format: format)
        let image = renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvasSize))
            UIImage(cgImage: cgImage).draw(in: CGRect(origin: CGPoint(x: padding, y: padding), size: size))
        }
        return image
    }

    public func generateQRCodePNGData(
        from value: String,
        size: CGSize = CGSize(width: 1024, height: 1024),
        correctionLevel: String = "M"
    ) throws -> Data {
        let image = try generateQRCode(from: value, size: size, correctionLevel: correctionLevel)
        guard let pngData = image.pngData() else {
            throw QRCodeGenerationError.imageEncodingFailed
        }
        return pngData
    }

    /// Saves the generated QR code PNG to a local file URL and returns the URI string.
    public func saveDefaultQRCode(
        value: String = defaultCodeValue,
        fileName: String = "qralarm_default_qr.png",
        directory: URL? = nil
    ) throws -> String {
        let dir = directory ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let pngData = try generateQRCodePNGData(from: value)
        let fileURL = dir.appendingPathComponent(fileName)
        try pngData.write(to: fileURL, options: .atomic)
        return fileURL.absoluteString
    }

    /// Decodes a QR/barcode from a static UIImage using Vision (for photo import & tests).
    public func decodeBarcodes(from image: UIImage) -> [String] {
        guard let cgImage = image.cgImage else { return [] }
        let request = VNDetectBarcodesRequest()
        request.symbologies = [
            .qr, .aztec, .dataMatrix, .pdf417, .ean13, .ean8, .upce,
            .code39, .code93, .code128, .i2of5, .codabar, .itf14
        ]
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
            return (request.results ?? []).compactMap { $0.payloadStringValue }
        } catch {
            return []
        }
    }

    /// Verifies a value round-trips through QR generation + Vision decoding.
    public func roundTripVerify(value: String) -> Bool {
        guard let image = try? generateQRCode(from: value, size: CGSize(width: 512, height: 512)) else {
            return false
        }
        let decoded = decodeBarcodes(from: image)
        return decoded.contains(value)
    }
}

// MARK: - DefaultCodeImageWriter

public final class DefaultCodeImageWriter {
    private let generator: QRCodeGenerator

    public init(generator: QRCodeGenerator = QRCodeGenerator()) {
        self.generator = generator
    }

    public func writeDefaultCodeImage(
        value: String,
        directory: URL? = nil,
        fileName: String = "qralarm_default_qr.png"
    ) -> String? {
        try? generator.saveDefaultQRCode(value: value, fileName: fileName, directory: directory)
    }
}

// MARK: - CodeDetector & ConsecutiveMatchCodeDetector

public protocol CodeDetector: AnyObject {
    func onCodeFound(codeValue: String, hasStrongErrorCorrection: Bool)
    func onError(exception: Error)
}

public final class ConsecutiveMatchCodeDetector: CodeDetector, @unchecked Sendable {
    public static let requiredMatches: Int = 3

    public var delegate: CodeDetector
    private let lock = NSLock()
    private var lastCodeValue: String?
    private var consecutiveCount: Int = 0

    public init(delegate: CodeDetector) {
        self.delegate = delegate
    }

    public func onCodeFound(codeValue: String, hasStrongErrorCorrection: Bool) {
        if hasStrongErrorCorrection {
            delegate.onCodeFound(codeValue: codeValue, hasStrongErrorCorrection: true)
            return
        }

        lock.lock()
        if lastCodeValue == codeValue {
            consecutiveCount += 1
        } else {
            lastCodeValue = codeValue
            consecutiveCount = 1
        }
        let currentCount = consecutiveCount
        lock.unlock()

        if currentCount >= Self.requiredMatches {
            delegate.onCodeFound(codeValue: codeValue, hasStrongErrorCorrection: false)
        }
    }

    public func onError(exception: Error) {
        delegate.onError(exception: exception)
    }

    public func reset() {
        lock.lock()
        lastCodeValue = nil
        consecutiveCount = 0
        lock.unlock()
    }
}

// MARK: - Camera Protocol & Simulator Implementation

public enum CodeScannerCameraError: Error, Equatable {
    case initializationFailed(String)
    case permissionDenied
    case torchUnavailable
}

public final class CodeScannerSurfaceToken: @unchecked Sendable {
    public let sessionID: String
    public let createdAt: Date

    public init(sessionID: String = UUID().uuidString, createdAt: Date = Date()) {
        self.sessionID = sessionID
        self.createdAt = createdAt
    }
}

public protocol CodeScannerCamera: AnyObject {
    var isTorchOn: Bool { get }
    var captureSession: AVCaptureSession? { get }
    func start(
        analyzer: CodeDetector,
        onSurfaceReady: @escaping (CodeScannerSurfaceToken) -> Void,
        onError: @escaping (CodeScannerCameraError) -> Void
    )
    func toggleTorch() -> Bool?
    func stop()
}

public extension CodeScannerCamera {
    var captureSession: AVCaptureSession? { nil }
}

/// Deterministic simulator / UI test camera implementation.
public final class SimulatedCodeScannerCamera: CodeScannerCamera {
    public var framesToEmit: [(code: String, strongECC: Bool)] = []
    public var simulatedError: CodeScannerCameraError?
    private var analyzer: CodeDetector?
    private var _isTorchOn: Bool = false

    public init(
        framesToEmit: [(code: String, strongECC: Bool)] = [],
        simulatedError: CodeScannerCameraError? = nil
    ) {
        self.framesToEmit = framesToEmit
        self.simulatedError = simulatedError
    }

    public var isTorchOn: Bool { _isTorchOn }

    public func start(
        analyzer: CodeDetector,
        onSurfaceReady: @escaping (CodeScannerSurfaceToken) -> Void,
        onError: @escaping (CodeScannerCameraError) -> Void
    ) {
        if let simulatedError {
            onError(simulatedError)
            return
        }
        self.analyzer = analyzer
        onSurfaceReady(CodeScannerSurfaceToken())
    }

    public func emitFrame(code: String, hasStrongErrorCorrection: Bool = true) {
        analyzer?.onCodeFound(codeValue: code, hasStrongErrorCorrection: hasStrongErrorCorrection)
    }

    public func emitConfiguredFrames() {
        for frame in framesToEmit {
            analyzer?.onCodeFound(codeValue: frame.code, hasStrongErrorCorrection: frame.strongECC)
        }
    }

    public func toggleTorch() -> Bool? {
        _isTorchOn.toggle()
        return _isTorchOn
    }

    public func stop() {
        analyzer = nil
    }
}
