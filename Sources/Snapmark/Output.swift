import AppKit

enum Output {
    /// 저장 폴더: 기본 ~/Pictures/Snapmark, 메뉴의 저장 위치에서 바꿀 수 있다
    static var folder: URL { SaveLocation.screenshots.url }

    /// Retina 배율을 해상도 정보(DPI)에 담아, 붙여 넣었을 때 화면에서 본 크기로 나오게 한다
    private static func rep(_ image: CGImage, scale: CGFloat) -> NSBitmapImageRep {
        let rep = NSBitmapImageRep(cgImage: image)
        rep.size = NSSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
        return rep
    }

    /// 화면에서 본 크기(DPI)가 담긴 PNG
    static func png(_ image: CGImage, scale: CGFloat) -> Data? {
        rep(image, scale: scale).representation(using: .png, properties: [:])
    }

    static func copy(_ image: CGImage, scale: CGFloat) {
        write(rep(image, scale: scale))
    }

    /// 기록에 남긴 PNG를 다시 복사한다 (PNG에 담긴 DPI로 크기를 되살린다)
    static func copy(pngAt url: URL) -> Bool {
        guard let data = try? Data(contentsOf: url), let r = NSBitmapImageRep(data: data) else { return false }
        write(r)
        return true
    }

    private static func write(_ r: NSBitmapImageRep) {
        let item = NSPasteboardItem()
        if let png = r.representation(using: .png, properties: [:]) { item.setData(png, forType: .png) }
        if let tiff = r.tiffRepresentation { item.setData(tiff, forType: .tiff) }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects([item])
    }

    @discardableResult
    static func save(_ image: CGImage, scale: CGFloat) throws -> URL {
        guard let png = png(image, scale: scale) else { throw CocoaError(.fileWriteUnknown) }
        return try save(png: png)
    }

    /// PNG 데이터를 스크린샷 폴더에 "Snapmark 날짜 시각.png"로 저장한다
    @discardableResult
    static func save(png: Data) throws -> URL {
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
