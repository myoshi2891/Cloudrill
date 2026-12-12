import Foundation
import Testing
import DomainModels
import DomainInterfaces
import StudyModels
import ContentKit
import AppCore
import ExamFeature
import PracticeFeature
import FlashcardFeature
import HomeFeature
import AnalyticsFeature
import SettingsFeature
@testable import AppComposition

/// IT-04-11、15〜19: 実際のパックと実際のストアをつなぎ、ある機能の結果が別の機能に届くことを確かめる。
/// 時計は UITestingConfiguration の既定(2026-11-01T09:00:00Z)に固定され、乱数の seed は 42。
@MainActor struct CrossFeatureTests {
    private enum Pick { case correct, wrong }

    private func temporary() -> URL { FileManager.default.temporaryDirectory.appending(path: "cross-feature-\(UUID())") }

    private func makeEnvironment(_ arguments: [String], root: URL) async throws -> AppEnvironment {
        try await AppEnvironment.uiTesting(arguments: ["-ui-testing"] + arguments, packsRoot: AppEnvironmentTests.packs,
                                           workingDirectory: root)
    }

    // MARK: 画面の ViewModel(MainTabView と同じ組み立て)

    private func home(_ environment: AppEnvironment) async throws -> HomeState {
        let deps = environment.dependencies
        let content = try #require(environment.activeExam.content)
        let model = HomeViewModel(definition: content.definition, answers: deps.answers, cards: deps.cards,
                                  attempts: deps.attempts, time: deps.time, router: environment.activeExam.router)
        await model.refresh()
        #expect(model.state.alert == nil)
        return model.state
    }

    private func analytics(_ environment: AppEnvironment) async throws -> AnalyticsState {
        let content = try #require(environment.activeExam.content)
        let model = AnalyticsViewModel(definition: content.definition, answers: environment.dependencies.answers)
        await model.refresh()
        #expect(!model.state.loadFailed)
        return model.state
    }

    private func decks(_ environment: AppEnvironment) async throws -> [Deck] {
        let deps = environment.dependencies
        let content = try #require(environment.activeExam.content)
        let model = DeckListViewModel(content: content, cards: deps.cards, settings: deps.settings, time: deps.time,
                                      calendar: .current, router: environment.activeExam.router)
        await model.refresh()
        #expect(model.state.alert == nil)
        return model.state.decks
    }

    private func cardSession(_ environment: AppEnvironment, deck: DeckKind) async throws -> CardSessionViewModel {
        let deps = environment.dependencies
        let model = CardSessionViewModel(content: try #require(environment.activeExam.content), deck: deck.id,
            cards: deps.cards, settings: deps.settings, time: deps.time, calendar: .current, router: environment.activeExam.router)
        await model.start()
        #expect(model.state.alert == nil)
        return model
    }

    private func makeSettings(_ environment: AppEnvironment, root: URL) async throws -> SettingsViewModel {
        let deps = environment.dependencies
        let content = try #require(environment.activeExam.content)
        let model = SettingsViewModel(examID: content.definition.id, examName: content.definition.shortName,
            vendors: environment.activeExam.vendors, appVersion: "1.0.0", settings: deps.settings,
            dataManagement: deps.dataManagement, reports: deps.reports, pins: deps.pins,
            allExamIDs: environment.activeExam.catalog.map(\.id), time: deps.time, exportDirectory: root.appending(path: "export"),
            onDeleted: { [activeExam = environment.activeExam] examID in await activeExam.didDeleteData(examID: examID) })
        await model.load()
        #expect(model.isLoaded)
        return model
    }

    // MARK: 模試の操作(解答画面と見直しが同じ ViewModel を共有する、ExamSessionStore の経路)

    private func startExam(_ environment: AppEnvironment) async throws -> (AttemptSnapshot, ExamSessionViewModel) {
        let deps = environment.dependencies
        let content = try #require(environment.activeExam.content)
        let start = ExamStartViewModel(content: content, examSet: 1, attempts: deps.attempts, pins: deps.pins,
            settings: deps.settings, time: deps.time, seedProvider: deps.seedProvider, router: environment.activeExam.router)
        await start.start()
        #expect(start.error == nil)
        let attempt = try #require(try await deps.attempts.inProgress(examID: content.definition.id))
        let session = ExamSessionStore(examID: content.definition.id, dependencies: deps, router: environment.activeExam.router)
            .model(for: attempt.id)
        await session.load()
        return (attempt, session)
    }

