import CoreGraphics
import Testing
@testable import GlasdeckKit

struct GridTests {
    let edge = CGSize(width: 2560, height: 720)

    @Test @MainActor func chosenTouchPanel() {
        #expect(TouchDevice.reads(1, chosen: nil, connected: [1, 2]))
        #expect(TouchDevice.reads(1, chosen: 1, connected: [1, 2]) && !TouchDevice.reads(2, chosen: 1, connected: [1, 2]))
        #expect(TouchDevice.reads(2, chosen: 1, connected: [2]))
        #expect(!TouchDevice.reads(nil, chosen: 1, connected: [1]))
    }

    @Test func xeneonEdge() {
        let mm = PhysicalSize.resolve(correction: nil, panel: .xeneonEdge, reported: CGSize(width: 706.8, height: 201), pixels: edge)
        #expect(abs(mm.width - 354.5) < 1 && abs(mm.height - 99.7) < 1)
        let grid = CellGrid(size: edge, sizeMM: mm)
        #expect(grid.columns == 64 && grid.rows == 17 && grid.cellWidth == 40 && grid.cellHeight == 40)
        #expect(CellGrid(size: edge, sizeMM: mm, navigation: .large).rows == 16)
        #expect(grid.unit == 136)
        #expect(grid.cells(w: 4, h: 5) == (14, 17) && grid.units(Placement(x: 0, y: 0, w: 14, h: 17)) == (4, 5))
    }

    @Test func bar12Inch() {
        let size = CGSize(width: 1920, height: 720)
        let grid = CellGrid(size: size, sizeMM: PhysicalSize.fromDiagonal(12.3, pixels: size))
        #expect(grid.columns == 48 && grid.rows == 17)
    }

    @Test func correctionWinsAndNonsenseIsIgnored() {
        let reported = CGSize(width: 300, height: 200)
        #expect(abs(PhysicalSize.diagonal(PhysicalSize.resolve(correction: 20, panel: .xeneonEdge, reported: reported, pixels: edge)) - 20) < 0.001)
        #expect(PhysicalSize.resolve(correction: nil, panel: nil, reported: reported, pixels: edge) == reported)
        #expect(PhysicalSize.resolve(correction: 0, panel: nil, reported: .zero, pixels: edge).width > 500)
    }

    @Test func degenerateSizesStayUsable() {
        let grid = CellGrid(size: CGSize(width: 10, height: 10), sizeMM: .zero, cell: 0)
        #expect(grid.columns >= 1 && grid.rows >= 1 && grid.unit > 0)
    }
}

struct PlacementTests {
    // 5 × 2 cells
    let grid = CellGrid(size: CGSize(width: 500, height: 240), sizeMM: CGSize(width: 100, height: 49), cell: 100)

    @Test func keepsClampsMovesAndHides() {
        #expect(grid.columns == 5 && grid.rows == 2)
        let fits = grid.fit([
            Placement(x: 0, y: 0, w: 2, h: 2),
            Placement(x: 9, y: 9, w: 2, h: 1), // clamped to the corner
            Placement(x: 1, y: 0, w: 2, h: 1), // collides, moved
            Placement(x: 0, y: 0, w: 5, h: 2), // no room
            Placement(x: 0, y: 0, w: 1, h: 1), // later ones still find a spot
        ])
        #expect(fits == [Placement(x: 0, y: 0, w: 2, h: 2), Placement(x: 3, y: 1, w: 2, h: 1), Placement(x: 2, y: 0, w: 2, h: 1), nil, Placement(x: 4, y: 0, w: 1, h: 1)])
    }
}

struct HIDReportLayoutTests {
    @Test func digitizerHasTenFingersAndAnInputMode() {
        let layout = HIDReportLayout(descriptor: XeneonEdge.digitizer)
        #expect(layout.maxContacts == 10)
        #expect(layout.inputMode == .init(reportID: 0x21, byteCount: 2))
        #expect(layout.reports[0x0D]?.byteCount == 53)
    }

