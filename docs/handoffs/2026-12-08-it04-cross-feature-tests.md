# 2026-12-08 IT-04 機能間の結合テストと、削除時の版の固定解除

## 今回の作業

前回の引き継ぎ（`2026-12-07-p4-s18-dark-audit-largest-text.md`）の残作業は、すべて手動・実機・GUI の作業だった。そのため、利用者の選択で、TST IT-04 の「自動(追加)・現在」の6件（IT-04-11、15〜19）を結合テストにした。

IT-04-18 で製品の不具合を見つけた。利用者の承認（案A: Presentation 側で解除する。既存 API の変更を含む）を得て修正した。S18 と P4 は未完了のまま。

## 変更

- `packages/AppComposition/Tests/AppCompositionTests/CrossFeatureTests.swift`（新規。6件）
  - 実際のパック（`ExamPrepApp/Resources/Packs`）、ディスクのストア、ViewModel をつなぐ。手順は `MainTabView` と同じ組み立て方。時計は UI テスト用の既定（2026-11-01T09:00:00Z）、seed は 42。
  - IT-04-11 `submittedAttemptOpensWithPinnedVersionAfterUpdate`
    - test-alpha の 1.0.0 で提出し、fixture を外して開き直して 1.1.0 を有効にする。
    - `Q-1.1-0001` は版によって違う（1.1.0 では revision 2、根拠に「改訂版の補足説明。」）。この差で、結果と解説が受験時の版で出ることを確かめる。
  - IT-04-15 `examMistakesReachMistakeDeckAndHomeDueAfterReview`: 3問を間違えて提出し、次を確かめる。
    - 誤答のデッキが3枚になる。
    - ホームでは、提出直後も、Easy で評価した直後も 0 枚。
    - 期限の後へ時計を進めて開き直すと 3 枚。
  - IT-04-16 `examAndPracticeAnswersReachAnalyticsAndWeakDomain`: 模試の誤答（ドメイン X）と練習の正答（ドメイン Y）が、分析と弱点に届く。
  - IT-04-17 `settingsApplyToNextExamAndDailyCardLimit`
    - シャッフルは次の模試にだけ効き、進行中の順は変わらない。
    - 新規の上限を 0 にすると、今日のカードが 2 枚から 0 枚になる。
  - IT-04-18 `deletingExamDataClearsScreensAndReleasesPins`: 提出済み・進行中の受験がある状態で、設定から試験のデータを削除する。
    - 履歴・カード・分析・再開の導線が消える。
    - `pins` と `retained` が空になる。
  - IT-04-19 `examDataStaysSeparatedAcrossSwitch`: test-alpha で学習してから test-beta に切り替えると、A のデータが出ない。A に戻すと、元のデータが残っている。
  - どのテストも、それが崩れていると無条件に通ってしまう前提（例: 有効な版が本当に 1.1.0 になったか、シャッフルで本当に順が変わったか）を `#require` で先に確かめる。
- 不具合の修正（IT-04-18・FT-08-18）
  - 設定からの削除は受験の記録を消すが、`PackStore` の `state.json` の固定と保持を残していた。固定が残った版は `garbageCollect` で消せなかった。
  - `packages/Domain/Sources/DomainInterfaces/PackPinning.swift`: `unpinAll(for:)` を追加した。
  - `packages/Data/Sources/ContentKit/PackStore.swift`: 試験の `pins` と `retained` を空にする。外すものがなければ書かない（全体の削除では、版を扱ったことのない試験にも呼ばれるため）。
  - `packages/Presentation/Sources/SettingsFeature/SettingsViewModel.swift`
    - init に `pins` と `allExamIDs` を追加した。
    - `confirmDelete` は、学習データと報告のキューを消した後で、対象の試験の固定を外す。対象は、試験の削除では選択中の試験、全体の削除では `allExamIDs` と選択中の試験（ID 順、重複なし）。
    - 学習データの削除に失敗したら外さない。解除だけ失敗したら削除の失敗を表示する。再実行すると、削除（繰り返しても結果は同じ）と解除をやり直す。
  - `packages/AppComposition/Sources/AppComposition/AppRootView.swift`: `dependencies.pins` と `context.catalog` の試験 ID を渡す。
  - テスト
    - `PackStoreTests`: `unpinAllReleasesOnlyThatExam`、`unpinAllWithoutStateWritesNothing`
    - `SettingsViewModelTests`: `deleteReleasesPinsAfterData`（3条件）、`pinReleaseFailureCanRetry`。`deleteFailureDoesNotFinish` にも、固定を外さないことの確認を加えた。
    - Fake の `TestPins`・`SnapshotPins` に `unpinAll` を足した。
- 文書
  - TST
    - IT-04: 6件の実施方法を書いた。IT-04-15・18 の期待結果を直した。第3節を更新した。未決事項 No.2 を決定にした。
    - FT-08: FT-08-18 の実施方法を書き、第3節を更新した。
    - IT-02: IT-02-14 の実施方法を更新した。
  - DDD-P2: 3.4 の規則と API の一覧を更新した。
  - DDD-P4: S16 の Red の表に1行加え、第2節に進捗を書いた。
  - CLAUDE.md を更新した。

