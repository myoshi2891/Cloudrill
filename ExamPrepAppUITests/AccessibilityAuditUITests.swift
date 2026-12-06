import XCTest

/// E2E-06-05: 主要6画面(SCR-001・012・014・015・031・042)のアクセシビリティ監査。
/// Accessibility Inspector と同じ監査を `performAccessibilityAudit` で行い、数える指摘が 0 件であることを確認する。
/// 監査の結果は OS の版で変わりうるため、スナップショットテストと同じ参照端末でだけ実行する。
///
/// 監査の範囲(P4-S18 で決定。TST E2E-06-05 と引き継ぎに同じ内容を記載)
/// - 種類: contrast・hitRegion・elementDetection・sufficientElementDescription・trait。
///   dynamicType と textClipped は、文字サイズを変えて調べる間に要素が画面外へ動くため結果が安定しない。
///   そこで自動の監査から外し、最大文字サイズのスナップショットと手動の確認(E2E-06-06)で担保する。
/// - 位置: 先頭と、構成部品ごとの目印が隠れずに見える位置。同じ形の行の繰り返しは監査しない。
/// - バーに一部が隠れた内容の要素の contrast は数えない。バーの半透明の素材越しの色を測るためで、添付に記録する。
/// - 除外: `AuditExemption.all` の個別の項目だけ。要素を特定できない指摘は除外しない。
@MainActor final class AccessibilityAuditUITests: XCTestCase {
    override func setUpWithError() throws {
        // 1回の実行で、すべての画面の指摘が分かるように続行する
        continueAfterFailure = true
        try XCTSkipUnless(AuditReferenceDevice.isCurrent, "監査は参照端末(\(AuditReferenceDevice.name) / iOS 27.0)でだけ実行する")
    }

    func testHomeAudit() {
        let app = launchApp(["-content-fixture", "test-alpha"])
        XCTAssertTrue(app.staticTexts["homeNoData"].waitForExistence(timeout: 20))
        auditScreen(app, screen: "SCR-001 空の状態", anchors: ["homeTrademarkNotice"])
        // 中断中の模試がある状態(スナップショットと同じ)
        let exam = ExamScreen(app: app, test: self)
        exam.open(examSet: 1)
        exam.start()
        exam.answerCurrent()
        app.tabBars.buttons["ホーム"].tap()
        XCTAssertTrue(app.buttons["homeResume"].waitForExistence(timeout: 10))
        auditScreen(app, screen: "SCR-001 再開あり", anchors: ["homeTrademarkNotice"])
    }

    func testExamSessionAudit() {
        let app = launchApp(["-content-fixture", "test-alpha"])
        let exam = ExamScreen(app: app, test: self)
        exam.open(examSet: 1)
        exam.start()
        exam.answerCurrent()
        auditScreen(app, screen: "SCR-012", anchors: ["session-review"])
    }

    func testResultAndExplanationAudit() {
        let app = launchApp(["-content-fixture", "test-beta"])
        let exam = ExamScreen(app: app, test: self)
        exam.open(examSet: 1)
        exam.start()
        exam.answerCurrent()
        let review = exam.openReview()
        review.submit()
        review.confirm()
        XCTAssertTrue(exam.submitted.waitForExistence(timeout: 10))
        // 結果: 総合・ドメイン別と、解答済みの行(問題1)・未解答の行(問題2)。問題3以降は同じ形の行の繰り返し
        auditScreen(app, screen: "SCR-014", anchors: ["result-question-1", "result-question-2"])
        // 解答した問題1の解説
        app.buttons["result-question-1"].tap()
        XCTAssertTrue(app.staticTexts["explanation-stem"].waitForExistence(timeout: 5))
        auditScreen(app, screen: "SCR-015", anchors: ["explanation-rationale-a", "explanation-rationale-b",
                                                      "explanation-rationale-c", "explanation-rationale-d", "explanation-report"])
    }

    func testFlashcardStudyAudit() {
        let app = launchApp(["-content-fixture", "test-beta"])
        let tab = app.tabBars.buttons["カード"]
        XCTAssertTrue(tab.waitForExistence(timeout: 20))
        tab.tap()
        let deck = app.buttons["deck-all"]
        XCTAssertTrue(deck.waitForExistence(timeout: 5))
        deck.tap()
        XCTAssertTrue(app.staticTexts["card-front"].waitForExistence(timeout: 5))
        auditScreen(app, screen: "SCR-031 表面", anchors: ["card-flip"])
        app.buttons["card-flip"].tap()
        XCTAssertTrue(app.buttons["card-rate-easy"].waitForExistence(timeout: 5))
        auditScreen(app, screen: "SCR-031 裏面", anchors: ["card-rate-easy"])
    }

