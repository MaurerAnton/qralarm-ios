// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import AVFoundation
import UIKit
import QRAlarmCore

// MARK: - Live AVCaptureVideoPreviewLayer UIKit Wrapper

public struct CameraPreviewRepresentable: UIViewRepresentable {
    public let session: AVCaptureSession

    public init(session: AVCaptureSession = AVCaptureSession()) {
        self.session = session
    }

    public func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.videoPreviewLayer.session = session
        view.videoPreviewLayer.videoGravity = .resizeAspectFill
        view.backgroundColor = .black
        return view
    }

    public func updateUIView(_ uiView: PreviewView, context: Context) {}

    public final class PreviewView: UIView {
        override public class var layerClass: AnyClass {
            AVCaptureVideoPreviewLayer.self
        }

        public var videoPreviewLayer: AVCaptureVideoPreviewLayer {
            layer as! AVCaptureVideoPreviewLayer
        }
    }
}

// MARK: - Scan Overlay Component (Mirrors ScanOverlay.kt)

public struct ScanOverlayView: View {
    public let isFlashEnabled: Bool
    public let onToggleFlash: () -> Void
    public let onSimulateScan: (() -> Void)?

    @State private var scanLineOffset: CGFloat = -110

    public init(
        isFlashEnabled: Bool,
        onToggleFlash: @escaping () -> Void,
        onSimulateScan: (() -> Void)? = nil
    ) {
        self.isFlashEnabled = isFlashEnabled
        self.onToggleFlash = onToggleFlash
        self.onSimulateScan = onSimulateScan
    }

    public var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()

            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .frame(width: 250, height: 250)
                .blendMode(.destinationOut)
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(QRAlarmColors.gold, lineWidth: 3)
                )
                .overlay(
                    Rectangle()
                        .fill(QRAlarmColors.azureRadiance)
                        .frame(height: 2.5)
                        .offset(y: scanLineOffset)
                        .clipped()
                )
        }
        .compositingGroup()
        .overlay(alignment: .topTrailing) {
            Button(action: onToggleFlash) {
                Image(systemName: isFlashEnabled ? "bolt.fill" : "bolt.slash.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(isFlashEnabled ? QRAlarmColors.gold : .white)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(Color.black.opacity(0.5)))
            }
            .padding(QRAlarmSpace.medium)
            .accessibilityIdentifier("scanner_flash_button")
        }
        .overlay(alignment: .bottom) {
            if let onSimulateScan {
                Button("Simulate QR Scan") {
                    onSimulateScan()
                }
                .qrAlarmPrimaryButtonStyle()
                .padding(.horizontal, 36)
                .padding(.bottom, 32)
                .accessibilityIdentifier("scanner_simulate_scan_button")
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                scanLineOffset = 110
            }
        }
    }
}

// MARK: - Photo Library QR Decode Picker

public struct ImagePickerRepresentable: UIViewControllerRepresentable {
    @Binding public var selectedImage: UIImage?
    @Environment(\.presentationMode) private var presentationMode

    public init(selectedImage: Binding<UIImage?>) {
        self._selectedImage = selectedImage
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    public func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.delegate = context.coordinator
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.photoLibrary) ? .photoLibrary : .camera
        return picker
    }

    public func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    public final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let parent: ImagePickerRepresentable

        init(_ parent: ImagePickerRepresentable) {
            self.parent = parent
        }

        public func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                parent.selectedImage = image
            }
            parent.presentationMode.wrappedValue.dismiss()
        }

        public func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.presentationMode.wrappedValue.dismiss()
        }
    }
}
