import XCTest

/// Does what the files /tmp/cmd/N.txt say, one line a command, and keeps pictures and trees in /tmp/out.
final class Drive: XCTestCase {
    let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let calendar = XCUIApplication(bundleIdentifier: "com.apple.mobilecal")
    let viewService = XCUIApplication(bundleIdentifier: "com.apple.SafariViewService")
    let host = XCUIApplication(bundleIdentifier: "try.host")
    var log = ""

    override func record(_ issue: XCTIssue) { say("ISSUE \(issue.compactDescription)") }

    func say(_ s: String) {
        log += s + "\n"
        try? log.write(toFile: "/tmp/out/drive.txt", atomically: true, encoding: .utf8)
    }

    func apps() -> [XCUIApplication] {
        [host, safari, viewService, calendar].filter { $0.state == .runningForeground } + [springboard]
    }

    func shot(_ name: String) {
        let image = XCUIScreen.main.screenshot().image
        let size = CGSize(width: 440, height: 440 * image.size.height / image.size.width)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1.5
        let data = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.7) { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        try? data.write(to: URL(fileURLWithPath: "/tmp/out/\(name).jpg"))
    }

    func tree(_ name: String) {
        var text = ""
        for a in apps() { text += "==== \(a.debugDescription)\n" }
        try? text.write(toFile: "/tmp/out/\(name).tree.txt", atomically: true, encoding: .utf8)
    }

    func find(_ words: String) -> XCUIElement? {
        for exact in [true, false] {
            let p = exact ? NSPredicate(format: "label ==[c] %@ OR identifier == %@", words, words) : NSPredicate(format: "label CONTAINS[c] %@", words)
            for a in apps() {
                for q in [a.buttons, a.links, a.cells, a.descendants(matching: .any)] {
                    let m = q.matching(p)
                    if !m.firstMatch.exists { continue }
                    for e in m.allElementsBoundByIndex.prefix(8) where e.exists && e.isHittable { return e }
                }
            }
        }
        return nil
    }

    func run(_ line: String) {
        let parts = line.split(separator: " ", maxSplits: 1).map(String.init)
        let verb = parts[0], rest = parts.count > 1 ? parts[1] : ""
        let nums = rest.split(separator: " ").compactMap { Double($0) }
        func at(_ x: Double, _ y: Double) -> XCUICoordinate { springboard.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
        switch verb {
        case "open": XCUIDevice.shared.system.open(URL(string: rest)!)
        case "tap", "maybe":
            var e = find(rest)
            if e == nil && verb == "tap" { sleep(3); e = find(rest) }
            if let e { say("  tapped [\(e.label)]"); e.tap() } else { say("  NOT FOUND \(rest)") }
        case "xy": at(nums[0], nums[1]).tap()
        case "press": at(nums[0], nums[1]).press(forDuration: 1.5)
        case "drag": at(nums[0], nums[1]).press(forDuration: 0.05, thenDragTo: at(nums[2], nums[3]))
        case "sleep": sleep(UInt32(nums[0]))
        case "shot": shot(rest)
        case "tree": tree(rest)
        case "see": shot(rest); tree(rest)
        case "type": for a in apps() where a != springboard { a.typeText(rest); break }
        case "home": XCUIDevice.shared.press(.home)
        case "kill": XCUIApplication(bundleIdentifier: rest).terminate()
        case "activate": XCUIApplication(bundleIdentifier: rest).activate()
        case "launch":
            // launch sfvc|wk url
            let p = rest.split(separator: " ").map(String.init)
            host.terminate(); host.launchArguments = ["-mode", p[0], "-url", p[1]]; host.launch()
        default: say("  unknown \(verb)")
        }
    }

    func testDrive() {
        continueAfterFailure = true
        var n = 1
        let end = Date().addingTimeInterval(70 * 60)
        say("ready, iOS \(UIDevice.current.systemVersion), \(UIDevice.current.name)")
        while Date() < end {
            guard let text = try? String(contentsOfFile: "/tmp/cmd/\(n).txt", encoding: .utf8) else { sleep(2); continue }
            for line in text.split(separator: "\n").map(String.init) where !line.hasPrefix("#") {
                if line == "quit" { return }
                say("\(n)> \(line)")
                run(line)
            }
            try? "ok".write(toFile: "/tmp/out/done-\(n)", atomically: true, encoding: .utf8)
            say("batch \(n) done")
            n += 1
        }
    }
}