    func testDocumentAudit() {
        let app = launchApp(["-content-fixture", "test-alpha"])
        let tab = app.tabBars.buttons["学ぶ"]
        XCTAssertTrue(tab.waitForExistence(timeout: 20))
        tab.tap()
        let docs = app.buttons["learn-module-docs"]
        XCTAssertTrue(docs.waitForExistence(timeout: 5))
        docs.tap()
        let row = app.buttons["doc-row-1.1"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.staticTexts["ダミーの本文です。"].waitForExistence(timeout: 5))
        auditScreen(app, screen: "SCR-042", anchors: ["doc-reference-0"])
    }
}

/// 個別に除外する指摘。自前のコードで直せないシステム部品か、規格の対象外のものだけを、画面・種類・要素で指定する。
/// 一覧は TST(E2E-06-05)と引き継ぎにも載せる。要素を特定できない指摘は除外しない。
private struct AuditExemption {
    let screen: String
    let type: XCUIAccessibilityAuditType
    let identifier: String
    /// true なら、要素が無効のときだけ除外する
    var onlyWhenDisabled = false
    let reason: String

    static let all: [AuditExemption] = [
        AuditExemption(screen: "SCR-012", type: .contrast, identifier: "session-previous", onlyWhenDisabled: true,
                       reason: "1問目では無効。無効な操作部品は WCAG 1.4.3 のコントラストの対象外"),
        AuditExemption(screen: "SCR-015", type: .contrast, identifier: "explanation-language",
                       reason: "ナビゲーションバーの項目(システム部品)。内容がバーの下へスクロールすると、バーの素材越しの色になる"),
    ]

    static func matching(screen: String, type: XCUIAccessibilityAuditType, element: XCUIElementSnapshot?) -> AuditExemption? {
        guard let element, !element.identifier.isEmpty else { return nil }
        return all.first { exemption in
            screen.hasPrefix(exemption.screen) && type.contains(exemption.type) && element.identifier == exemption.identifier
                && (!exemption.onlyWhenDisabled || !element.isEnabled)
        }
    }
}

/// スナップショットテストの `ReferenceDevice`(packages/Presentation/Tests/SnapshotTests)と同じ判定。
/// ターゲットが違うため共有できず、ここに複製する。
private enum AuditReferenceDevice {
    static let name = "iPhone 17"
    static let osVersion = (major: 27, minor: 0)
    static var isCurrent: Bool {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] == name
            && version.majorVersion == osVersion.major && version.minorVersion == osVersion.minor
    }
}

/// ナビゲーションバーとタブバーの位置と、バーにある項目の枠。
private struct BarLayout {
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

private extension AccessibilityAuditUITests {
    /// 自動の監査の種類(型の説明を参照)
    static let auditTypes: XCUIAccessibilityAuditType = [.contrast, .hitRegion, .elementDetection, .sufficientElementDescription, .trait]

