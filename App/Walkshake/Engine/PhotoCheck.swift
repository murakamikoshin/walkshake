import UIKit
import Vision
import CoreImage
import CoreImage.CIFilterBuiltins

/// 撮った写真の確認：人が写っているか、文字が写っているか（iPhoneの中だけで判定）
enum PhotoCheck {
    struct Result { var person = false; var text = false }

    static func check(_ image: UIImage) async -> Result {
        guard let cg = image.cgImage else { return Result() }
        return await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                var r = Result()
                let human = VNDetectHumanRectanglesRequest()
                human.upperBodyOnly = false
                let face = VNDetectFaceRectanglesRequest()
                let text = VNRecognizeTextRequest()
                text.recognitionLevel = .fast
                let h = VNImageRequestHandler(cgImage: cg, orientation: .up)
                try? h.perform([human, face, text])
                let people = (human.results ?? []).filter { $0.confidence > 0.5 }
                r.person = !people.isEmpty || !(face.results ?? []).isEmpty
                let words = (text.results ?? []).compactMap { $0.topCandidates(1).first }.filter { $0.confidence > 0.5 && $0.string.count >= 3 }
                r.text = !words.isEmpty
                cont.resume(returning: r)
            }
        }
    }
}

/// 加工：なし／明るく／フィルム／モノクロ／ぼかす
enum PhotoFilter: String, CaseIterable, Identifiable {
    case none = "なし", bright = "明るく", film = "フィルム", mono = "モノクロ", blur = "ぼかす"
    var id: String { rawValue }

    private static let ctx = CIContext()

    func apply(_ image: UIImage) -> UIImage {
        guard self != .none, let cg = image.cgImage else { return image }
        var ci = CIImage(cgImage: cg)
        let ext = ci.extent
        switch self {
        case .none: break
        case .bright:
            let f = CIFilter.colorControls(); f.inputImage = ci; f.brightness = 0.06; f.contrast = 1.05; f.saturation = 1.12
            ci = f.outputImage ?? ci
            let e = CIFilter.exposureAdjust(); e.inputImage = ci; e.ev = 0.35
            ci = e.outputImage ?? ci
        case .film:
            let f = CIFilter.photoEffectChrome(); f.inputImage = ci
            ci = f.outputImage ?? ci
            let v = CIFilter.vignette(); v.inputImage = ci; v.intensity = 0.8; v.radius = 2
            ci = v.outputImage ?? ci
            let w = CIFilter.temperatureAndTint(); w.inputImage = ci; w.neutral = CIVector(x: 6500, y: 0); w.targetNeutral = CIVector(x: 5600, y: 0)
            ci = w.outputImage ?? ci
        case .mono:
            let f = CIFilter.photoEffectNoir(); f.inputImage = ci
            ci = f.outputImage ?? ci
        case .blur:
            let f = CIFilter.gaussianBlur(); f.inputImage = ci.clampedToExtent(); f.radius = Float(ext.width / 60)
            ci = (f.outputImage ?? ci).cropped(to: ext)
        }
        guard let out = Self.ctx.createCGImage(ci, from: ext) else { return image }
        return UIImage(cgImage: out)
    }
}

extension UIImage {
    /// 正方形に切り出して長辺 side に縮める（位置情報などのメタデータはここで全部消える）
    func squared(_ side: CGFloat) -> UIImage {
        let s = min(size.width, size.height)
        let crop = CGRect(x: (size.width - s) / 2, y: (size.height - s) / 2, width: s, height: s)
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: fmt).image { _ in
            self.draw(in: CGRect(x: -crop.minX * side / s, y: -crop.minY * side / s, width: size.width * side / s, height: size.height * side / s))
        }
    }

    /// 縦横比 aspect（幅/高さ）で真ん中を切り出して、幅 width に縮める（メタデータはここで全部消える）
    func cropped(aspect: CGFloat, width: CGFloat) -> UIImage {
        var w = size.width, h = w / aspect
        if h > size.height { h = size.height; w = h * aspect }
        let crop = CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
        let outW = min(width, w), outH = outW / aspect
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: outW, height: outH), format: fmt).image { _ in
            let k = outW / w
            self.draw(in: CGRect(x: -crop.minX * k, y: -crop.minY * k, width: size.width * k, height: size.height * k))
        }
    }

    /// 画面に見えていた範囲に合わせて切り出す。visible は写真の幅のうち見えていた割合（0〜1）
    func cropped(aspect: CGFloat, visible: CGFloat, width: CGFloat) -> UIImage {
        var w = size.width * min(1, max(0.1, visible)), h = w / aspect
        if h > size.height { h = size.height; w = h * aspect }
        let crop = CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
        let outW = min(width, w), outH = outW / aspect
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: outW, height: outH), format: fmt).image { _ in
            let k = outW / w
            self.draw(in: CGRect(x: -crop.minX * k, y: -crop.minY * k, width: size.width * k, height: size.height * k))
        }
    }

    func jpegBase64(_ q: CGFloat = 0.72) -> String? { jpegData(compressionQuality: q)?.base64EncodedString() }
}
