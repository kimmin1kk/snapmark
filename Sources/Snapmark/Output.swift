import AppKit

enum Output {
    /// 저장 폴더: ~/Pictures/Snapmark
    static var folder: URL {
        FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Snapmark", isDirectory: true)
    }

    /// Retina 배율을 해상도 정보(DPI)에 담아, 붙여 넣었을 때 화면에서 본 크기로 나오게 한다
    private static func rep(_ image: CGImage, scale: CGFloat) -> NSBitmapImageRep {
        let rep = NSBitmapImageRep(cgImage: image)
        rep.size = NSSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
        return rep
    }

    static func copy(_ image: CGImage, scale: CGFloat) {
        let r = rep(image, scale: scale)
        let item = NSPasteboardItem()
        if let png = r.representation(using: .png, properties: [:]) { item.setData(png, forType: .png) }
        if let tiff = r.tiffRepresentation { item.setData(tiff, forType: .tiff) }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects([item])
    }

    @discardableResult
    static func save(_ image: CGImage, scale: CGFloat) throws -> URL {
        guard let png = rep(image, scale: scale).representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let stem = "Snapmark \(formatter.string(from: Date()))"
        var url = folder.appendingPathComponent("\(stem).png")
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = folder.appendingPathComponent("\(stem) (\(n)).png")
            n += 1
        }
        try png.write(to: url, options: .atomic)
        return url
    }
}