    /// index の問題に答え、その問題を返す。誤答は正しくない選択肢を1つ選ぶ
    @discardableResult
    private func answer(_ session: ExamSessionViewModel, at index: Int, _ pick: Pick,
                        content: any ExamContentProvider) async throws -> Question {
        await session.move(to: index)
        let id = try #require(session.state.question?.id)
        let question = try #require(try await content.questions(ids: [id]).first)
        let chosen: [String]
        if pick == .correct {
            chosen = question.choices.filter(\.isCorrect).map(\.id)
        } else {
            chosen = [try #require(question.choices.first { !$0.isCorrect }).id]
        }
        for choice in chosen { await session.select(choiceID: choice) }
        #expect(session.state.alert == nil)
        return question
    }

    private func submit(_ session: ExamSessionViewModel) async {
        await session.openReview()
        let review = ExamReviewViewModel(session: session)
        await review.load()
        review.submitTapped()
        await review.confirmSubmit()
        #expect(session.state.alert == nil)
    }

    // MARK: IT-04-11

    @Test func submittedAttemptOpensWithPinnedVersionAfterUpdate() async throws {
        // Arrange: test-alpha 1.0.0 で Q-1.1-0001 を含む模試を提出する
        let root = temporary()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ["-store-path", root.appending(path: "history").path]
        let first = try await makeEnvironment(["-content-fixture", "test-alpha"] + store, root: root)
        let firstContent = try #require(first.activeExam.content)
        try #require(firstContent.packVersion == "1.0.0")
        let revised = "Q-1.1-0001"
        let (attempt, session) = try await startExam(first)
        let index = try #require(attempt.snapshot.order.items.firstIndex { $0.questionID == revised })
        try await answer(session, at: index, .wrong, content: firstContent)
        await submit(session)

        // Act: fixture を外して開き直すと、同梱の 1.1.0 が有効になる
        let updated = try await makeEnvironment(store, root: root)
        let deps = updated.dependencies

        // Assert(前提): 有効な版が新しくなり、同じ問題の改訂が変わっている
        #expect(updated.activeExam.state.examID == "test-alpha")
        let active = try #require(updated.activeExam.content)
        try #require(active.packVersion == "1.1.0")
        try #require(try await active.questions(ids: [revised]).first?.revision == 2)
        // Assert: 結果は受験時の出題順、解説は受験時の版で表示する
        let result = ExamResultViewModel(examID: "test-alpha", attemptID: attempt.id, resolver: deps.contentResolver,
                                         attempts: deps.attempts, router: updated.activeExam.router)
        await result.load()
        #expect(result.error == nil)
        #expect(result.summary?.attempt.packVersion == "1.0.0")
        #expect(result.questions.map(\.id) == attempt.snapshot.order.items.map(\.questionID))
        let explanation = ExplanationViewModel(examID: "test-alpha", attemptID: attempt.id, questionID: revised,
            resolver: deps.contentResolver, attempts: deps.attempts, cards: deps.cards, time: deps.time,
            router: updated.activeExam.router)
        await explanation.load()
        #expect(explanation.error == nil)
        #expect(explanation.question?.revision == 1)
        let rationale = try #require(explanation.question?.choices.first { $0.id == "a" }?.rationale.ja)
        #expect(!rationale.contains("改訂版"))
        let pins = try await updated.packStore.state(for: "test-alpha")
        #expect(pins.pins[attempt.id] == "1.0.0")
        #expect(pins.retained.contains(attempt.id))
    }

    // MARK: IT-04-15

    @Test func examMistakesReachMistakeDeckAndHomeDueAfterReview() async throws {
        // Arrange: 学習履歴とカードの記録がない状態
        let root = temporary()
        defer { try? FileManager.default.removeItem(at: root) }
        let arguments = ["-content-fixture", "test-beta", "-store-path", root.appending(path: "history").path]
        let first = try await makeEnvironment(arguments, root: root)
        let content = try #require(first.activeExam.content)
        try #require(try await home(first).dueCards == 0)

        // Act: 3問を間違えて提出する
        let (_, session) = try await startExam(first)
        var mistakes: [String] = []
        for index in 0..<3 { mistakes.append(try await answer(session, at: index, .wrong, content: content).id) }
        await submit(session)

        // Assert: 誤答のデッキに入る。新規のカードなので、ホームの期限の来たカードには数えない(DDD-P4 S05)
        let mistakeDeck = try #require(try await decks(first).first { $0.kind == .mistakes })
        #expect(mistakeDeck.total == 3)
        #expect(mistakeDeck.dueToday == 3)
        #expect(try await home(first).dueCards == 0)

        // Act: 誤答のデッキを Easy ですべて評価する(期限が翌日以降になる)
        let study = try await cardSession(first, deck: .mistakes)
        #expect(study.faces.count == 3)
        while study.state.phase == .studying {
            study.flip()
            await study.rate(.easy)
            try #require(study.state.alert == nil)
        }
        #expect(study.state.ratings[.easy] == 3)
        var dues: [Date] = []
        for id in mistakes {
            let card = try #require(try await first.dependencies.cards.card(id: "Q:" + id, examID: content.definition.id))
            #expect(card.phase == .review)
            dues.append(card.due)
        }
        let now = first.dependencies.time.now()
        let latest = try #require(dues.max())
        // 同じ日のうちに期限が来ない(E2E-03-09)。日はデッキと同じ Calendar の翌日 0:00 で区切る
        let calendar = Calendar.current
        let startOfTomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)))
        #expect(dues.allSatisfy { $0 >= startOfTomorrow })
        #expect(try await home(first).dueCards == 0)

        // Assert: 最も遅い期限の後に時計を進めて開き直すと、評価した枚数が出る
        let advance = Int(latest.timeIntervalSince(now).rounded(.up)) + 1
        let later = try await makeEnvironment(arguments + ["-advance-on-launch", "\(advance)"], root: root)
        #expect(try await home(later).dueCards == 3)
    }

    // MARK: IT-04-16

    @Test func examAndPracticeAnswersReachAnalyticsAndWeakDomain() async throws {
        // Arrange
        let root = temporary()
        defer { try? FileManager.default.removeItem(at: root) }
        let environment = try await makeEnvironment(["-content-fixture", "test-beta", "-store-in-memory"], root: root)
        let deps = environment.dependencies
        let content = try #require(environment.activeExam.content)

        // Act: 模試でドメイン X を1問間違えて提出し、練習でドメイン Y を1問正解する
        let (_, session) = try await startExam(environment)
        let weak = try await answer(session, at: 0, .wrong, content: content).domain
        await submit(session)
        let strong = try #require(content.definition.domains.first { $0.id != weak }?.id)
        let practice = PracticeViewModel(content: content, preset: .domain(strong), answers: deps.answers, cards: deps.cards,
                                         time: deps.time, router: environment.activeExam.router, seedProvider: deps.seedProvider)
        await practice.start()
        let question = try #require(practice.current)
        #expect(question.domain == strong)
        for choice in question.choices where choice.isCorrect { practice.select(choice.id) }
        await practice.submit()
        #expect(practice.state.phase == .feedback)

        // Assert: 両方の解答が、ドメイン別の正答率と弱点に入る
        let facts = try await deps.answers.answers(examID: content.definition.id)
        #expect(facts.count == 2)
        #expect(Set(facts.map(\.mode)) == [StudyMode.exam, .practice])
        let sections = try await analytics(environment).sections
        #expect(sections.count == content.definition.domains.count)
        for section in sections {
            let expected = switch section.id {
            case weak: ScoreTally(correct: 0, total: 1)
            case strong: ScoreTally(correct: 1, total: 1)
            default: ScoreTally(correct: 0, total: 0)
            }
            #expect(section.domain.tally == expected, "ドメイン \(section.id)")
        }
        #expect(try await home(environment).weakDomain == weak)
    }

    // MARK: IT-04-17

    @Test func settingsApplyToNextExamAndDailyCardLimit() async throws {
        // Arrange
        let root = temporary()
        defer { try? FileManager.default.removeItem(at: root) }
        let environment = try await makeEnvironment(["-content-fixture", "test-beta", "-store-in-memory"], root: root)
        let deps = environment.dependencies
        let content = try #require(environment.activeExam.content)
        let settings = try await makeSettings(environment, root: root)
        func canonical(_ attempt: AttemptSnapshot) async throws -> [[String]] {
            let ids = attempt.snapshot.order.items.map(\.questionID)
            let questions = try await content.questions(ids: ids)
            return ids.map { id in questions.first { $0.id == id }?.choices.map(\.id) ?? [] }
        }

        // Act: シャッフルを ON にして模試を開始する
        await settings.setShuffleChoices(true)
        #expect(settings.error == nil)
        let start = ExamStartViewModel(content: content, examSet: 1, attempts: deps.attempts, pins: deps.pins,
            settings: deps.settings, time: deps.time, seedProvider: deps.seedProvider, router: environment.activeExam.router)
        await start.start()
        let shuffled = try #require(try await deps.attempts.inProgress(examID: content.definition.id))
        // Assert(前提): 少なくとも1問は選択肢の順が元と違う
        let shuffledCanonical = try await canonical(shuffled)
        try #require(shuffled.snapshot.order.items.map(\.choiceIDs) != shuffledCanonical)

        // Act: 進行中にシャッフルを OFF にする
        await settings.setShuffleChoices(false)
        #expect(settings.error == nil)
        // Assert: 進行中の模試の順は変わらない。開き直した解答画面も保存した順で出す
        let running = try #require(try await deps.attempts.inProgress(examID: content.definition.id))
        #expect(running.id == shuffled.id)
        #expect(running.snapshot.order == shuffled.snapshot.order)
        let session = ExamSessionStore(examID: content.definition.id, dependencies: deps, router: environment.activeExam.router)
            .model(for: running.id)
        await session.load()
        #expect(session.state.question?.choices.map(\.id) == shuffled.snapshot.order.items.first?.choiceIDs)

        // Act: 破棄して、次の模試を開始する
        await start.abandon()
        #expect(start.error == nil)
        let next = ExamStartViewModel(content: content, examSet: 1, attempts: deps.attempts, pins: deps.pins,
            settings: deps.settings, time: deps.time, seedProvider: deps.seedProvider, router: environment.activeExam.router)
        await next.start()
        let plain = try #require(try await deps.attempts.inProgress(examID: content.definition.id))
        // Assert: 次に開始した模試にだけ反映する
        #expect(plain.id != shuffled.id)
        let plainCanonical = try await canonical(plain)
        #expect(plain.snapshot.order.items.map(\.choiceIDs) == plainCanonical)

        // Arrange(前提): 新規のカード2枚が、今日の出題に入っている
        let all = try #require(try await decks(environment).first { $0.kind == .all })
        try #require(all.total == 2 && all.dueToday == 2)
        // Act: 1日の新規の上限を 0 にする
        await settings.setDailyNewCards(0)
        #expect(settings.error == nil)
        // Assert: その日の出題数が変わる
        #expect(try await decks(environment).first { $0.kind == .all }?.dueToday == 0)
        #expect(try await cardSession(environment, deck: .all).state.phase == .empty)
    }

    // MARK: IT-04-18

    @Test func deletingExamDataClearsScreensAndReleasesPins() async throws {
        // Arrange: 提出済み(保持・誤答のカード)と進行中(固定)の受験を1件ずつ作る
        let root = temporary()
        defer { try? FileManager.default.removeItem(at: root) }
        let environment = try await makeEnvironment(["-content-fixture", "test-beta", "-store-path",
                                                 root.appending(path: "history").path], root: root)
        let deps = environment.dependencies
        let content = try #require(environment.activeExam.content)
        let examID = content.definition.id
        let (submitted, first) = try await startExam(environment)
        try await answer(first, at: 0, .wrong, content: content)
        await submit(first)
        let (running, second) = try await startExam(environment)
        try await answer(second, at: 1, .wrong, content: content)
        // Assert(前提): 各タブにデータがあり、2件の受験が版を固定している
        let pinsBefore = try await environment.packStore.state(for: examID)
        try #require(Set(pinsBefore.pins.keys) == [submitted.id, running.id])
        try #require(pinsBefore.retained == [submitted.id])
        let homeBefore = try await home(environment)
        try #require(homeBefore.resumeAttemptID == running.id && homeBefore.weakDomain != nil)
        try #require(try await !analytics(environment).isEmpty)
        try #require(try await decks(environment).contains { $0.kind == .mistakes })
        try #require(try await deps.attempts.history(examID: examID).count == 1)
        let revision = environment.activeExam.state.dataRevision

        // Act: 設定から、この試験のデータを削除する
        let settings = try await makeSettings(environment, root: root)
        settings.requestDelete(.exam)
        await settings.confirmDelete(.exam)

        // Assert: 履歴・カード・分析・再開の導線が消える
        #expect(settings.error == nil)
        #expect(environment.activeExam.state.dataRevision == revision + 1)
        #expect(environment.activeExam.state.examID == examID)
        #expect(try await deps.attempts.history(examID: examID).isEmpty)
        #expect(try await deps.attempts.inProgress(examID: examID) == nil)
        #expect(try await deps.answers.answers(examID: examID).isEmpty)
        #expect(try await deps.cards.scheduledCards(examID: examID).isEmpty)
        let homeAfter = try await home(environment)
        #expect(homeAfter.resumeAttemptID == nil)
        #expect(homeAfter.weakDomain == nil)
        #expect(homeAfter.dueCards == 0)
        #expect(try await analytics(environment).isEmpty)
        #expect(try await !decks(environment).contains { $0.kind == .mistakes })
        // Assert: 版の固定と保持が外れる(版のディレクトリの削除は IT-02-14、IT-04-20)
        let pinsAfter = try await environment.packStore.state(for: examID)
        #expect(pinsAfter.pins.isEmpty)
        #expect(pinsAfter.retained.isEmpty)
    }

    // MARK: IT-04-19

    @Test func examDataStaysSeparatedAcrossSwitch() async throws {
        // Arrange: 2試験がある状態で、試験 A(test-alpha)の模試・練習・カードを行う
        let root = temporary()
        defer { try? FileManager.default.removeItem(at: root) }
        let environment = try await makeEnvironment(["-store-path", root.appending(path: "history").path], root: root)
        let deps = environment.dependencies
        await environment.activeExam.switchExam(to: "test-alpha")
        let alpha = try #require(environment.activeExam.content)
        try #require(alpha.definition.id == "test-alpha")
        let (attempt, session) = try await startExam(environment)
        try await answer(session, at: 0, .wrong, content: alpha)
        await submit(session)
        let practice = PracticeViewModel(content: alpha, answers: deps.answers, cards: deps.cards, time: deps.time,
                                         router: environment.activeExam.router, seedProvider: deps.seedProvider)
        await practice.start()
        let practiced = try #require(practice.current)
        for choice in practiced.choices where choice.isCorrect { practice.select(choice.id) }
        await practice.submit()
        #expect(practice.state.phase == .feedback)
        let study = try await cardSession(environment, deck: .all)
        let reviewed = try #require(study.current?.id)
        study.flip()
        await study.rate(.easy)
        #expect(study.state.alert == nil)
        let alphaHome = try await home(environment)
        let alphaSections = try await analytics(environment).sections
        try #require(alphaHome.weakDomain != nil)

        // Act: 試験 B(test-beta)に切り替える
        await environment.activeExam.switchExam(to: "test-beta")
        let beta = try #require(environment.activeExam.content)
        try #require(beta.definition.id == "test-beta")

        // Assert: B のホーム・分析・カード・履歴に、A のデータが出ない
        let betaHome = try await home(environment)
        #expect(betaHome.weakDomain == nil)
        #expect(betaHome.resumeAttemptID == nil)
        #expect(betaHome.dueCards == 0)
        #expect(try await analytics(environment).isEmpty)
        let betaDecks = try await decks(environment)
        #expect(!betaDecks.contains { $0.kind == .mistakes })
        let betaAll = try #require(betaDecks.first { $0.kind == .all })
        #expect(betaAll.total == 2)
        #expect(betaAll.dueToday == 2)
        #expect(try await deps.attempts.history(examID: "test-beta").isEmpty)
        #expect(try await deps.answers.answers(examID: "test-beta").isEmpty)
        #expect(try await deps.cards.scheduledCards(examID: "test-beta").isEmpty)

        // Act: A に戻る
        await environment.activeExam.switchExam(to: "test-alpha")
        try #require(environment.activeExam.content?.definition.id == "test-alpha")

        // Assert: A の元のデータが残っている
        #expect(try await deps.attempts.history(examID: "test-alpha").map(\.id) == [attempt.id])
        #expect(try await deps.answers.answers(examID: "test-alpha").count == 2)
        #expect(try await home(environment).weakDomain == alphaHome.weakDomain)
        #expect(try await analytics(environment).sections == alphaSections)
        #expect(try await decks(environment).first { $0.kind == .mistakes }?.total == 1)
        #expect(try await deps.cards.card(id: reviewed, examID: "test-alpha")?.phase == .review)
    }
}
