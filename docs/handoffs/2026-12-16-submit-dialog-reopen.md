# 2026-12-16 提出しても結果画面に進まない不具合の修正

## 今回の作業

前回の引き継ぎ（`2026-12-08-it04-cross-feature-tests.md`）の残作業を確認したところ、PR #22 を main にマージした後の `app-test` が失敗していた（run 48979815201、2026-12-12）。利用者の選択で、これを先に扱った。あわせて、残作業5（`StartupTests` の202行）と、CI が失敗したときの証跡の回収を入れた。

## 原因

模試の提出を確定しても、見直し一覧に残ったまま結果画面に進まないことがあった（失敗したのは `StartupTests.testResultExplanationAndCardActionsOffline` の75行）。

1. `ExamReviewView` の確認ダイアログは、閉じた通知（`isPresented` の `set(false)`）を捨てていた（P4-S08 から）。
2. 確定の処理は `Task` で少し遅れて動く。iOS 26.4 では、次の画面の更新に間に合わないと、SwiftUI がダイアログを開き直す。
3. 開く動きの途中で経路を `[解答, 見直し]` から `[結果]` に置き換えると、見直しを画面から取り除く動きが失われる。ルーターの経路は正しいままなので、ViewModel のテストでは見つからない。
4. 止まった画面では、問題と提出のボタンがすべて無効になる。タブを切り替えて戻ると、画面は白くなる。

iOS 27.0 では、確定を 650ms 遅らせてもダイアログは開き直さなかった。手元の参照端末では再現せず、CI の iOS 26.4 で再現した。

## 変更

- `packages/Presentation/Sources/ExamFeature/ExamReviewView.swift`: 閉じた通知で確認の状態を消し、確定する内容は `presenting:` からボタンへ渡す。`SettingsView` の削除の確認（P4-S16）と同じ書き方。
- `packages/Presentation/Sources/ExamFeature/ExamReviewViewModel.swift`: `confirmSubmit` が、ダイアログから確認の内容を受け取れるようにした。引数は省略でき、既存の呼び出しは変わらない。
- `packages/Presentation/Tests/AppCoreTests/ExamReviewViewModelTests.swift`: `confirmationSurvivesDialogDismissal` を追加した。閉じた通知が先に届いても、確定は失われず、1回だけ提出する。
- `ExamPrepAppUITests/StartupTests.swift`: 設定のシートが閉じた後、ホームのボタンを押せるようになるまで待つ（`wait(for: \.isHittable, toEqual: true, timeout: 5)`）。
- `.github/workflows/app-test.yml`: UI テストが失敗したときだけ、結果（画面の階層・スクリーンショット・録画）を成果物 `cloudrill-startup.xcresult` として7日間残す。
- 文書: DDD-P4（3.2 に確認ダイアログの規約、S08 の Red の表、第2節の進捗）、TST（FT-02-19、E2E-01 第3節）、CLAUDE.md。

## 検証

### 修正の前後の比較（CI、iOS 26.4、arm64）

起動 → 開始 → 解答0件で提出を確定し、10秒以内に結果画面へ進むかを数えた。「遅れ」は、確定の処理だけを意図的に遅らせたもの。

| 条件 | 回数 | ダイアログが開き直した | 止まった |
|---|---|---|---|
| 修正前・遅れなし | 25 | 5 | 5 |
| 修正前・遅れ 250ms | 10 | 6 | 6 |
| 修正後・遅れ 250ms | 30 | 0 | 0 |
| 修正後・遅れなし | 40 | 0 | 0 |

修正前の35回では、「開き直した起動」と「止まった起動」が1件の例外もなく一致した（run 49584764433）。

### 修正後の本体

