import UIKit
import Vision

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
