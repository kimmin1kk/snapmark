import CoreGraphics
import Testing
@testable import SnapmarkCore

@Suite struct BoxAnnotationTests {
    let rect = Annotation(shape: .rectangle(CGRect(x: 10, y: 10, width: 100, height: 50)), color: .red, lineWidth: 4)
    let mosaic = Annotation(shape: .mosaic(CGRect(x: 30, y: 20, width: 20, height: 20)), color: .red, lineWidth: 4)
    let arrow = Annotation(shape: .arrow(from: .zero, to: CGPoint(x: 50, y: 50)), color: .red, lineWidth: 4)

    @Test func findsOnlySameToolContainingPoint() {
        let list = [rect, mosaic, arrow]
        #expect(boxAnnotationIndex(at: CGPoint(x: 40, y: 30), in: list, tool: .mosaic) == 1)
        #expect(boxAnnotationIndex(at: CGPoint(x: 40, y: 30), in: list, tool: .rectangle) == 0)
        #expect(boxAnnotationIndex(at: CGPoint(x: 90, y: 50), in: list, tool: .mosaic) == nil)
        #expect(boxAnnotationIndex(at: CGPoint(x: 20, y: 20), in: list, tool: .arrow) == nil)
    }

    @Test func settingBoxRectKeepsShapeKind() {
        var m = mosaic
        m.boxRect = CGRect(x: 100, y: 100, width: -40, height: 30)
        #expect(m.shape == .mosaic(CGRect(x: 60, y: 100, width: 40, height: 30)))
        var a = arrow
        a.boxRect = CGRect(x: 0, y: 0, width: 5, height: 5)
        #expect(a == arrow)
    }
}

@Suite struct ExportSizeTests {
    @Test func fixedRatiosHitStandardSizes() {
        #expect(AspectRatio.landscape16x9.exportSize(canvas: CGSize(width: 1414, height: 794), shortSide: 1080) == CGSize(width: 1920, height: 1080))
        #expect(AspectRatio.portrait9x16.exportSize(canvas: CGSize(width: 794, height: 1414), shortSide: 1080) == CGSize(width: 1080, height: 1920))
        #expect(AspectRatio.square.exportSize(canvas: CGSize(width: 900, height: 900), shortSide: 720) == CGSize(width: 720, height: 720))
    }

    @Test func originalKeepsItsShape() {
        let s = AspectRatio.original.exportSize(canvas: CGSize(width: 720, height: 1414), shortSide: 720)
        #expect(s == CGSize(width: 720, height: 1414))
    }
}
