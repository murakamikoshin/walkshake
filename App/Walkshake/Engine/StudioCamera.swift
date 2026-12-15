import AVFoundation
import UIKit
import SwiftUI

/// アプリ内のカメラ。外側は端末にあるレンズ（超広角・望遠）を自動で使い分ける。
final class Camera: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "camera")
    private var device: AVCaptureDevice?
    /// 「1倍」にあたる端末のズーム値（超広角つきの端末では 2 など）
    private var wideFactor: CGFloat = 1
    weak var previewLayer: AVCaptureVideoPreviewLayer?

    @Published var denied = false
    @Published var front = false
    /// 画面に出す倍率の候補（0.5・1・2 と、望遠レンズがあればその倍率）
    @Published var lenses: [Double] = [1, 2]
    @Published var zoom: Double = 1
    @Published var hasFlash = false
    @Published var exposure: Float = 0
    @Published var exposureRange: ClosedRange<Float> = -2...2
    @Published var running = false
    private var onPhoto: ((UIImage?) -> Void)?

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: configure()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { ok in
                DispatchQueue.main.async { ok ? self.configure() : (self.denied = true) }
            }
        default: denied = true
        }
    }

    private func pick(front: Bool) -> AVCaptureDevice? {
        if front { return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) }
        let types: [AVCaptureDevice.DeviceType] = [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]
        return AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: .back).devices.first
    }

    private func configure() {
        let wantFront = front
        queue.async {
            self.session.beginConfiguration()
            self.session.sessionPreset = .photo
            for i in self.session.inputs { self.session.removeInput(i) }
            let dev = self.pick(front: wantFront)
            if let dev, let input = try? AVCaptureDeviceInput(device: dev), self.session.canAddInput(input) {
                self.session.addInput(input)
            }
            if self.session.outputs.isEmpty, self.session.canAddOutput(self.output) {
                self.session.addOutput(self.output)
                self.output.maxPhotoQualityPrioritization = .quality
            }
            self.session.commitConfiguration()
            self.device = dev
            var lenses: [Double] = [1]
            var wide: CGFloat = 1
            if let dev {
                let switches = dev.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat(truncating: $0) }
                let types = dev.constituentDevices.map(\.deviceType)
                if types.contains(.builtInUltraWideCamera), let first = switches.first {
                    wide = first
                    lenses = [0.5, 1]
                }
                lenses.append(2)
                if types.contains(.builtInTelephotoCamera) {
                    let tele = (types.contains(.builtInUltraWideCamera) ? switches.dropFirst().first : switches.first) ?? 0
                    let t = Double((tele / wide).rounded())
                    if t > 2 { lenses.append(t) }
                }
                if wantFront { lenses = [1] }
                try? dev.lockForConfiguration()
                dev.videoZoomFactor = max(dev.minAvailableVideoZoomFactor, min(wide, dev.maxAvailableVideoZoomFactor))
                if dev.isFocusModeSupported(.continuousAutoFocus) { dev.focusMode = .continuousAutoFocus }
                if dev.isExposureModeSupported(.continuousAutoExposure) { dev.exposureMode = .continuousAutoExposure }
                dev.setExposureTargetBias(0, completionHandler: nil)
                dev.unlockForConfiguration()
            }
            self.wideFactor = wide
            if !self.session.isRunning { self.session.startRunning() }
            let flash = dev?.hasFlash ?? false
            let range = (dev?.minExposureTargetBias ?? -2)...(dev?.maxExposureTargetBias ?? 2)
            DispatchQueue.main.async {
                self.lenses = lenses
                self.zoom = 1
                self.hasFlash = flash
                self.exposure = 0
                self.exposureRange = max(range.lowerBound, -2)...min(range.upperBound, 2)
                self.running = true
            }
        }
    }

    func flip() { front.toggle(); configure() }

    func resume() { queue.async { if !self.session.isRunning, self.device != nil { self.session.startRunning() } }; running = true }

    func stop() { queue.async { if self.session.isRunning { self.session.stopRunning() } }; running = false }

    /// 画面上の倍率（0.5〜）でズーム。ramp はボタンでの切り替えのときに滑らかに動かす
    func setZoom(_ display: Double, ramp: Bool = false) {
        guard let dev = device else { return }
        let lo = Double(dev.minAvailableVideoZoomFactor / wideFactor)
        let hi = Double(min(dev.maxAvailableVideoZoomFactor, wideFactor * 10) / wideFactor)
        let v = max(lo, min(display, hi))
        zoom = v
        let factor = CGFloat(v) * wideFactor
        queue.async {
            guard (try? dev.lockForConfiguration()) != nil else { return }
            if ramp { dev.ramp(toVideoZoomFactor: factor, withRate: 12) } else { dev.videoZoomFactor = factor }
            dev.unlockForConfiguration()
        }
    }

    /// タップした所に合わせてピントと明るさを決める（point はプレビュー上の座標）
    func focus(at point: CGPoint) {
        guard let dev = device, let layer = previewLayer else { return }
        let p = layer.captureDevicePointConverted(fromLayerPoint: point)
        exposure = 0
        queue.async {
            guard (try? dev.lockForConfiguration()) != nil else { return }
            if dev.isFocusPointOfInterestSupported { dev.focusPointOfInterest = p }
            if dev.isFocusModeSupported(.autoFocus) { dev.focusMode = .autoFocus }
            if dev.isExposurePointOfInterestSupported { dev.exposurePointOfInterest = p }
            if dev.isExposureModeSupported(.continuousAutoExposure) { dev.exposureMode = .continuousAutoExposure }
            dev.setExposureTargetBias(0, completionHandler: nil)
            dev.isSubjectAreaChangeMonitoringEnabled = true
            dev.unlockForConfiguration()
        }
    }

    func setExposure(_ bias: Float) {
        guard let dev = device else { return }
        let v = max(exposureRange.lowerBound, min(bias, exposureRange.upperBound))
        exposure = v
        queue.async {
            guard (try? dev.lockForConfiguration()) != nil else { return }
            dev.setExposureTargetBias(v, completionHandler: nil)
            dev.unlockForConfiguration()
        }
    }

    func shoot(flash: Bool, _ done: @escaping (UIImage?) -> Void) {
        onPhoto = done
        let mirror = front
        queue.async {
            let s = AVCapturePhotoSettings()
            if flash, self.output.supportedFlashModes.contains(.on) { s.flashMode = .on }
            s.photoQualityPrioritization = .balanced
            if let c = self.output.connection(with: .video) {
                c.videoRotationAngle = 90
                if c.isVideoMirroringSupported { c.isVideoMirrored = mirror }
            }
            self.output.capturePhoto(with: s, delegate: self)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let img = photo.fileDataRepresentation().flatMap { UIImage(data: $0) }
        DispatchQueue.main.async { self.onPhoto?(img?.normalized()); self.onPhoto = nil }
    }
}

