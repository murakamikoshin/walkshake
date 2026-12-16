import CoreImage
import UIKit

/// 同じ CIContext を使い、原画・サムネイルともにメインスレッドの外で現像する。
actor LookRenderer {
    static let shared = LookRenderer()
    private let context = CIContext(options: [
        .cacheIntermediates: false,
        .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!
    ])

    func render(_ photo: UIImage, edit: PhotoEdit) -> UIImage? {
        guard let look = edit.look, !edit.isOriginal else { return photo }
        guard let cg = photo.cgImage, !Task.isCancelled else { return nil }
        let source = CIImage(cgImage: cg)
        let bounds = source.extent
        var output = base(source, effect: look.effect).cropped(to: bounds)
        output = output.applyingFilter("CIColorControls", parameters: [
            "inputBrightness": look.light, "inputContrast": look.contrast, "inputSaturation": look.saturation
        ])
        let scale = CGFloat(1 - look.lift)
        let warmth = CGFloat(look.warmth), tint = CGFloat(look.tint), lift = CGFloat(look.lift)
        output = output.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: scale + warmth * 0.62 + tint * 0.28, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: scale - tint * 0.55, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: scale - warmth * 0.72 + tint * 0.24, w: 0),
            "inputBiasVector": CIVector(x: lift + warmth * 0.19, y: lift - tint * 0.16, z: lift - warmth * 0.19, w: 0)
        ])
        if look.glow > 0 {
            output = output.clampedToExtent().applyingFilter("CIBloom", parameters: [
                "inputRadius": bounds.width / 30, "inputIntensity": look.glow
            ]).cropped(to: bounds)
        }
        if look.vignette > 0 {
            output = output.applyingFilter("CIVignette", parameters: ["inputIntensity": look.vignette, "inputRadius": 2])
        }
        if edit.intensity < 1 {
            output = source.applyingFilter("CIDissolveTransition", parameters: [
                "inputTargetImage": output, "inputTime": edit.intensity
            ])
        }
        guard !Task.isCancelled, let result = context.createCGImage(output, from: bounds) else { return nil }
        return UIImage(cgImage: result)
    }

    /// フィルターと色の調整をかけた写真（文字やペンは含まない）
    func renderStudio(_ photo: UIImage, edit: PhotoEdit, tune: [Double]) -> UIImage? {
        let filtered: UIImage
        if edit.isOriginal { filtered = photo } else {
            guard let r = render(photo, edit: edit) else { return nil }
            filtered = r
        }
        guard tune.contains(where: { $0 != 0 }) else { return filtered }
        guard let cg = filtered.cgImage, !Task.isCancelled else { return nil }
        let source = CIImage(cgImage: cg)
        let bounds = source.extent
        let t = tune + Array(repeating: 0, count: max(0, 6 - tune.count))
        var out = source.applyingFilter("CIColorControls", parameters: [
            "inputBrightness": t[0] / 100 * 0.22,
            "inputContrast": 1 + t[1] / 100 * 0.35,
            "inputSaturation": max(0, 1 + t[2] / 100)
        ])
        let w = CGFloat(t[3] / 100 * 0.14), f = CGFloat(t[4] / 100)
        let sc = 1 - f * 0.24
        out = out.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: sc * (1 + w), y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: sc, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: sc * (1 - w), w: 0),
            "inputBiasVector": CIVector(x: f * 0.2 + w * 0.04, y: f * 0.19, z: f * 0.18 - w * 0.04, w: 0)
        ])
        if t[5] > 0 {
            let g = CGFloat(t[5] / 100)
            let noise = CIFilter(name: "CIRandomGenerator")!.outputImage!.cropped(to: bounds)
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: 1, y: 0, z: 0, w: 0),
                    "inputGVector": CIVector(x: 1, y: 0, z: 0, w: 0),
                    "inputBVector": CIVector(x: 1, y: 0, z: 0, w: 0),
                    "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                    "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: g * 0.55)
                ])
            out = noise.applyingFilter("CISoftLightBlendMode", parameters: [kCIInputBackgroundImageKey: out]).cropped(to: bounds)
        }
        guard !Task.isCancelled, let result = context.createCGImage(out, from: bounds) else { return nil }
        return UIImage(cgImage: result)
    }

    /// モザイク用。写真全体を大きな升目にした画像（なぞった所だけ見せる）
    func pixelated(_ photo: UIImage) -> UIImage? {
        guard let cg = photo.cgImage else { return nil }
        let source = CIImage(cgImage: cg)
        let rect = source.extent
        let out = source.clampedToExtent().applyingFilter("CIPixellate", parameters: [
            "inputCenter": CIVector(x: rect.midX, y: rect.midY), "inputScale": max(8, rect.width / 30)
        ]).cropped(to: rect)
        guard let result = context.createCGImage(out, from: rect) else { return nil }
        return UIImage(cgImage: result)
    }

    private func base(_ source: CIImage, effect: PhotoLook.Effect) -> CIImage {
        switch effect {
        case .none: return source
        case .chrome: return source.applyingFilter("CIPhotoEffectChrome")
        case .fade: return source.applyingFilter("CIPhotoEffectFade")
        case .instant: return source.applyingFilter("CIPhotoEffectInstant")
        case .process: return source.applyingFilter("CIPhotoEffectProcess")
        case .transfer: return source.applyingFilter("CIPhotoEffectTransfer")
        case .noir: return source.applyingFilter("CIPhotoEffectNoir")
        case .tonal: return source.applyingFilter("CIPhotoEffectTonal")
        case .mono: return source.applyingFilter("CIPhotoEffectMono")
        case .sepia: return source.applyingFilter("CISepiaTone", parameters: ["inputIntensity": 1])
        case .blur: return source.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: ["inputRadius": source.extent.width / 60])
        case .pixel:
            let rect = source.extent
            return source.clampedToExtent().applyingFilter("CIPixellate", parameters: [
                "inputCenter": CIVector(x: rect.midX, y: rect.midY), "inputScale": rect.width / 34
            ])
        case .comic: return source.applyingFilter("CIComicEffect")
        case .poster: return source.applyingFilter("CIColorPosterize", parameters: ["inputLevels": 5])
        case .edges: return source.applyingFilter("CIEdges", parameters: ["inputIntensity": 4])
        case .invert: return source.applyingFilter("CIColorInvert")
        }
    }
}
