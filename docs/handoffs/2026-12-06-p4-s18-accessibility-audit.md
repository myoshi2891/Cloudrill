# 2026-12-06 P4-S18 アクセシビリティ監査

## 今回の作業

前回の引き継ぎ（`2026-12-01-p4-s18-snapshots.md`）の残作業1、主要6画面の監査を行った。利用者の判断で、TST E2E-06 の未決事項 No.2 を「UI テストで自動にする」と決めた。実行は参照端末だけで、CI では skip する。S18 と P4 はまだ未完了。

- `ExamPrepAppUITests/AccessibilityAuditUITests.swift`（新規。同期グループのため、pbxproj は変更なし）
  - SCR-001（空の状態と再開あり）・012・014・015・031（表面と裏面）・042 を `performAccessibilityAudit` で監査する。
  - 指摘は画面単位でまとめ、最後に1回で失敗させる。数えなかった指摘はテストの添付に残す。
  - 参照端末（`SIMULATOR_DEVICE_NAME == "iPhone 17"` かつ iOS 27.0）以外では `XCTSkipUnless` で skip する。
- `ExamPrepAppUITests/UITestSupport.swift`: `answerCurrent` が、タップ直後にラベルを読んで失敗することがあった（既存の不安定さ）。「選択済み」になるまで最大5秒待つように変えた。
- `DesignSystem`（`DomainPalette.swift`）に、`SchemeColor`、`StudyColors.accent`・`onAccent`・`secondaryText`、`studyTint()`・`studyForeground(_:)`・`studyOnAccentLabel()` を追加した。単体テスト `studyColorContrast`・`textOnAccentFillMeetsContrast` で、置かれる背景に対して 4.5:1 以上であることを保証する。
- 適用先
  - `AppRootView`（AppComposition に DesignSystem の製品の依存を追加）と、スナップショットの `SnapshotSupport` に `studyTint()` を適用した。
  - Home・ExamResult・Explanation のセクション見出しと、CardSession の `.secondary` の文字に `secondaryText` を適用した。
  - CardSession と Practice の `.borderedProminent` の文字に `studyOnAccentLabel()` を適用した。Practice は6画面の外だが、ダークでの悪化を避けるため変更した。
- スナップショット18枚を再記録した。変化したのは16枚で、ドキュメントと模試の解答の最大文字サイズは、最初の1画面に該当の部品がないため変わらなかった。

## 指摘の原因と対処

実測と単体テストで確かめた値だけを書く。

| 指摘 | 原因 | 対処 |
|---|---|---|
| ボタン・リンクの contrast（nearly passed） | iOS 27 の標準の青 #0088FF は、白に対して 3.52:1（スナップショットの画素で実測） | アクセントカラーをライト #005EC2（白に対して 6.21:1）、ダーク #4DA3FF（#1C1C1E に対して 6.48:1）に変更 |
| `.bordered` の評価ボタン（failed） | 上と同じ青を、薄い塗りの上に載せている | アクセントの変更で解消 |
| セクション見出しの contrast | #85858B / #F2F2F7 で 3.29:1（実測） | 補助の文字色をライト #6C6C70（#F2F2F7 に対して 4.69:1）、ダーク #A1A1A6 に変更 |
| `.secondary` の文字（カードの枚数、英文） | システムの補助色 | 同上 |
| ダークの「答えを見る」（監査の対象外。計算で確認） | 白い文字を #4DA3FF の上に載せると 2.63:1 | ダークでは黒（8.00:1）。無効のときはシステムの表示に任せる |

## 監査の範囲（利用者の判断。TST E2E-06 第3節と同じ）

