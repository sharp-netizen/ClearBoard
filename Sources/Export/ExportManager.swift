import SwiftUI
import CoreGraphics
import Quartz

// MARK: - Export Format
enum ExportFormat: String, CaseIterable, Identifiable {
    case png = "PNG"
    case pdf = "PDF"
    case svg = "SVG"
    
    var id: String { rawValue }
    
    var fileExtension: String {
        switch self {
        case .png: return "png"
        case .pdf: return "pdf"
        case .svg: return "svg"
        }
    }
    
    var mimeType: String {
        switch self {
        case .png: return "image/png"
        case .pdf: return "application/pdf"
        case .svg: return "image/svg+xml"
        }
    }
    
    var systemImage: String {
        switch self {
        case .png: return "photo"
        case .pdf: return "doc.text"
        case .svg: return "vector.square"
        }
    }
}

// MARK: - Export Settings
struct ExportSettings {
    var format: ExportFormat = .png
    var includeBackground: Bool = true
    var backgroundColor: Color = .white
    var scale: CGFloat = 2.0 // Retina quality
    
    static let `default` = ExportSettings()
    
    static let presets: [(name: String, settings: ExportSettings)] = [
        ("Screen (1x)", ExportSettings(scale: 1.0)),
        ("Retina (2x)", ExportSettings(scale: 2.0)),
        ("Print (4x)", ExportSettings(scale: 4.0))
    ]
}

// MARK: - Export Result
struct ExportResult {
    let url: URL
    let format: ExportFormat
    let sizeBytes: Int
    
    var formattedSize: String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: Int64(sizeBytes))
    }
}

// MARK: - Export Manager
final class ExportManager: ObservableObject {
    static let shared = ExportManager()
    
    @Published var isExporting = false
    @Published var lastExportResult: ExportResult?
    @Published var settings: ExportSettings = .default
    
    private let exportQueue = DispatchQueue(label: "com.clearboard.export", qos: .userInitiated)
    
    private init() {}
    
    // MARK: - Public API
    func captureAndExport() async throws -> ExportResult {
        await MainActor.run {
            isExporting = true
        }
        
        defer {
            Task { @MainActor in
                isExporting = false
            }
        }
        
        // Capture screen
        let screenshot: CGImage? = captureScreen()
        
        // Render annotations
        let annotatedImage = renderWithAnnotations(screenshot: screenshot)
        
        // Export to file
        let result = try await exportToFile(image: annotatedImage, settings: settings)
        
        await MainActor.run {
            lastExportResult = result
        }
        
        return result
    }
    
    func exportToClipboard() async throws {
        await MainActor.run {
            isExporting = true
        }
        
        defer {
            Task { @MainActor in
                isExporting = false
            }
        }
        
        let screenshot: CGImage? = captureScreen()
        let annotatedImage = renderWithAnnotations(screenshot: screenshot)
        
        await copyToClipboard(image: annotatedImage)
    }
    
    // MARK: - Private Methods
    private func captureScreen() -> CGImage? {
        var displayCount: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &displayCount)
        
        var activeDisplays = [CGDirectDisplayID](repeating: 0, count: Int(displayCount))
        CGGetActiveDisplayList(displayCount, &activeDisplays, nil)
        
        guard let mainDisplay = activeDisplays.first else { return nil }
        
        let screenRect = CGDisplayBounds(mainDisplay)
        guard let image = CGDisplayCreateImage(mainDisplay, rect: screenRect) else { return nil }
        
