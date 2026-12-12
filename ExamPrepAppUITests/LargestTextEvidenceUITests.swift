import XCTest

/// E2E-06-06 の手動の確認を補助する証跡。最大の文字サイズで、スナップショット(各画面の最初の1画面)に写らない
/// 画面の下の方の要素まで送り、スクリーンショットを添付する。対象は TST E2E-06 第3節の列挙と同じ。
/// 文字の切れ・重なりの合否は、人が添付を見て判断する(このテストは要素に届くことだけを確かめる)。
/// 監査と同じく、参照端末でだけ実行する。
@MainActor final class LargestTextEvidenceUITests: XCTestCase {
    /// UIKit が引数ドメインから読む文字サイズ(アクセシビリティの最大)
    static let largestText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    override func setUpWithError() throws {
        // 1回の実行で、すべての証跡が残るように続行する
        continueAfterFailure = true
        try XCTSkipUnless(UITestReferenceDevice.isCurrent, "証跡は参照端末(\(UITestReferenceDevice.name) / iOS 27.0)でだけ記録する")
    }

    func testHomeLowerElements() {
        let app = launchApp(["-content-fixture", "test-alpha"] + Self.largestText)
        XCTAssertTrue(app.staticTexts["homeNoData"].waitForExistence(timeout: 20))
        capture(app, screen: "SCR-001", element: app.staticTexts["homeDueCards"], name: "復習期限の枚数")
        capture(app, screen: "SCR-001", element: app.buttons["復習する"], name: "復習する")
        capture(app, screen: "SCR-001", element: app.staticTexts["homeTrademarkNotice"], name: "商標表示")
    }

    func testResultAndExplanationLowerElements() {
        let app = launchApp(["-content-fixture", "test-beta"] + Self.largestText)
        let exam = ExamScreen(app: app, test: self)
        exam.open(examSet: 1)
        exam.start()
        exam.answerCurrent()
        let review = exam.openReview()
        review.submit()
        review.confirm()
        XCTAssertTrue(exam.submitted.waitForExistence(timeout: 10))
        capture(app, screen: "SCR-014", element: app.staticTexts["全問の解説"], name: "全問の解説の見出し")

        let question = app.buttons["result-question-1"]
        reveal(question, in: app)
        question.tap()
        XCTAssertTrue(app.staticTexts["explanation-stem"].waitForExistence(timeout: 5))
        capture(app, screen: "SCR-015", element: app.descendants(matching: .any)["explanation-reference-0"], name: "出典のリンク")

        // 誤答は提出時にカードになっているので、正答のときだけ追加する
        let addCard = app.buttons["explanation-add-card"]
        reveal(addCard, in: app)
        if !addCard.label.contains("追加済み") { addCard.tap() }
        let added = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "追加済み"), object: addCard)
        XCTAssertEqual(XCTWaiter.wait(for: [added], timeout: 5), .completed, addCard.label)
        capture(app, screen: "SCR-015", element: addCard, name: "追加済み")
    }
}

private extension LargestTextEvidenceUITests {
    /// 要素がバーに隠れずに見える位置まで送り、画面が止まってからスクリーンショットを添付する。
    func capture(_ app: XCUIApplication, screen: String, element: XCUIElement, name: String) {
        if scroll(to: element, in: app) == .notReached {
            XCTFail("\(screen): \(name) が見える位置までスクロールできなかった")
            return
        }
        guard waitForStableLayout(app) else {
            XCTFail("\(screen): \(name) の画面が止まらないので、撮影しない")
            return
        }
        attachScreenshot(app, name: "E2E-06-06 \(screen) \(name)")
    }
}
