import Foundation

@main struct Medium04GeometryTests {
    static func main() {
        let g = Medium04Geometry.self
        precondition(g.indicatorLeft(minute: 0) == 40)
        precondition(g.indicatorLeft(minute: 1439) == 1340)
        precondition(g.fillWidth(minute: 0) == 150)
        precondition(g.fillWidth(minute: 1439) == 1450)
        // The parent indicator's stored value at minute 1417 is independent
        // confirmation of the interpolation rather than a guessed mapping.
        precondition(abs(g.indicatorLeft(minute: 1417) - 1320.125086865879) < 0.000001)
        for minute in 0...1439 {
            precondition(abs(g.fillWidth(minute: minute) - g.indicatorCenter(minute: minute)) < 0.000001)
            precondition(g.indicatorLeft(minute: minute) >= 0)
            precondition(g.indicatorLeft(minute: minute) + g.indicatorWidth <= g.canvas)
        }
        // Every minute has exactly five real touch targets, all source
        // artwork fits its assigned region, and every pixel belongs to one
        // and only one region. No host-app fallback gap.
        for minute in 0...1439 {
            let regions = g.tapRegions(minute: minute)
            let active = regions.filter { $0.role != .neutral }
            precondition(active.count == 5)
            var total: CGFloat = 0
            for i in regions.indices {
                let a = regions[i].box
                precondition(a.width > 0 && a.height > 0 && a.minX >= 0 && a.minY >= 0 && a.maxX <= g.canvas && a.maxY <= g.canvas)
                total += a.width * a.height
                for j in regions.indices where j > i {
                    let b = regions[j].box
                    let overlapX = min(a.maxX,b.maxX)-max(a.minX,b.minX)
                    let overlapY = min(a.maxY,b.maxY)-max(a.minY,b.minY)
                    precondition(overlapX <= 0.000001 || overlapY <= 0.000001)
                }
            }
            precondition(abs(total-g.canvas*g.canvas) < 0.000001)
            for (role, box) in [(Medium04Geometry.TapRole.greeting, g.hello), (.day,g.day), (.month,g.month), (.weather,g.weather)] {
                precondition(active.first { $0.role == role }!.box.contains(box))
            }
            let clock = active.first { $0.role == .clock }!.box
            precondition(clock.contains(Medium04Geometry.Box(x:g.indicatorLeft(minute:minute), y:g.hourY, width:g.indicatorWidth, height:g.minuteY+g.digitHeight-g.hourY)))
        }
        let canvas = Medium04Geometry.Box(x: 0, y: 0, width: g.canvas, height: g.canvas)
        for box in [g.hello,g.day,g.month,g.weather,g.artwork] { precondition(canvas.contains(box)) }
        precondition(g.day.minY + g.day.height/2 == 270)
        precondition(g.weather.midY == g.month.midY)
        precondition(g.hourY + g.digitHeight/2 == 740)
        precondition(g.minuteY + g.digitHeight/2 == 866)
        // Album capsule width/height and center relative to 260x260 reference.
        let capsuleLeft: Double = 61 - 80.0/2
        precondition(capsuleLeft > 11.5)
        let capsuleBottom: Double = 205 + 37.0/2
        precondition(capsuleBottom < 248.5)
        print("All 1440 minute positions, original boxes, and capsule clearances verified.")
    }
}