    @Test func digitizerReportWithTwoFingers() {
        let layout = HIDReportLayout(descriptor: XeneonEdge.digitizer)
        var report = [UInt8](repeating: 0, count: 54)
        report[0] = 0x0D
        report.replaceSubrange(1..<6, with: [0x01, 0x00, 0x00, 0x00, 0x00]) // finger 0, top left
        report.replaceSubrange(6..<11, with: [0x31, 0xFF, 0x3F, 0x7F, 0x25]) // finger 3, bottom right
        #expect(layout.contacts(reportID: 0x0D, bytes: report) == [Contact(id: 0, x: 0, y: 0), Contact(id: 3, x: 1, y: 1)])
        #expect(layout.contacts(reportID: 0x0D, bytes: Array(report.dropFirst())) == layout.contacts(reportID: 0x0D, bytes: report))
    }

    @Test func mouseReport() {
        let layout = HIDReportLayout(descriptor: XeneonEdge.mouse)
        #expect(layout.maxContacts == 1 && layout.inputMode == nil)
        #expect(layout.contacts(reportID: 7, bytes: [7, 1, 0xFF, 0x3F, 0, 0, 0]) == [Contact(id: 0, x: 1, y: 0)])
        #expect(layout.contacts(reportID: 7, bytes: [7, 0, 0xFF, 0x3F, 0, 0, 0]) == [])
        #expect(layout.contacts(reportID: 8, bytes: [8, 1, 0, 0, 0, 0, 0]) == nil)
        #expect(layout.contacts(reportID: 7, bytes: [7, 1]) == nil)
    }

    @Test func damagedDescriptorsDoNotCrash() {
        for end in 0..<XeneonEdge.digitizer.count {
            _ = HIDReportLayout(descriptor: Array(XeneonEdge.digitizer.prefix(end)))
        }
        var random = SystemRandomNumberGenerator()
        for _ in 0..<2000 {
            let bytes = (0..<200).map { _ in UInt8.random(in: 0...255, using: &random) }
            let layout = HIDReportLayout(descriptor: bytes)
            for id in layout.reports.keys { _ = layout.contacts(reportID: id, bytes: bytes) }
        }
    }
}

struct PrimaryTouchTests {
    let a = CGPoint(x: 1, y: 1), b = CGPoint(x: 9, y: 9)

    @Test func tapAndMove() {
        var touch = PrimaryTouch()
        #expect(touch.update([(0, a)], at: 0) == .down(a))
        #expect(touch.update([(0, a)], at: 0.1) == nil)
        #expect(touch.update([(0, b)], at: 0.2) == .move(b))
        #expect(touch.update([], at: 0.3) == .up(b))
        #expect(!touch.isTouching)
    }

    @Test func secondFingerNeverPresses() {
        var touch = PrimaryTouch()
        _ = touch.update([(4, a)], at: 0)
        #expect(touch.update([(2, b), (4, a)], at: 0.1) == nil)
        #expect(touch.update([(2, b)], at: 0.2) == .up(a))
        #expect(touch.update([(2, a)], at: 0.3) == nil)
        #expect(touch.update([], at: 0.4) == nil)
        #expect(touch.update([(2, a)], at: 0.5) == .down(a))
    }

    @Test func lostLiftIsNoTap() {
        var touch = PrimaryTouch()
        _ = touch.update([(0, a)], at: 0)
        #expect(touch.checkTimeout(at: 0.9) == nil)
        #expect(touch.checkTimeout(at: 1.1) == .cancel)
        #expect(touch.checkTimeout(at: 5) == nil)
    }

    @Test func rotation() {
        let size = CGSize(width: 101, height: 201), topLeft = Contact(id: 0, x: 0, y: 0)
        #expect(TouchMapper(size: size).point(topLeft) == CGPoint(x: 0, y: 0))
        #expect(TouchMapper(size: size, rotation: 90).point(topLeft) == CGPoint(x: 0, y: 200))
        #expect(TouchMapper(size: size, rotation: 180).point(topLeft) == CGPoint(x: 100, y: 200))
        #expect(TouchMapper(size: size, rotation: 270).point(topLeft) == CGPoint(x: 100, y: 0))
    }
}