- Presentation 172件（新規1件を含む）、AppComposition 20件、AppComposition の Release ビルド: 成功。
- 参照端末（iPhone 17 / iOS 27.0）: UI テスト15件（監査10件、最大文字サイズの証跡2件、`testResultExplanationAndCardActionsOffline`、`testSettingsShuffleAndDeleteExamDataOffline`、`testReviewJumpCancelAndManualSubmission`）とスナップショット6件が成功。空き容量が足りず、UI テストは3回に分けた。残りの17件は、参照端末では実行していない（下の CI で成功）。
- CI（iOS 26.4）で `app-test` の一式: 32件中20件が成功し、失敗は0件（iPhone 17 Pro / iOS 26.4.1、run 49589957909）。残りの12件は参照端末専用のスキップで、上の15件に含まれる。
- `git diff --check` は成功。`git grep -n -e 'import ContentKit' -e 'import Persistence' -- packages/Presentation` は0件。

## 判断と注意点

- **残っている危険: 「模試を提出する」を押した直後に時間切れになった場合。** 押した 150ms 後に自動提出させると、修正後でも20回中20回止まった（CI、iOS 26.4、run 49590134965）。仕組みは上の原因の3と同じで、ダイアログが開く途中に経路を置き換えるため。提出は保存されるが、結果を開き直す画面がない（受験履歴は P6-S04）。
  - ダイアログを開いたまま放置して時間切れになる流れは、20回中20回、結果画面に進んだ（押して6秒後に自動提出。同じ run）。
  - 150ms と6秒の間の境界は測っていない。1秒後の条件は、UI テスト側の前提（ダイアログが見えること）で落ちたため、結果画面までは確かめていない。診断ログでは、20回とも見直しが画面から取り除かれていた（run 49584764433）。
  - 対処の案: 残り時間が2秒以下なら、`submitTapped` でダイアログを開かずに、時間切れの提出に任せる（ViewModel の1行と単体テスト）。「2秒」は測った境界から決めた値ではないので、採るときは、押してから自動提出までの時間を変えて iOS 26 系で確かめる。今回の範囲（原因の修正を1つだけ入れる）の外なので、入れていない。
- **ダイアログと画面遷移を変えたら、iOS 26 系でも確かめる。** iOS 27.0 の参照端末では、この不具合は出ない。`app-test` の UI テストは、プルリクエストでは動かない（main への push と手動実行だけ）。
- `isPresented` の `set` を捨てている箇所は、ほかにない（`set: { _ in` は0件）。
- **View の書き方が元に戻っても、単体テストでは見つからない。** `confirmationSurvivesDialogDismissal` が守るのは ViewModel の契約だけ。View の退行は iOS 26 系の UI テストでしか見つからず、それも毎回は落ちない（修正前は、提出25回のうち5回）。そのため、規約を DDD-P4 3.2 と CLAUDE.md に書いた。
- arm64 の macOS ランナーは、平日の深夜（日本時間）に取れないことがあった（15分で中止になる）。失敗したジョブだけを再実行すれば進む。

## 残作業

1. 上の「残っている危険」の対処（利用者の判断待ち）。
2. マージした後、main の `app-test` が成功することを確かめる。
3. 前回からの継続（手動・実機・GUI）: E2E-06-06 の証跡の目視、Accessibility Inspector、実機の VoiceOver（AC-07）、視差効果を減らす設定（E2E-06-09）、NFR-01 の実機計測、test-beta の全画面の手動確認。
4. IT-04-06（登録表の不一致で起動を拒否する）、IT-04-13（保存された次回の期限の値）、IT-04-20（リリース前）。
5. TST の、ほかの「自動(追加)・現在」のテスト（E2E-01・02・04 の UI テスト、FT-07-08・09 など）。

前回の残作業3（FT-08-20）は 2026-12-09 に、残作業5（202行）は今回対処した。

## コミットの状態

すべて未コミット（コミットは利用者が行う）。診断に使った一時ブランチ `diag/submit-stuck` は、リモートとローカルの両方から削除した。CI の実行記録は残っている（成果物は3〜7日で消える）。
