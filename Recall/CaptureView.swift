import AVFoundation
import SwiftUI
import UIKit
import VisionKit

enum CaptureMode: String, Identifiable {
    case photo, document
    var id: Self { self }

    var isSupported: Bool {
        switch self {
        case .photo: UIImagePickerController.isSourceTypeAvailable(.camera)
        case .document: VNDocumentCameraViewController.isSupported
        }
    }
}

struct CameraCapture: UIViewControllerRepresentable {
    let mode: CaptureMode
    let onFinish: (Result<[Data], Error>) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> UIViewController {
        switch mode {
        case .photo:
            let picker = UIImagePickerController()
            picker.sourceType = .camera
            picker.delegate = context.coordinator
            return picker
        case .document:
            let scanner = VNDocumentCameraViewController()
            scanner.delegate = context.coordinator
            return scanner
        }
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate,
                             UINavigationControllerDelegate, VNDocumentCameraViewControllerDelegate {
        let onFinish: (Result<[Data], Error>) -> Void

        init(onFinish: @escaping (Result<[Data], Error>) -> Void) {
            self.onFinish = onFinish
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onFinish(.success([]))
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            guard let data = (info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.93) else {
                onFinish(.failure(CaptureError.unreadableImage))
                return
            }
            onFinish(.success([data]))
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            onFinish(.success([]))
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFailWithError error: Error) {
            onFinish(.failure(error))
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFinishWith scan: VNDocumentCameraScan) {
            let pages = (0..<scan.pageCount).compactMap { index in
                autoreleasepool { scan.imageOfPage(at: index).jpegData(compressionQuality: 0.92) }
            }
            guard pages.count == scan.pageCount else {
                onFinish(.failure(CaptureError.unreadableImage))
                return
            }
            onFinish(.success(pages))
        }
    }
}
