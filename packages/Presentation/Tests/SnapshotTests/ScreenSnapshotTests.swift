#if canImport(UIKit)
import Foundation
import Testing
import SnapshotTesting
import AppCore
import DomainModels
import HomeFeature
import ExamFeature
import FlashcardFeature
import LearnFeature
import DomainTestSupport

/// 主要画面(SCR-001・012・014・015・031・042)の見た目の回帰を検出する(DDD-P4 P4-S18)。
/// 各 ViewModel は読み込みを済ませてから View に渡す(`.task` の完了を待たずに描画するため、読み込み中の表示を写さない)。
/// 参照画像がなければ記録して失敗する。再記録は環境変数 `SNAPSHOT_TESTING_RECORD=all`(xcodebuild では `TEST_RUNNER_SNAPSHOT_TESTING_RECORD=all`)で行う。
@MainActor
@Suite(.enabled(if: ReferenceDevice.isCurrent, "参照画像は iPhone 17 / iOS 27.0 の Simulator で記録している"))
struct ScreenSnapshotTests {
    private let time = ManualTimeSource(SnapshotFixtures.now)
    private let router = AppRouter()

    /// SCR-001 ホーム(中断中の模試あり)
    @Test(arguments: ScreenCondition.allCases)
    func home(_ condition: ScreenCondition) async throws {
        let content = try SnapshotFixtures.content()
        let model = HomeViewModel(definition: content.definition, answers: SnapshotAnswers(), cards: SnapshotCards(),
            attempts: SnapshotAttempts(current: try SnapshotFixtures.inProgress()), time: time, router: router)
        await model.refresh()
        let view = HomeView(model: model, trademarkNotice: LocalizedText(ja: "記載の製品名は各社の商標です。"), selectExam: {})
        assertSnapshot(of: condition.host(view), as: condition.strategy, named: condition.rawValue)
    }

    /// SCR-012 模試の解答(1問目、選択済み)
    @Test(arguments: ScreenCondition.allCases)
    func examSession(_ condition: ScreenCondition) async throws {
        let content = try SnapshotFixtures.content()
        let model = ExamSessionViewModel(examID: content.definition.id, attemptID: SnapshotFixtures.attemptID,
            contentResolver: SnapshotResolver(content: content),
            attempts: SnapshotAttempts(current: try SnapshotFixtures.inProgress()), pins: SnapshotPins(),
            cards: SnapshotCards(), settings: SnapshotSettings(), time: time, router: router)
        await model.showQuestions()
        // 操作できる状態を記録する(読み込み中・中断中の表示を参照画像にしない)
        #expect(model.state.sessionState == .inProgress, "\(model.state.sessionState)")
        #expect(!model.state.isBusy)
        assertSnapshot(of: condition.host(ExamSessionView(model: model)), as: condition.strategy, named: condition.rawValue)
    }

    /// SCR-014 模試の結果(3問中2問正解)
    @Test(arguments: ScreenCondition.allCases)
    func examResult(_ condition: ScreenCondition) async throws {
        let content = try SnapshotFixtures.content()
        let model = ExamResultViewModel(examID: content.definition.id, attemptID: SnapshotFixtures.attemptID,
            resolver: SnapshotResolver(content: content),
            attempts: SnapshotAttempts(summaries: [try SnapshotFixtures.submitted()]), router: router)
        await model.load()
        assertSnapshot(of: condition.host(ExamResultView(model: model)), as: condition.strategy, named: condition.rawValue)
    }

    /// SCR-015 解説詳細(不正解の問題)
    @Test(arguments: ScreenCondition.allCases)
    func explanation(_ condition: ScreenCondition) async throws {
        let content = try SnapshotFixtures.content()
        let model = ExplanationViewModel(examID: content.definition.id, attemptID: SnapshotFixtures.attemptID,
            questionID: "Q2", resolver: SnapshotResolver(content: content),
            attempts: SnapshotAttempts(summaries: [try SnapshotFixtures.submitted()]),
            cards: SnapshotCards(), time: time, router: router)
        await model.load()
        assertSnapshot(of: condition.host(ExplanationView(model: model)), as: condition.strategy, named: condition.rawValue)
    }

    /// SCR-031 カード学習(新規カードの表面)
    @Test(arguments: ScreenCondition.allCases)
    func cardSession(_ condition: ScreenCondition) async throws {
        let content = try SnapshotFixtures.content()
        let model = CardSessionViewModel(content: content, deck: DeckKind.all.id, cards: SnapshotCards(),
            settings: SnapshotSettings(), time: time, calendar: SnapshotFixtures.calendar, router: router)
        await model.start()
        assertSnapshot(of: condition.host(CardSessionView(model: model)), as: condition.strategy, named: condition.rawValue)
    }

    /// SCR-042 ドキュメント閲覧
    @Test(arguments: ScreenCondition.allCases)
    func document(_ condition: ScreenCondition) async throws {
        let model = DocViewModel(content: try SnapshotFixtures.content(), subObjective: "1.1")
        await model.load()
        assertSnapshot(of: condition.host(DocView(model: model)), as: condition.strategy, named: condition.rawValue)
    }
}
#endif