    /// 先頭と、構成部品ごとの目印が隠れずに見える位置で監査する。
    /// 指摘は画面単位で重複を除き、最後に1回で失敗させる。数えない指摘は添付に残す。
    func auditScreen(_ app: XCUIApplication, screen: String, anchors: [String]) {
        var findings: [AuditFinding] = []
        func merge(_ issues: [AuditFinding]) {
            for issue in issues {
                if let index = findings.firstIndex(where: { $0.key == issue.key }) {
                    findings[index].positions.append(contentsOf: issue.positions)
                } else {
                    findings.append(issue)
                }
            }
        }
        merge(audit(app, screen: screen, position: "先頭"))
        for anchor in anchors {
            let element = app.descendants(matching: .any).matching(identifier: anchor).firstMatch
            switch scroll(to: element, in: app) {
            case .alreadyVisible: continue
            case .scrolled: merge(audit(app, screen: screen, position: anchor))
            case .notReached: XCTFail("\(screen): 目印 \(anchor) が見える位置までスクロールできなかった")
            }
        }
        let uncounted = findings.filter { $0.uncountedReason != nil }
        if !uncounted.isEmpty {
            let attachment = XCTAttachment(string: uncounted.map(\.text).joined(separator: "\n"))
            attachment.name = "\(screen) 数えなかった指摘"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        let counted = findings.filter { $0.uncountedReason == nil }
        XCTAssertTrue(counted.isEmpty, "\(screen): \(counted.count) 件\n" + counted.map(\.text).joined(separator: "\n"))
    }

    /// 監査が時間内に終わらなかったときのエラーコード(指摘ではないので、1回だけやり直す)
    static let auditTimedOut = -56

    func audit(_ app: XCUIApplication, screen: String, position: String, retry: Bool = true) -> [AuditFinding] {
        waitForStableLayout(app)
        let bars = BarLayout(app)
        var issues: [AuditFinding] = []
        do {
            try app.performAccessibilityAudit(for: Self.auditTypes) { issue in
                issues.append(AuditFinding(issue, screen: screen, position: position, bars: bars))
                return true
            }
        } catch let error as NSError where retry && error.code == Self.auditTimedOut {
            XCTContext.runActivity(named: "\(screen) \(position): 監査が時間切れのため、やり直す") { _ in }
            return audit(app, screen: screen, position: position, retry: false)
        } catch {
            XCTFail("\(screen) \(position): 監査を実行できなかった: \(error)")
        }
        return issues
    }

    enum ScrollResult { case alreadyVisible, scrolled, notReached }

    /// 目印がナビゲーションバーとタブバーに隠れずに見えるまで、慣性を残さずに半画面ずつ送る。
    func scroll(to element: XCUIElement, in app: XCUIApplication) -> ScrollResult {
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

    /// 画面遷移やスクロールのアニメーションが終わるまで待つ(動いている途中の描画を監査しないように)。
    /// ナビゲーションバーと先頭の文字の位置が、0.3 秒の間隔で2回続けて同じなら止まったとみなす。
    func waitForStableLayout(_ app: XCUIApplication) {
        func frames() -> [CGRect] {
            [app.navigationBars.firstMatch.frame] + (0..<3).map { app.staticTexts.element(boundBy: $0).frame }
        }
        var previous = frames()
        for _ in 0..<10 {
            _ = XCTWaiter.wait(for: [XCTestExpectation(description: "settle")], timeout: 0.3)
            let current = frames()
            if current == previous { return }
            previous = current
        }
    }
}

/// 監査の指摘1件。同じ要素・同じ種類の指摘は、監査した位置をまたいで1件にまとめる。
private struct AuditFinding {
    let key: String
    let summary: String
    /// nil なら数える。数えない理由(個別の除外、またはバーに隠れた要素の contrast)
    let uncountedReason: String?
    var positions: [String]

    @MainActor init(_ issue: XCUIAccessibilityAuditIssue, screen: String, position: String, bars: BarLayout) {
        let type = Self.typeName(issue.auditType)
        // 属性は1回の問い合わせでまとめて取る(要素ごとの問い合わせは監査の時間切れの原因になる)
        let element = try? issue.element?.snapshot()
        let covered = issue.auditType.contains(.contrast) && element.map { bars.covers($0.frame) } == true
        // 位置ごとに数え方が変わるので、キーに含める
        key = "\(type)|\(element?.identifier ?? "-")|\(element?.label ?? "-")|\(issue.compactDescription)|\(covered)"
        if let element {
            summary = "[\(type)] \(element.elementType.rawValue) id=\"\(element.identifier)\" label=\"\(element.label)\": "
                + "\(issue.compactDescription) — \(issue.detailedDescription)"
            positions = ["\(position)(上のバーから \(Int(element.frame.minY - bars.top))pt、下のバーまで \(Int(bars.bottom - element.frame.maxY))pt)"]
        } else {
            summary = "[\(type)] (要素なし): \(issue.compactDescription) — \(issue.detailedDescription)"
            positions = [position]
        }
        if let exemption = AuditExemption.matching(screen: screen, type: issue.auditType, element: element) {
            uncountedReason = "個別の除外: \(exemption.reason)"
        } else if covered {
            uncountedReason = "バーに一部が隠れた要素(素材越しの色を測るため)"
        } else {
            uncountedReason = nil
        }
    }

    var text: String {
        let reason = uncountedReason.map { " 数えない理由: \($0)" } ?? ""
        return "- \(summary) 位置=\(positions)\(reason)"
    }

    static func typeName(_ type: XCUIAccessibilityAuditType) -> String {
        let names: [(XCUIAccessibilityAuditType, String)] = [
            (.contrast, "contrast"), (.elementDetection, "elementDetection"), (.hitRegion, "hitRegion"),
            (.sufficientElementDescription, "sufficientElementDescription"), (.dynamicType, "dynamicType"),
            (.textClipped, "textClipped"), (.trait, "trait"),
        ]
        let matched = names.filter { type.contains($0.0) }.map(\.1)
        return matched.isEmpty ? "raw=\(type.rawValue)" : matched.joined(separator: ",")
    }
}
