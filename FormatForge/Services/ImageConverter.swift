import Foundation
import ImageIO
import CoreGraphics
import UniformTypeIdentifiers

struct ImageConverter {
    static func inspect(_ input: URL) -> ImageSummary? {
        guard let source = CGImageSourceCreateWithURL(input as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else { return nil }
        let rotated = (5...8).contains(properties[kCGImagePropertyOrientation] as? Int ?? 1)
        let bytes = Int64((try? input.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        return .init(width: rotated ? height : width, height: rotated ? width : height, frames: CGImageSourceGetCount(source), bytes: bytes, format: (CGImageSourceGetType(source) as String?) ?? input.pathExtension)
    }
    static func canHandle(input: URL, format: OutputFormat) -> Bool {
        guard let uti = format.imageUTI, (CGImageDestinationCopyTypeIdentifiers() as! [String]).contains(uti) else { return false }
        return CGImageSourceCreateWithURL(input as CFURL, nil) != nil
    }
    static func convert(input: URL, output: URL, format: OutputFormat, options: ConversionOptions) throws {
        try Task.checkCancellation()
        guard let uti = format.imageUTI, let source = CGImageSourceCreateWithURL(input as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { throw ForgeError.message("无法读取此图片。") }
        let sourceCount = CGImageSourceGetCount(source)
        let animated = sourceCount > 1
        let supportsMultiple = ["gif", "tiff"].contains(format.id)
        if animated && options.preserveAnimation && !supportsMultiple { throw ForgeError.message("此图片含多帧。请选择 GIF／TIFF 保留多帧，或关闭“保留动图／多帧”后仅导出第一帧。") }
        let count = options.preserveAnimation && supportsMultiple ? sourceCount : 1
        guard let destination = CGImageDestinationCreateWithURL(output as CFURL, uti as CFString, count, nil) else { throw ForgeError.message("系统无法创建此图片格式。") }
        // Retain animation timing even when removing personal metadata.
        if let properties = CGImageSourceCopyProperties(source, nil) as? [CFString: Any] {
            var global: [CFString: Any] = [:]
            if let gif = properties[kCGImagePropertyGIFDictionary] { global[kCGImagePropertyGIFDictionary] = gif }
            if !options.stripMetadata { global = properties }
            CGImageDestinationSetProperties(destination, global as CFDictionary)
        }
        for index in 0..<count {
            try Task.checkCancellation()
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any] ?? [:]
            let width = properties[kCGImagePropertyPixelWidth] as? Int ?? 0
            let height = properties[kCGImagePropertyPixelHeight] as? Int ?? 0
            let rotated = (5...8).contains(properties[kCGImagePropertyOrientation] as? Int ?? 1)
            let target = ImageSummary.outputSize(width: rotated ? height : width, height: rotated ? width : height, scale: options.imageScale ?? 1, maxEdge: options.imageMaxEdge)
            let edge = max(target.width, target.height)
            // ImageIO applies EXIF orientation while decoding the thumbnail, avoiding rotated exports.
            let settings: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: max(1, edge), kCGImageSourceShouldCacheImmediately: true]
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, index, settings as CFDictionary) else { throw ForgeError.message("图片第 \(index + 1) 帧解码失败。") }
            var outputProperties: [CFString: Any] = options.stripMetadata ? [:] : properties
            outputProperties[kCGImagePropertyOrientation] = 1
            outputProperties[kCGImagePropertyPixelWidth] = target.width
            outputProperties[kCGImagePropertyPixelHeight] = target.height
            outputProperties[kCGImageDestinationLossyCompressionQuality] = options.imageQuality
            if let gif = properties[kCGImagePropertyGIFDictionary] { outputProperties[kCGImagePropertyGIFDictionary] = gif }
            var rendered = image
            if format.id == "jpeg" || image.width != target.width || image.height != target.height {
                let alpha = format.id == "jpeg" ? CGImageAlphaInfo.noneSkipLast : .premultipliedLast
                guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
                      let context = CGContext(data: nil, width: target.width, height: target.height, bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace, bitmapInfo: alpha.rawValue) else { throw ForgeError.message("无法分配图片缩放所需内存，请减小输出分辨率。") }
                let rect = CGRect(x: 0, y: 0, width: target.width, height: target.height)
                if format.id == "jpeg" { context.setFillColor(CGColor(gray: 1, alpha: 1)); context.fill(rect) }
                context.interpolationQuality = .high
                context.draw(image, in: rect)
                guard let resized = context.makeImage() else { throw ForgeError.message("图片缩放失败。") }
                rendered = resized
            }
            CGImageDestinationAddImage(destination, rendered, outputProperties as CFDictionary)
        }
        guard CGImageDestinationFinalize(destination) else { throw ForgeError.message("图片编码失败；请尝试其他格式或较小尺寸。") }
        try Task.checkCancellation()
    }
}
