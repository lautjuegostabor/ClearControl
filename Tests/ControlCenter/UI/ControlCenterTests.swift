import XCTest
final class ControlCenterTests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private func evidence(_ label: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = label
        shot.lifetime = .keepAlways
        add(shot)
        let tree = XCTAttachment(string: springboard.debugDescription)
        tree.name = label + "-accessibility"
        tree.lifetime = .keepAlways
        add(tree)
        print("CC_EVIDENCE " + label + "\n" + springboard.debugDescription)
    }
    private func matching(_ name: String) -> XCUIElement {
        springboard.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] %@ OR identifier ==[c] %@", name, name)).firstMatch
    }
    private func addControl(_ name: String) throws {
        let addButton = matching("Add a Control")
        if !addButton.exists {
            let plus = matching("Add Controls")
            if plus.exists { plus.tap() }
            else { springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.07, dy: 0.065)).tap() }
        }
        XCTAssertTrue(addButton.waitForExistence(timeout: 8), "Cannot find Add a Control")
        guard addButton.exists else { throw XCTSkip("Control gallery unavailable") }
        addButton.tap()
        evidence("gallery-" + name)
        let search = springboard.searchFields.firstMatch
        if search.waitForExistence(timeout: 5) {
            search.tap()
            search.typeText(name)
        }
        let item = matching(name)
        XCTAssertTrue(item.waitForExistence(timeout: 12), "Missing gallery item " + name)
        guard item.exists else { throw XCTSkip("Probe control unavailable") }
        item.tap()
        sleep(2)
        evidence("added-" + name)
    }
    func testActualControlCenter() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCUIDevice.shared.press(.home)
        sleep(2)
        let start = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: 0.01))
        let end = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.66))
        start.press(forDuration: 0.05, thenDragTo: end)
        sleep(2)
        evidence("control-center-open")
        try addControl("Probe button")
        try addControl("Probe toggle")
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.88)).tap()
        sleep(2)
        evidence("before-action")
        let probe = springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", "Probe button")).firstMatch
        XCTAssertTrue(probe.waitForExistence(timeout: 8), "Probe not visible in actual Control Center")
        probe.tap()
        sleep(3)
        evidence("after-action")
        probe.tap()
        sleep(3)
        evidence("after-second-action")
    }
}
