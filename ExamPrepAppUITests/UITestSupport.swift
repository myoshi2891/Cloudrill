import XCTest

/// UI テストの共通の起動引数。時計は -fixed-now(既定 2026-11-01T09:00:00Z)で固定し、通信は使わない。
enum UITestLaunch {
    static let base = ["-ui-testing", "-network", "offline"]
    static let inMemory = base + ["-store-in-memory"]

    /// 終了をまたぐテスト用の保存先。テストの終わりに削除する。
    static func storePath() -> String { "/tmp/cloudrill-ui-\(UUID().uuidString)" }
}

extension XCTestCase {
    @MainActor func launchApp(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = UITestLaunch.inMemory + extra
        app.launch()
        return app
    }

    /// 画面外の要素は List・Form で生成されないため、見えるまで上にスクロールする。
    @MainActor func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<12 {
            if element.exists && element.isHittable { return }
            app.swipeUp()
        }
    }

    @MainActor func attachScreenshot(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

/// 模試の開始確認と解答画面(SCR-011・SCR-012)の操作。
@MainActor struct ExamScreen {
    let app: XCUIApplication
    let test: XCTestCase

    var progress: XCUIElement { app.staticTexts["session-progress"] }
    var timer: XCUIElement { app.descendants(matching: .any)["session-timer"] }
    var format: XCUIElement { app.staticTexts["exam-format"] }
    var submitted: XCUIElement { app.staticTexts["session-submitted"] }
    func choice(_ id: String) -> XCUIElement { app.buttons["session-choice-\(id)"] }

    /// 試験タブから模試の開始確認を開く。
    func open(examSet: Int) {
        let tab = app.tabBars.buttons["試験"]
        XCTAssertTrue(tab.waitForExistence(timeout: 20))
        tab.tap()
        let set = app.buttons["exam-set-\(examSet)"]
        XCTAssertTrue(set.waitForExistence(timeout: 5))
        set.tap()
        XCTAssertTrue(app.buttons["exam-start"].waitForExistence(timeout: 5))
    }

    func start() {
        app.buttons["exam-start"].tap()
        XCTAssertTrue(progress.waitForExistence(timeout: 10))
    }

    /// ホームの「再開」から解答画面へ戻る。
    func resumeFromHome() {
        let resume = app.buttons["homeResume"]
        XCTAssertTrue(resume.waitForExistence(timeout: 20))
        resume.tap()
    }

    /// 表示中の問題に、必要な数(「Nつ選択」)だけ先頭から選んで解答する。
    func answerCurrent() {
        let required = app.staticTexts["session-required"]
        XCTAssertTrue(required.waitForExistence(timeout: 5))
        let count = required.label.hasPrefix("2") ? 2 : 1
        for id in ["a", "b"].prefix(count) {
            let target = choice(id)
            test.reveal(target, in: app)
            target.tap()
            // 選択の保存は非同期なので、ラベルが「選択済み」に変わるまで待つ
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "選択済み"), object: target)
            XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed, target.label)
        }
    }

    func toggleFlag() { tapScrolled(app.buttons["session-flag"]) }
    func next() { tapScrolled(app.buttons["session-next"]) }
    func previous() { tapScrolled(app.buttons["session-previous"]) }

    func openReview() -> ReviewScreen {
        tapScrolled(app.buttons["session-review"])
        let review = ReviewScreen(app: app)
        XCTAssertTrue(review.counts.waitForExistence(timeout: 5))
        return review
    }

    private func tapScrolled(_ element: XCUIElement) {
        test.reveal(element, in: app)
        element.tap()
    }
}

/// 見直し一覧(SCR-013)の操作。
@MainActor struct ReviewScreen {
    let app: XCUIApplication

    var counts: XCUIElement { app.staticTexts["review-counts"] }
    var dialog: XCUIElement { app.alerts.firstMatch }

    func jump(to number: Int) { app.buttons["review-question-\(number)"].tap() }

    /// 提出ボタンを押し、確認ダイアログを待つ。
    func submit() {
        app.buttons["review-submit"].tap()
        XCTAssertTrue(dialog.waitForExistence(timeout: 5))
    }
    func confirm() { dialog.buttons["review-confirm"].firstMatch.tap() }
    func cancel() { dialog.buttons["キャンセル"].tap() }
}

/// 監査と証跡を記録する参照端末。packages/Presentation/Tests/SnapshotTests の `ReferenceDevice` と同じ判定。
/// 結果は OS の版で変わりうるため、スナップショットと同じ端末にそろえる。ターゲットが違うため共有できず、ここに複製する。
enum UITestReferenceDevice {
    static let name = "iPhone 17"
    static let osVersion = (major: 27, minor: 0)
    static var isCurrent: Bool {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] == name
            && version.majorVersion == osVersion.major && version.minorVersion == osVersion.minor
    }
}

/// ナビゲーションバーとタブバーの位置と、バーにある項目の枠。
struct BarLayout {
    let top: CGFloat
    let bottom: CGFloat
    let itemFrames: [CGRect]

    @MainActor init(_ app: XCUIApplication) {
        let window = app.windows.firstMatch.frame
        let navigation = app.navigationBars.firstMatch
        let tabs = app.tabBars.firstMatch
        top = navigation.exists ? navigation.frame.maxY : window.minY
        bottom = tabs.exists ? tabs.frame.minY : window.maxY
        // バーの項目は1回の問い合わせでまとめて取る
        func frames(_ bar: XCUIElement) -> [CGRect] {
            guard bar.exists, let root = try? bar.snapshot() else { return [] }
            var result: [CGRect] = []
            var pending: [XCUIElementSnapshot] = [root]
            while let node = pending.popLast() {
                result.append(node.frame)
                pending.append(contentsOf: node.children)
            }
            return result
        }
        itemFrames = frames(navigation) + frames(tabs)
    }

    /// 内容の要素が、バーに一部でも隠れているか(バー自身の項目は含めない)。
    func covers(_ frame: CGRect) -> Bool {
        !itemFrames.contains(frame) && (frame.minY < top || frame.maxY > bottom)
    }
}

enum ScrollResult { case alreadyVisible, scrolled, notReached }

extension XCTestCase {
    /// 目印がナビゲーションバーとタブバーに隠れずに見えるまで、慣性を残さずに半画面ずつ送る。
    @MainActor func scroll(to element: XCUIElement, in app: XCUIApplication) -> ScrollResult {
        for step in 0...12 {
            if element.exists, element.isHittable, !BarLayout(app).covers(element.frame) {
                return step == 0 ? .alreadyVisible : .scrolled
            }
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        return .notReached
    }

    /// 画面遷移やスクロールのアニメーションが終わるまで待つ(動いている途中の描画を監査・撮影しないように)。
    /// ナビゲーションバーと先頭の文字の位置が、0.3 秒の間隔で2回続けて同じなら止まったとみなす。
    /// 10 回比べても止まらなければ false を返す。呼び出し元は、監査・撮影の前に止める。
    @MainActor func waitForStableLayout(_ app: XCUIApplication) -> Bool {
        func frames() -> [CGRect] {
            [app.navigationBars.firstMatch.frame] + (0..<3).map { app.staticTexts.element(boundBy: $0).frame }
        }
        var previous = frames()
        for _ in 0..<10 {
            _ = XCTWaiter.wait(for: [XCTestExpectation(description: "settle")], timeout: 0.3)
            let current = frames()
            if current == previous { return true }
            previous = current
        }
        return false
    }
}
