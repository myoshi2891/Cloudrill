#if canImport(UIKit)
import Foundation
import DomainModels
import DomainInterfaces
import StudyModels
import ExamEngine
import FSRS
import QuestionSelector
import DomainTestSupport

/// スナップショット用の固定データ。日時・ID・文言をすべて固定し、記録のたびに同じ画像になるようにする。
/// AppCoreTests のハーネスは別ターゲットで使えないため、表示に必要な最小限だけをここに置く。
enum SnapshotFixtures {
    static let now = Date(timeIntervalSince1970: 1_800_000_000)
    static let attemptID = UUID(uuidString: "00000000-0000-0000-0000-000000000018") ?? UUID()
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo") ?? .gmt
        return calendar
    }()

    /// `content/tests/fixtures/valid-json` の test-alpha(PCA と同じ形)を読む
    static func content() throws -> SnapshotContent {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appending(path: "../../../../content/tests/fixtures/valid-json")
        let definition = try JSONDecoder().decode(ExamDefinition.self,
            from: Data(contentsOf: root.appending(path: "exams/test-alpha/exam.json")))
        let vendors = try JSONDecoder().decode(VendorsFile.self, from: Data(contentsOf: root.appending(path: "vendors.json")))
        guard let vendor = vendors.vendors.first(where: { $0.id == definition.vendor }) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let doc = try JSONDecoder().decode(DocEntry.self, from: Data(
            #"{"subObjective":"1.1","title":"ネットワーク設計の要点","references":[{"title":"公式ドキュメント","url":"https://example.com/docs","license":"CC-BY-4.0"}],"path":"docs/1.1.md"}"#.utf8))
        return SnapshotContent(definition: definition, vendor: vendor, questions: questions(), cards: try flashcards(), docs: [doc])
    }

    static func questions() -> [Question] {
        (0..<3).map { index in
            var question = QuestionBuilder.single(correct: "a").with(\.id, "Q\(index)")
                .with(\.subObjective, "1.1")
                .with(\.stem, LocalizedText(ja: "社内システムを移行する。可用性を保ちつつ運用負荷を下げる構成として、最も適切なものはどれか。（問題 \(index + 1)）"))
                .build()
            question.choices = zip(question.choices, ["マネージドサービスを使い、複数ゾーンに配置する",
                                                      "単一の仮想マシンに集約する",
                                                      "オンプレミスに残し、手動でバックアップする",
                                                      "すべてのリソースを1つのリージョンの1ゾーンに置く"]).map { choice, text in
                var value = choice
                value.text = LocalizedText(ja: text)
                value.rationale = LocalizedText(ja: value.isCorrect ? "複数ゾーンへの配置で可用性を保ち、運用はマネージドに任せられる。" : "可用性または運用負荷の要件を満たさない。")
                return value
            }
            return question
        }
    }

    static func flashcards() throws -> [Flashcard] {
        let json = #"""
        [{"id":"C1","domain":1,"subObjective":"1.1","front":{"ja":"複数ゾーンに配置する主な目的は？"},
          "back":{"ja":"ゾーン障害時にもサービスを継続するため。"},"relatedQuestionIDs":[]}]
        """#
        return try JSONDecoder().decode([Flashcard].self, from: Data(json.utf8))
    }

    /// 開始直後の模試(1問目に「a」を選択済み)
    static func inProgress() throws -> AttemptSnapshot {
        var session = ExamSession(order: order(), duration: .seconds(7200), timerPolicy: .init())
        try session.handle(.start, at: now)
        try session.select(.choices(["a"]), for: "Q0")
        return AttemptSnapshot(id: attemptID, examID: "test-alpha", examSet: 1, packVersion: "1.0.0",
                               startedAt: now, snapshot: session.snapshot)
    }

    /// 提出済みの模試(3問中2問正解)
    static func submitted() throws -> AttemptSummary {
        var session = ExamSession(order: order(), duration: .seconds(7200), timerPolicy: .init())
        try session.handle(.start, at: now)
        for (id, choice) in [("Q0", "a"), ("Q1", "a"), ("Q2", "b")] { try session.select(.choices([choice]), for: id) }
        let date = now.addingTimeInterval(98 * 60)
        try session.handle(.openReview, at: date)
        try session.handle(.submit, at: date)
        return AttemptSummary(attempt: AttemptSnapshot(id: attemptID, examID: "test-alpha", examSet: 1, packVersion: "1.0.0",
            startedAt: now, snapshot: session.snapshot), submittedAt: date, reason: .user,
            total: ScoreTally(correct: 2, total: 3))
    }

    private static func order() -> QuestionOrder {
        QuestionOrder(items: questions().map { .init(questionID: $0.id, choiceIDs: $0.choices.map(\.id)) })
    }
}

struct SnapshotContent: ExamContentProvider {
    let definition: ExamDefinition
    let vendor: Vendor
    let packVersion = "1.0.0"
    let questions: [Question]
    let cards: [Flashcard]
    let docs: [DocEntry]
    var questionIndex: [QuestionIndexEntry] { [] }
    var examSets: [ExamSet] { [] }
    var docsIndex: [DocEntry] { docs }
    init(definition: ExamDefinition, vendor: Vendor, questions: [Question], cards: [Flashcard], docs: [DocEntry]) {
        self.definition = definition; self.vendor = vendor; self.questions = questions; self.cards = cards; self.docs = docs
    }
    func questions(ids: [String]) async throws(ContentError) -> [Question] { questions.filter { ids.contains($0.id) } }
    func flashcards() async throws(ContentError) -> [Flashcard] { cards }
    func caseStudies() async throws(ContentError) -> [CaseStudy] { [] }
    func decisionTrees() async throws(ContentError) -> [DecisionTree] { [] }
    func keywordDrills() async throws(ContentError) -> [KeywordDrill] { [] }
    func docBody(for entry: DocEntry) async throws(ContentError) -> String {
        """
        # ネットワーク設計の要点

        VPC は**グローバル**なリソースで、サブネットはリージョンに属する。

        - 共有 VPC で組織内のネットワークを集中管理する
        - VPC ネットワーク ピアリングで別の VPC と接続する

        > 本番と開発のネットワークは分ける。
        """
    }
}

struct SnapshotResolver: ExamContentResolving {
    let content: SnapshotContent
    func content(for examID: ExamID, version: String) async throws(ContentError) -> any ExamContentProvider { content }
}

/// 受験の保存先。読み出しは固定値を返し、書き込みは状態を変えない
actor SnapshotAttempts: ExamAttemptRepository {
    let current: AttemptSnapshot?
    let summaries: [AttemptSummary]
    init(current: AttemptSnapshot? = nil, summaries: [AttemptSummary] = []) { self.current = current; self.summaries = summaries }
    func start(examID: ExamID, examSet: Int, packVersion: String, snapshot: ExamSession.Snapshot) throws(PersistenceError) -> UUID {
        SnapshotFixtures.attemptID
    }
    func save(snapshot: ExamSession.Snapshot, for attemptID: UUID) throws(PersistenceError) {}
    func record(_ answer: AnswerFact, in attemptID: UUID) throws(PersistenceError) {}
    func finalize(attemptID: UUID, result: ExamResult, reason: SubmitReason, at date: Date) throws(PersistenceError) {}
    func abandon(attemptID: UUID) throws(PersistenceError) {}
    func inProgress(examID: ExamID) throws(PersistenceError) -> AttemptSnapshot? { current }
    func history(examID: ExamID) throws(PersistenceError) -> [AttemptSummary] { summaries }
}

struct SnapshotAnswers: AnswerHistoryRepository {
    func record(_ answer: AnswerFact) async throws(PersistenceError) {}
    func answers(examID: ExamID) async throws(PersistenceError) -> [AnswerFact] { [] }
    func outcomes(examID: ExamID) async throws(PersistenceError) -> [AnswerOutcome] { [] }
    func practiceHistory(examID: ExamID, now: Date) async throws(PersistenceError) -> PracticeHistory { .init() }
    func markServed(questionIDs: [String], examID: ExamID, at date: Date) async throws(PersistenceError) {}
    func setFlag(_ flagged: Bool, questionID: String, examID: ExamID, at date: Date) async throws(PersistenceError) {}
}

struct SnapshotCards: CardStateRepository {
    func card(id: String, examID: ExamID) async throws(PersistenceError) -> FSRSCard? { nil }
    func apply(_ outcome: ReviewOutcome, cardID: String, examID: ExamID) async throws(PersistenceError) {}
    func scheduledCards(examID: ExamID) async throws(PersistenceError) -> [(id: String, card: FSRSCard)] { [] }
    func reviewCount(examID: ExamID, on day: DateInterval) async throws(PersistenceError) -> (introduced: Int, reviewed: Int) { (0, 0) }
    func addCardFromQuestion(questionID: String, examID: ExamID, at date: Date) async throws(PersistenceError) {}
}

struct SnapshotSettings: SettingsRepository {
    func settings() async throws(PersistenceError) -> UserSettings { UserSettings() }
    func preference(examID: ExamID) async throws(PersistenceError) -> ExamPreference { .default }
    func save(settings: UserSettings, at date: Date) async throws(PersistenceError) {}
    func save(preference: ExamPreference, examID: ExamID, at date: Date) async throws(PersistenceError) {}
}

struct SnapshotPins: PackPinning {
    func pin(_ version: String, for examID: ExamID, attemptID: UUID) async throws(ContentError) {}
    func retain(attemptID: UUID, for examID: ExamID) async throws(ContentError) {}
    func unpin(attemptID: UUID, for examID: ExamID) async throws(ContentError) {}
    func unpinAll(for examID: ExamID) async throws(ContentError) {}
    func pinnedExamIDs() async throws(ContentError) -> Set<ExamID> { [] }
}
#endif