        return image
    }
    
    private func renderWithAnnotations(screenshot: CGImage?, scale: CGFloat = 2.0) -> CGImage {
        let size: CGSize
        
        if let screenshot = screenshot {
            size = CGSize(width: screenshot.width, height: screenshot.height)
        } else {
            let screenSize = NSScreen.main?.frame.size ?? CGSize(width: 1920, height: 1080)
            size = CGSize(width: screenSize.width * scale, height: screenSize.height * scale)
        }
        
        #if os(iOS)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            if let screenshot = screenshot {
                context.cgContext.scaleBy(x: scale, y: scale)
                let rect = CGRect(origin: .zero, size: CGSize(
                    width: CGFloat(screenshot.width) / scale,
                    height: CGFloat(screenshot.height) / scale
                ))
                context.cgContext.draw(screenshot, in: rect)
            } else {
                UIColor(settings.backgroundColor).setFill()
                context.fill(CGRect(origin: .zero, size: size))
            }
            DrawingManager.shared.render(in: context.cgContext)
        }
        #else
        guard let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                                      bitsPerComponent: 8, bytesPerRow: Int(size.width) * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return screenshot ?? CGImage.createPlaceholder(width: Int(size.width), height: Int(size.height))
        }
        
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: scale, y: -scale)
        
        if let screenshot = screenshot {
            let rect = CGRect(origin: .zero, size: CGSize(
                width: CGFloat(screenshot.width) / scale,
                height: CGFloat(screenshot.height) / scale
            ))
            context.draw(screenshot, in: rect)
        } else {
            let nsColor = NSColor(settings.backgroundColor)
            context.setFillColor(nsColor.cgColor)
            context.fill(CGRect(origin: .zero, size: CGSize(
                width: size.width / scale,
                height: size.height / scale
            )))
        }
        DrawingManager.shared.render(in: context)
        return context.makeImage() ?? screenshot ?? CGImage.createPlaceholder(width: Int(size.width), height: Int(size.height))
        #endif
    }
    
    private func exportToFile(image: CGImage, settings: ExportSettings) async throws -> ExportResult {
        let filename = "ClearBoard-\(Date().ISO8601Format()).\(settings.format.fileExtension)"
        let tempDir = FileManager.default.temporaryDirectory
        let fileURL = tempDir.appendingPathComponent(filename)
        
        switch settings.format {
        case .png:
            try exportPNG(image: image, to: fileURL, scale: settings.scale)
        case .pdf:
            try exportPDF(image: image, to: fileURL, scale: settings.scale)
        case .svg:
            try exportSVG(to: fileURL)
        }
        
        let fileAttributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        let fileSize = fileAttributes[.size] as? Int ?? 0
        
        return ExportResult(
            url: fileURL,
            format: settings.format,
            sizeBytes: fileSize
        )
    }
    
    private func exportPNG(image: CGImage, to url: URL, scale: CGFloat) throws {
        let bitmapRep = NSBitmapImageRep(cgImage: image)
        bitmapRep.size = CGSize(
            width: image.width / Int(scale),
            height: image.height / Int(scale)
        )
        
        guard let pngData = bitmapRep.representation(using: .png, properties: [:]) else {
            throw ExportError.encodingFailed
        }
        
        try pngData.write(to: url)
    }
    
    private func exportPDF(image: CGImage, to url: URL, scale: CGFloat) throws {
        let pageRect = CGRect(
            x: 0,
            y: 0,
            width: CGFloat(image.width) / scale,
            height: CGFloat(image.height) / scale
        )
        
        let consumer = CGDataConsumer(url: url as CFURL)!
        var mediaBox = pageRect
        guard let pdfContext = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw ExportError.encodingFailed
        }
        
        pdfContext.beginPDFPage(nil)
        pdfContext.translateBy(x: 0, y: pageRect.height)
        pdfContext.scaleBy(x: 1/scale, y: -1/scale)
        
        let nsImage = NSImage(cgImage: image, size: .zero)
        nsImage.draw(in: CGRect(origin: .zero, size: pageRect.size))
        
        pdfContext.endPDFPage()
        pdfContext.closePDF()
    }
    
    private func exportSVG(to url: URL) throws {
        // SVG export for vector graphics
        let elements = DrawingManager.shared.elements
        
        var svgContent = """
        <?xml version="1.0" encoding="UTF-8"?>
        <svg xmlns="http://www.w3.org/2000/svg" width="1920" height="1080" viewBox="0 0 1920 1080">
        <defs>
        </defs>
        """
        
        for element in elements {
            svgContent += svgPath(for: element)
        }
        
        svgContent += "\n</svg>"
        
        try svgContent.write(to: url, atomically: true, encoding: .utf8)
    }
    
    private func svgPath(for element: DrawingElement) -> String {
        guard element.points.count > 1 else { return "" }
        
        let color = element.settings.color
        let components = color.components ?? [0, 0, 0, 1]
        let red = Int((components.count > 0 ? components[0] : 0) * 255)
        let green = Int((components.count > 1 ? components[1] : 0) * 255)
        let blue = Int((components.count > 2 ? components[2] : 0) * 255)
        let opacity = element.settings.opacity
        let strokeWidth = element.settings.width
        
        var pathData = "M \(Int(element.points[0].x)) \(Int(element.points[0].y))"
        
        for point in element.points.dropFirst() {
            pathData += " L \(Int(point.x)) \(Int(point.y))"
        }
        
        switch element.tool {
        case .arrow:
            return """
            <path d="\(pathData)" stroke="rgb(\(red),\(green),\(blue))" stroke-width="\(strokeWidth)" fill="none" opacity="\(opacity)"/>
            <circle cx="\(Int(element.points.last!.x))" cy="\(Int(element.points.last!.y))" r="\(strokeWidth * 2)" fill="rgb(\(red),\(green),\(blue))"/>
            """
        default:
            return """
            <path d="\(pathData)" stroke="rgb(\(red),\(green),\(blue))" stroke-width="\(strokeWidth)" fill="none" opacity="\(opacity)"/>
            """
        }
    }
    
    @MainActor
    private func copyToClipboard(image: CGImage) {
        #if os(macOS)
        let uiImage = NSImage(cgImage: image, size: .zero)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([uiImage])
        #else
        let uiImage = UIImage(cgImage: image)
        UIPasteboard.general.image = uiImage
        #endif
    }
}

// MARK: - Export Error
enum ExportError: LocalizedError {
    case captureFailed
    case encodingFailed
    case writeFailed
    
    var errorDescription: String? {
        switch self {
        case .captureFailed:
            return "Failed to capture screen"
        case .encodingFailed:
            return "Failed to encode image"
        case .writeFailed:
            return "Failed to write file"
        }
    }
}

// MARK: - DrawingManager Extension for Export
extension DrawingManager {
    func render(in context: CGContext) {
        for element in elements {
            guard element.points.count > 1 else { continue }
            
            context.setStrokeColor(element.settings.color)
            context.setLineWidth(element.settings.width * element.settings.opacity)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            
            context.move(to: element.points[0])
            
            if element.points.count == 2 {
                context.addLine(to: element.points[1])
            } else {
                for point in element.points.dropFirst() {
                    context.addLine(to: point)
                }
            }
            
            context.strokePath()
        }
    }
}