extension UIImage {
    /// 向きの情報を画素に焼き込む
    func normalized() -> UIImage {
        if imageOrientation == .up { return self }
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1
        return UIGraphicsImageRenderer(size: size, format: fmt).image { _ in draw(in: CGRect(origin: .zero, size: size)) }
    }

    /// 縦横比 aspect（幅/高さ）で中央を切り抜き、幅 width で描き直す。描き直すので位置情報などのメタデータは残らない
    func covered(aspect: CGFloat, width: CGFloat) -> UIImage {
        let src = normalized()
        let w = src.size.width, h = src.size.height
        var crop = CGRect(x: 0, y: 0, width: w, height: h)
        if w / h > aspect { crop.size.width = h * aspect; crop.origin.x = (w - crop.width) / 2 }
        else { crop.size.height = w / aspect; crop.origin.y = (h - crop.height) / 2 }
        let outW = min(width, crop.width * src.scale)
        let out = CGSize(width: outW.rounded(), height: (outW / aspect).rounded())
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1; fmt.opaque = true
        return UIGraphicsImageRenderer(size: out, format: fmt).image { _ in
            let k = out.width / crop.width
            src.draw(in: CGRect(x: -crop.minX * k, y: -crop.minY * k, width: w * k, height: h * k))
        }
    }
}

struct CameraPreview: UIViewRepresentable {
    let camera: Camera
    final class V: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
    func makeUIView(context: Context) -> V {
        let v = V()
        v.preview.session = camera.session
        v.preview.videoGravity = .resizeAspectFill
        camera.previewLayer = v.preview
        return v
    }
    func updateUIView(_ uiView: V, context: Context) { camera.previewLayer = uiView.preview }
}
