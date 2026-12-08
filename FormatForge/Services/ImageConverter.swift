import Foundation
import ImageIO
import CoreGraphics
import UniformTypeIdentifiers

struct ImageConverter {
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
            let edge = options.imageMaxEdge > 0 ? options.imageMaxEdge : max(width, height)
            // ImageIO applies EXIF orientation while decoding the thumbnail, avoiding rotated exports.
            let settings: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: max(1, edge), kCGImageSourceShouldCacheImmediately: true]
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, index, settings as CFDictionary) else { throw ForgeError.message("图片第 \(index + 1) 帧解码失败。") }
            var outputProperties: [CFString: Any] = options.stripMetadata ? [:] : properties
            outputProperties[kCGImagePropertyOrientation] = 1
            outputProperties[kCGImageDestinationLossyCompressionQuality] = options.imageQuality
            if let gif = properties[kCGImagePropertyGIFDictionary] { outputProperties[kCGImagePropertyGIFDictionary] = gif }
            var rendered = image
            if format.id == "jpeg", let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
               let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) {
                context.setFillColor(CGColor(gray: 1, alpha: 1))
                context.fill(CGRect(x: 0, y: 0, width: image.width, height: image.height))
                context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
                if let flattened = context.makeImage() { rendered = flattened }
            }
            CGImageDestinationAddImage(destination, rendered, outputProperties as CFDictionary)
        }
        guard CGImageDestinationFinalize(destination) else { throw ForgeError.message("图片编码失败；请尝试其他格式或较小尺寸。") }
        try Task.checkCancellation()
    }
}
