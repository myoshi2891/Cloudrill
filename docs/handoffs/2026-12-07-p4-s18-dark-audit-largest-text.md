# 2026-12-07 P4-S18 ダークの監査と最大文字サイズの証跡

## 今回の作業

前回の引き継ぎ（`2026-12-06-p4-s18-accessibility-audit.md`）の残作業のうち、この環境でできる2件を行った（利用者の選択）。Inspector（GUI）、実機 VoiceOver、NFR-01 は、実機と GUI の操作ができないため対象外とした。S18 と P4 はまだ未完了。

- 残作業5: ダークのコントラストを自動の監査に加えた（種類は contrast だけ。利用者の決定）。
- 残作業4の補助: E2E-06-06 で目視する、画面の下の方の要素の証跡を撮る UI テストを追加した。

## 変更

- `ExamPrepAppUITests/AccessibilityAuditUITests.swift`
  - `final` を外し、`class var appearance`・`auditTypes` を置いた。setUp で `XCUIDevice.shared.appearance` を起動前に設定し、tearDown で元の値へ戻す。ライトも明示して設定する。
  - サブクラス `AccessibilityAuditDarkUITests` を追加した（`.dark`・`.contrast`）。XCTest は継承したテストメソッドも実行するので、同じ5テストがダークでも走る。
  - ダークでは画面名の末尾に「(ダーク)」を付ける。先頭の SCR ID は変えないので、個別の除外2件はそのまま当たる（理由は配色に依存しない）。
  - contrast を数えない条件に、バーの縁に接した要素（隙間が 1pt 未満）を加えた（`BarLayout.coversOrTouches`。下の「失敗と対処」）。
- `ExamPrepAppUITests/UITestSupport.swift`: 監査のファイルから、`UITestReferenceDevice`（旧 `AuditReferenceDevice`）、`BarLayout`、`ScrollResult`、`scroll(to:in:)`、`waitForStableLayout(_:)` を移した（中身は同じ）。
- `ExamPrepAppUITests/LargestTextEvidenceUITests.swift`（新規。同期グループのため pbxproj は変更なし）
  - 起動引数 `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL` で起動する。目印がバーに隠れずに見えるまで送り、「E2E-06-06 <画面> <要素>」の名前でスクリーンショットを添付する。
  - 対象は TST 第3節の列挙と同じ（ホームの復習期限の枚数・「復習する」・商標表示、結果の「全問の解説」の見出し、解説の出典のリンク・「追加済み」）。テストは要素に届くことだけを確かめる。参照端末でだけ実行する。
- `packages/AppComposition/Sources/AppComposition/UITestingConfiguration.swift`（DEBUG のみ）: 未知の引数を拒否するため、`-UIPreferredContentSizeCategoryName` を受け付けるようにした。値は `UICTContentSizeCategory` で始まるものだけ。アプリは値を使わない（UIKit が引数ドメインから読む）。単体テストを1件追加し、不正な値2件を拒否の表に加えた。
- `packages/Presentation/Sources/ExamFeature/ExplanationView.swift`: 出典のリンクに `explanation-reference-<n>` を付けた（`doc-reference-<n>` と同じ形。見た目は変わらない）。

## 失敗と対処

数え方を変える前の UI テスト全件（32件）で、ダークの `testResultAndExplanationAudit` だけが失敗した。

- 指摘: SCR-015（ダーク）の先頭で、`explanation-result`「不正解」の contrast failed。位置は「上のバーから 0pt」。
- この1テストを3回続けて実行したところ、2回失敗した。失敗はどちらも同じ要素・同じ位置だった。成功した回では、同じ要素が 1pt 未満だけバーに重なっていて、「バーに隠れた要素」として数えられていなかった。どの回も、先頭でバーの項目「英語で読む」も指摘された。1回目の実行（成功）では、この項目はスクロールした位置でだけ指摘されていた。
- 画面の録画の該当時刻では、遷移は終わっていた。バッジの色は、配色の定義では #FFA8CC / 黒で、録画でもはっきり読めた（画素は測っていない）。解説は大きなタイトルのバーで、バーの枠の下端がバッジの上端と一致する。
- 判断: バーの縁の扱いで生じた誤検出とみなした。配色は直していない。
- 対処: contrast の判定にだけ 1pt の許容を加えた。スクロールの判定（`covers`）は変えていない。厳しくすると、上端に来た目印が届かない扱いになるためである。許容が 1pt なのは、記録の「0pt」が `Int()` の切り捨てだからである（実際の隙間は 0 以上 1 未満）。

## 検証

- 監査（ライト5・ダーク5）: 数え方の変更後に、2回続けて10件すべて成功した（時間切れのやり直しは0回）。
  - 数えなかった指摘は、どちらの回も同じだった。ライトは前回と同じで、除外2件とバーに隠れた要素7件（結果4・解説3）。ダークは除外2件と、バーに隠れた、または縁に接した要素8件（結果4・解説4）。縁に接したことで数えなかったのは、解説の「不正解」1件だけだった。
- 配色の確認: ダークのテスト1件の実行中に、Simulator の配色を3秒ごとに `simctl ui appearance` で記録した。テスト中は dark、終了後は light（実行前の値）だった。
- UI テスト全件（数え方の変更前）: 32件中31件成功（約1243秒）。失敗は上の1件。変更は `AuditFinding` の数え方だけで、ほかのテストは使わないため、全件は再実行していない。
- 証跡: 2テストとも成功した。添付6枚を Claude が一次確認した。どの要素も切れや重なりはなく、長い見出しとリンクは折り返していた。隣り合う要素が同じ画面に収まる場合は、同じ画面が撮られる（ホーム3枚、解説2枚）。解説の最下部の「誤りを報告」は、タブバーの下に一部が隠れている（リストの末尾。さらに送れば見える）。合否の判定は利用者の目視で行う。TST の結果欄は「未実施」のまま。
- スナップショット6テスト成功（出典のリンクの識別子による変化なし）。`swift test`: AppComposition 14件、Presentation 143件が成功。`swift build --package-path packages/AppComposition -c release` も成功。
- `git diff --check` 成功。`git grep -n -e 'import ContentKit' -e 'import Persistence' -- packages/Presentation` は0件。

## 実行方法

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild test -project ExamPrepApp.xcodeproj -scheme ExamPrepApp \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.0' \
  -resultBundlePath <出力先>.xcresult \
  -only-testing:ExamPrepAppUITests/AccessibilityAuditUITests \
  -only-testing:ExamPrepAppUITests/AccessibilityAuditDarkUITests \
  -only-testing:ExamPrepAppUITests/LargestTextEvidenceUITests
# 添付（証跡の画像・数えなかった指摘）を取り出す
xcrun xcresulttool export attachments --path <出力先>.xcresult --output-path <新しいディレクトリ>
```

## 残作業

1. E2E-06-06: 証跡の添付を利用者が見て、合否を決める。あわせて、最大の文字サイズで上記以外の画面も手動で確認する。
2. Accessibility Inspector で6画面を1回確認し、結果を PR に添付する。
3. 実機の VoiceOver で、模試の開始から提出まで操作する（AC-07、E2E-06-03・04）。
4. 視差効果を減らす設定の確認（E2E-06-09）。
5. 前回からの継続: NFR-01 の実機計測、test-beta の全画面の手動確認。リモート CI は 2026-12-05 の実行まで成功。dev は origin より先行しており、今回の変更は未 push。

## コミットの状態

すべて未コミット（コミットは利用者が行う）。変更は、UI テスト3ファイル（新規1）、AppComposition の2ファイル、ExplanationView、TST・DDD-P4・CLAUDE.md・この引き継ぎ。