## 判断と注意点

- **IT-04-15 の期待結果は、TST 側を直した。** 「提出するとホームの復習期限に入る」は、DDD-P4 S05（復習期限は学習済みのカードだけを数え、新規は除く）と合わない。誤答のカードは `FSRSCard.new` で作られる。製品は設計どおりなので、E2E-03-09 と同じ流れの記述に直した。
- **IT-04-18 では、版のディレクトリが消えることは確かめていない。** `garbageCollect` は、current・previous の版を、版の文字列で守る。同梱の fixture の版は固定を外しても current・previous として残るので、消えない。固定を外した版が消えることは `PackStoreTests.unpinAllReleasesOnlyThatExam` で確かめた。
- **FT-08-20（部分的な削除の失敗）は未解決のまま。** 今回加えた固定の解除の失敗も、`reports.removeAll` の失敗と同じ扱いになる。つまり `onDeleted` を呼ばないので、画面は削除前のまま残る。TST FT-08 の第3節に書いた。失敗をどこに表示するか（FT-08 の未決事項 3）を決めるときに、あわせて扱う。
- **全体の削除で固定を外すのは、カタログにある試験だけ。** カタログから消えた試験の固定は対象にならない（今はそのような試験はない）。

## 検証

- Red
  - 製品を変える前に `CrossFeatureTests` を実行した。IT-04-18 の `pins`・`retained` の2つの検証だけが失敗し、ほかの5件と、IT-04-18 のほかの検証は成功した。
  - `PackStoreTests` と `SettingsViewModelTests` は、`unpinAll` と新しい init がないため、コンパイルできなかった。
- 製品を変えた後
  - AppComposition 20件（新規6件を含む）は、2回続けて成功した。
  - Presentation 145件、Data 56件・91件、DomainModels 40件も成功した。
  - `scripts/coverage.sh packages/Domain 80` は、行カバレッジ 95.41% で通った。
  - スナップショット6件（iPhone 17 / iOS 27.0）と、`swift build --package-path packages/AppComposition -c release` も成功した。
- UI テスト `StartupTests/testSettingsShuffleAndDeleteExamDataOffline`（設定からの削除を画面で通す。iPhone 17 / iOS 27.0）は、条件によって結果が分かれた。
  - 作業ツリー: 4回中2回失敗した。どちらも202行の `XCTAssertTrue(open.isHittable)` で、シートの「完了」が消えた直後の確認だった。それ以降の確認（シャッフルが残る）は成功した。
  - 変更前の HEAD（`/private/tmp` の worktree、別の DerivedData）: 4回とも成功した。
  - 同じ worktree・同じ DerivedData に今回の差分を当てたもの: 6回とも成功した。
  - 判断: 今回の変更が原因ではない。削除の確定から「完了」が消えるまでの時間は、失敗した回も含めて変更の前後でほぼ同じだった（約1.9秒。失敗した回は2.3秒）。違ったのは実行環境の速さ（作業ツリーではテスト1件が41〜55秒、worktree では23〜37秒）。
  - 録画では、`MainTabView` が作り直されてホームが出たとき、シートはまだ下へ閉じる動きの途中だった。「完了」が消えてから、ホームのボタンをタップできるようになるまでに隙間があり、テストはその隙間を待たずに確かめている。この競合は前からあった（残作業 5）。
- `git diff --check` は成功した。`git grep -n -e 'import ContentKit' -e 'import Persistence' -- packages/Presentation` は0件だった。
- UI テストの全件は実行していない。

## 残作業

1. 前回からの継続（手動・実機・GUI）
   - E2E-06-06 の証跡の目視による判定
   - Accessibility Inspector の監査
   - 実機の VoiceOver（AC-07）
   - 視差効果を減らす設定の確認（E2E-06-09）
   - NFR-01 の実機計測
   - test-beta の全画面の手動確認
2. IT-04 の残り
   - IT-04-06: 登録表が一致しないときに起動を拒否すること。登録表を差し替える手段が要る。
   - IT-04-13: 保存された次回の期限の値そのもの。
   - IT-04-20（リリース前）: 保持の上限を超えた受験。
3. FT-08-20: 部分的な削除の失敗の表示（未決事項 3 の決定が先）。
4. TST の、ほかの「自動(追加)・現在」のテスト
   - E2E-01・02・04 の UI テスト
   - FT-07-08・09 など
5. `StartupTests.testSettingsShuffleAndDeleteExamDataOffline` の202行は、待たずに確かめている。
   - 案: `XCTNSPredicateExpectation`（`isHittable == true`）などで、タップできるまで待つ。
   - 遅い環境では失敗することがあるので、UI テストの全件を実行する前に直すとよい。テストの変更なので、利用者の判断を待つ。

## コミットの状態

すべて未コミット（コミットは利用者が行う）。dev は origin/dev と同じ位置から作業を始めた。