- 種類は contrast・hitRegion・elementDetection・sufficientElementDescription・trait。dynamicType と textClipped は外した。
  - 外した理由は4つ。①模試の解答画面では、7回中2回だけ全要素（16件）が「partially unsupported」になった。これらは最大文字サイズのスナップショットでは正しく拡大されている。②結果と解説では、要素を特定できない指摘が毎回出た。③毎回指摘された要素は、画面の下半分にあった。文字を大きくする間に画面外へ動くことと整合する。④同じ監査の中で contrast も誤判定させた。contrast を先に単独で監査すると、画面中央の誤検出は消えた。
  - Dynamic Type は、E2E-06-06（スナップショットと手動）で担保する。手動で見る要素は TST に列挙した。
- 位置は、先頭と、構成部品ごとの目印が隠れずに見える位置。結果は問題1（解答済み）と問題2（未解答）まで。
  - 長い List を全行送ると、監査が時間切れ（-56）になった。30ページ送っても末尾に届かなかった。
- バーに一部でも隠れた内容の要素では、contrast を数えない。バーの項目自身はバーのスナップショットで見分けて、通常どおり数える。
- 個別の除外は2件だけ。
  - SCR-012 の `session-previous` の contrast。無効のときだけ除外する（WCAG 1.4.3 の対象外）。
  - SCR-015 の `explanation-language` の contrast。ナビゲーションバーの項目で、スクロールした位置だけで指摘される。
- 時間切れ（-56）は、1回だけやり直す。
- 「不正解」バッジの contrast failed は、スナップショットの画素で #9D2457 / 白 = 7.44:1 だった。最終の構成では、バーに隠れた位置でだけ出る。

最終の実行（2回目）で数えなかった指摘は、除外2件と、バーに隠れた要素7件（結果4件、解説3件）。

## 実行方法

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild test -project ExamPrepApp.xcodeproj -scheme ExamPrepApp \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.0' \
  -only-testing:ExamPrepAppUITests/AccessibilityAuditUITests
# 数えなかった指摘は、結果バンドルの添付「<画面> 数えなかった指摘」にある
```

## 今回の検証

- 監査: 2回続けて5テストとも成功（指摘0件。各回150〜165秒）。その前の1回は、最初の監査が時間切れになった。そこで、時間切れのときにやり直す処理を加えた。
- スナップショット: 再記録のあと、2回続けて6テストが成功した。ライト・ダークの home・cardSession・explanation を目視で確認した。
- macOS: `swift test --package-path packages/Presentation` は全件成功した（新しい2件を含む。`@Test` の数は HEAD の161から163）。`swift test --package-path packages/AppComposition` は13件成功した。`swift build --package-path packages/AppComposition -c release` も成功した。
- `git grep -n -e 'import ContentKit' -e 'import Persistence' -- packages/Presentation`: 0件。`git diff --check`: 成功。
- UI テスト全件（`-only-testing:ExamPrepAppUITests`、iPhone 17 / iOS 27.0）: 25件すべて成功（約962秒）。内訳は既存20件と監査5件。前回からの残課題「`testLaunchToExamPickerPerformance` 追加後の全件再実行」も解消した。

## 残作業

1. Accessibility Inspector で6画面を1回確認し、結果を PR に添付する（自動の監査とは別の記録として残す）。
2. 実機の VoiceOver で、模試の開始から提出まで操作する（AC-07、E2E-06-03・04）。
3. 視差効果を減らす設定の確認（E2E-06-09）。
4. E2E-06-06 の手動の確認で、TST 第3節に列挙した、画面の下の方の要素を見る。
5. ダークのコントラストは監査していない（単体テストと目視だけ）。
6. 前回からの継続: NFR-01 の実機計測、test-beta の全画面の手動確認、リモート CI。

## コミットの状態

- 利用者のコミット（aa3c0b7・4c77e67・91a0e6c）に、製品コード・単体テスト・監査テストの途中版が入っている。
- 次は未コミット。
  - 監査テストの最終版（`AccessibilityAuditUITests.swift`）
  - 再記録したスナップショット16枚
  - TST・DDD-P4・CLAUDE.md・この引き継ぎ
