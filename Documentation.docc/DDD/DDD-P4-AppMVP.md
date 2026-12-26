# Cloudrill 詳細設計書 P4: アプリ MVP

| 項目 | 内容 |
|---|---|
| 文書バージョン | 0.1(初版ドラフト) |
| 作成日 | 2026-10-21 |
| 上位文書 | [詳細設計書(索引・共通設計)](../DDD.md) |
| 対象 | `ExamPrepApp`(アプリ本体)、`packages/Presentation`、`ExamPrepAppUITests` |
| ステータス | 未完了。S17（受け入れ基準の UI テスト）まで実装済み。S18 はスナップショットテスト（6画面×3条件）と、6画面の自動のアクセシビリティ監査（指摘0件）まで実装済み。Accessibility Inspector での確認・実機 VoiceOver（AC-07）・視差効果を減らす設定の確認は未実施。NFR-01 の実機計測も未実施（2026-12-06 時点。旧記載「S09まで」は 2026-10 時点の履歴） |

---

## 目次

1. [目的とスコープ](#1-目的とスコープ)
2. [前提](#2-前提)
3. [設計](#3-設計)
4. [ステップ](#4-ステップ)
5. [フェーズの完了条件](#5-フェーズの完了条件)
6. [申し送り](#6-申し送り)

---

## 1. 目的とスコープ

P1〜P3 の部品を組み合わせて、MVP(RDD 12 章)の画面を作る。画面の振る舞いは ViewModel のテストで、画面の流れは UI テストで先に Red を作る([DDD 7.5](../DDD.md#75-tdd-を適用しにくい対象))。

| 区分 | 内容 |
|---|---|
| スコープ内 | アプリの骨格(Composition root、試験の選択、画面遷移)、デザインシステム、MVP の画面(BDD 4.2 の SCR-001・002・010〜015・020〜022・030〜032・040〜044・050・090・091)、UI テスト |
| スコープ外 | 差分配信と誤り報告の送信(P5。本フェーズでは送信キューまで作る)、v1.1 以降の機能(P6) |

---

## 2. 前提

### 着手時点の確認（2026-10-28）

- P2・P3 の実装とローカル検証は完了。今回も Data 116テスト、Domain 148テストが成功した。リモート CI は未確認。
- 利用者の指定により `dev` ブランチのまま進め、コミットは利用者が行う。以下の機能ブランチ作成は今回には適用しない。
- TBD-10 は本書の既定案（ホーム上部の試験名からシート表示）を採用する。今回実装したのは選択状態と ViewModel で、シートを含む View は未実装。
- `swift-markdown` と `swift-snapshot-testing` は採用確認済みだが、依存には未追加。S12・S18 でそれぞれ導入する。
- `ExamPrepApp` は初期画面のまま。Xcode プロジェクトへの依存追加・設定変更は、リポジトリの規約に従い GUI で行う必要がある。
- `content/catalog.yaml` の `gcp-pca` は `comingSoon`。開発用の同梱パック生成とアプリへのコピー、本番の公開判定は未実施。

### 初回の成果物と検証範囲

| ステップ | 実装済み | 残作業 |
|---|---|---|
| S01 | Presentation パッケージ、プロトコル型の `AppDependencies`、SwiftUI Environment の注入口、`presentation-test.yml` | アプリ側 `AppEnvironment`、起動引数、レンダラー登録表との整合、同梱パック、Xcode 設定・依存の接続、アプリ/UIテスト・`app-test.yml` |
| S02 | `ActiveExamContext`、起動時選択の純粋関数、`ExamPickerViewModel` | `RootView`・選択シート・`MainTabView.id(examID)` への接続 |
| S03 | `AppRouter`、全15種類の Route のタブ対応、タブ別 path、提出後の経路置換、試験切り替え時のリセット | 各画面の `NavigationStack` への接続 |

Presentation の14テスト（パラメータ化されたケースを含む）が成功。前回選択の復元、1試験の自動選択、複数試験の選択要求、読み込み不可・全試験不可、設定保持、中断スナップショットの保存、保存失敗時の状態維持、切り替え連打、近日公開・公開終了・商標表示、画面遷移を検証した。最初のルーターテストでは未実装型によるコンパイル失敗を確認してから実装した（assertion Red ではない）。

`ActiveExamContext` は `ContentBootstrapper` の `available` と `failures.keys`、カタログ、リポジトリ、時計、ルーターを受け取る。Presentation は Data に依存しない。切り替え先の設定取得・旧試験の中断保存・選択設定の保存が成功してから表示状態と経路を更新する。選択設定の保存だけが失敗した場合、旧試験は中断保存済みのまま選択され続ける。再開処理はアプリ接続時に行う。

```sh
env DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test --package-path packages/Presentation
env DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test --package-path packages/Data
env DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test --package-path packages/Domain
```

初回時点ではアプリ側 Composition root・開発用パック・Xcode接続を後続作業としていた。以下に継続実装の結果を記録する。P4全体の完了を示すものではない。

### 継続実装: 起動処理と同梱パック（2026-10-28）

- `packages/AppComposition` にアプリ専用の `AppEnvironment` と `AppRootView` を追加した。アプリ本体から呼び出す Composition root をパッケージ化することで、Xcode の接続前にも実リポジトリとコンテンツを使って検証できる。Presentation → Data の依存は禁止したまま。
- `AppEnvironment.live` は `SystemTimeSource` と実ストアを使い、呼び出し元が解決した App Group 保存先を受け取る。開発用の印が付いたパックは拒否する。CloudKit は未接続。
- DEBUG専用の `development` はシステム時計と開発用ディスクストアを使う。`uiTesting` は固定・進行可能な時計、固定seed、インメモリまたは指定ディレクトリのストアを使用する。`-content-fixture` は1.0.0を選ぶ。`-store-path` はストアファイルではなく保存先ディレクトリ。矛盾した引数・不正な日時・パス・未知の引数は起動エラーになる。起動処理はローカル読み込みだけでネットワークアクセスはない。
- `QuestionRendererRegistry` はsingle/multipleの選択肢を正誤なしで表示する。採点登録表と描画登録表が一致しない場合は起動を拒否する。選択数制約・セッション保存・デザインシステムとの統合はS07で追加する。
- `scripts/bundle_packs.sh --development` は既存のビルド・署名処理を再利用し、`ExamPrepApp/Resources/Packs` にカタログ、署名付き2試験（Alphaの2版を含む）、テスト公開鍵、開発用の印を生成する。52ファイルの再生成一致と既存出力の保護を確認した。本番カタログの `comingSoon` は変更していない。
- `AppRootView` は起動中・致命的エラー・試験選択・試験概要を表示し、ホーム上部の試験名から選択シートを開く。画面文言はString Catalog。模試開始などのMVP学習画面・5タブの接続は未実装。
- AppCompositionの7テスト（引数検証9ケースを含む）とReleaseビルドを検証するCIを `app-test.yml` に追加した。実パックの署名、選択のディスク復元、固定時計とシステム時計、実保存、開発パックの本番起動拒否を検証する。これはSimulator上のUIテストではない。
- ローカルでは上記7テスト、Presentationの14テスト、Releaseビルド、AppCompositionのiOS 18 Simulator向けクロスビルドが成功した。パッケージのクロスビルドは `swift build --build-system native --sdk <iPhoneSimulator.sdk> --triple arm64-apple-ios18.0-simulator` で確認した。アプリ本体の `xcodebuild` とSimulatorでの画面操作は接続後に検証する。

利用者の明示承認を受けてXcode接続パッチを適用した。AppCompositionのローカル参照、iOS 18 / Swift 6 / iPhone・iPadへの設定、`Resources/Packs` のフォルダコピー、ContentViewからの起動画面呼び出しを接続済み。アプリ全体のSimulator向けビルドと、生成された.app内のカタログ・パック階層を確認した。App Group・本番識別子・本番パックは未完了。

`ExamPrepAppUITests`を追加し、共有Schemeから試験選択と切り替え、単一試験の自動選択、不正な起動引数のエラー表示を検証する。UI検証で翻訳キーが表示される不具合を確認し、AppCompositionの`defaultLocalization`を`ja`に修正した。CIのアプリビルドはPRでも実行し、UIテストはmainへのpush・手動実行で実行する。

### 継続実装: P4-S04 デザインシステム（2026-10-28）

- 本番 App Group ID は利用者確認により未定のまま保留する。Debug の開発用保存先で P4 を継続できる。本番 plist・entitlement・コンテナの対応、本番識別子・本番パック、リモート CI の確認は残作業。
- `packages/Presentation/Sources/DesignSystem` に `DomainPalette`、`ChoiceRow`、`DomainBadge`、`CaseBadge`、`ResultBadge`、`TimerLabel`、`MistakeTagChip`、`ReferenceLink` を追加した。`MarkdownView` は引き続き S12 で実装する。
- ドメイン色は試験定義の並び順から割り当てる。6色を循環させ、周回ごとに記号を変更する。バッジの背景はライトで白・ダークで黒に固定し、全6色の文字コントラスト比が両モードで4.5以上であることを独立した相対輝度計算で検証した。正誤は色・アイコン・文言で表示する。
- 選択肢は最小44ptのタップ領域、Dynamic Type、アクセシビリティサイズでの縦並び、選択状態と本文を含む VoiceOver ラベルを備える。既存の `QuestionRendererRegistry` を `ChoiceRow` に接続した。解答中の正誤表示は追加しない。
- タイマーの表示は秒単位、アクセシビリティラベルは分単位（残り1〜59秒は「残り 1 分未満」）。DesignSystem の翻訳は SwiftPM でも利用できる日本語 `.strings` リソースに置く。全共通部品を含むライト・ダーク・最大文字サイズの Preview を追加した。Preview の目視・VoiceOver の実機確認は未実施。
- テストを先行追加し、型が未実装のコンパイル失敗を確認した。実装後に検出した誤答タグの翻訳キー表示を修正し、Presentation 全20テスト（DesignSystem 6、既存14）と AppComposition 全7テストが成功した。アプリ全体の Debug・iOS Simulator 向けビルド（署名なし）も成功した。次の実装ステップは S05 のホーム。

### 継続実装: P4-S05 ホーム（2026-10-29）

- `HomeViewModel`・`HomeView` を追加し、起動後の概要画面を SCR-001 に置き換えた。上部の `shortName` から試験選択シートを開く。今日の学習、弱点、期限到来のカード数、進行中の模試の再開を表示する。準備度・カウントダウンは P6 のまま。
- `AccuracySummary` を AppCore に置き、選択中の試験の全解答履歴を解答時点のドメイン・サブ項目で集計する。未解答は `nil`（0%と区別）、弱点は解答のあるドメインの最低正答率、同率は試験定義順。P4-S14 から共有できる。
- 復習期限は注入した時計の `now` 以下の学習済みカードとする（新規・未来期限を除外、上限による切り詰めなし）。カード機能が無効なら取得・表示しない。今日の学習は練習条件の未指定ルート、弱点は対象ドメインの練習条件、復習はカードタブ、再開は保存済み受験 ID のルートへ遷移する。
- 5タブとタブ別 NavigationStack を接続し、試験切り替え時は `.id(examID)` でホーム状態を作り直す。後続ステップの学習画面は「準備中」の接続点であり、練習・模試・カード学習自体はまだ利用できない。
- 表示時・フォアグラウンド復帰・引っ張って更新で再取得する。取得失敗を未学習状態として表示せず、再試行を提供する。再取得失敗時は直前の成功データを保持する。
- HomeViewModelTests を先行追加し、未実装型によるコンパイル失敗を確認してから実装した。Presentation 全28テスト（HomeViewModel 8、既存20）、AppComposition 全7テスト、iOS Simulator のアプリビルドとUIテスト5件が成功。ホーム空状態のスクリーンショットも目視確認し、試験名の重複を解消した。最終調整後にホーム表示・遷移および切り替え時の経路リセットのUIテストも個別に再実行して成功した。ダークモード・最大文字サイズ・実機 VoiceOver の確認は S18 に残る。リモートCIは未確認。

### 継続実装: P4-S06 試験トップと模試開始（2026-10-29）

- `ExamTopViewModel`・`ExamTopView` は complete の模試を ID 順に表示し、試験定義の `setCount` の範囲外を除外する。draft を含める指定は DEBUG のみ有効（通常の一覧では非表示）。`ExamStartViewModel`・`ExamStartView` は定義由来の問題数・時間と対象ケース名、時間経過の注意を表示する。ケース機能が無効ならケース本文を取得しない。
- 開始時に同じ試験の進行中受験を確認し、存在すれば再開／確認付き破棄を提示する。設定のシャッフル指定・注入 seed から `ExamOrderBuilder` で順序を決定し、注入時計で開始したスナップショットを保存する。保存とパック固定が成功してから `.examSession` に遷移する。await 中の連打は拒否する。
- `DomainInterfaces.PackPinning` を追加し、`PackStore` を適合させ、AppDependencies に注入した。Presentation は Data に依存しない。pin 失敗時は保存済み受験を保持し、再開時に同じ版の固定を再試行する。破棄は abandon 成功後に unpin する。解除だけ失敗した場合は画面内で解除を再試行でき、再読み込みでも操作を保持する。
- 試験タブの一覧・開始確認を Composition root に接続した。解答先は S07 の接続点のままであり、開始しても解答はまだできない。次の実装対象は **P4-S07 解答画面**。本番 App Group・識別子・パックとリモート CI は引き続き未完了。
- 先行テストで未実装型によるコンパイル失敗を確認した。解除失敗後の再読み込みで操作が失われるケースは assertion の失敗を確認して修正した。Presentation 全40テスト（S06 8件）、AppComposition 全8テスト（実ストアとパック固定・解除の統合検証を含む）、Data の関連15テストが成功。AppComposition の Release ビルドも成功。iOS Simulator のアプリビルドと UI テスト全6件が成功し、Beta の開始確認（40問・90分、ケース欄なし）から開始後のホーム再開表示まで検証した。開始確認画面のスクリーンショットも目視確認した。

### 継続実装: P4-S07 模試の解答（2026-10-29）

- `ExamSessionController` が読み込み・即時保存・時計・中断復元・自動提出を担当し、`ExamSessionViewModel` は正解と解説を含まない表示用の値へ変換する。開始時に全問題を1回で読み、保存済みの `QuestionOrder` で問題と選択肢を表示する。単一／複数選択、選択数の上限、解除、見直しフラグ、前後移動、ケースの要約シートを接続した。
- `DomainInterfaces.ExamContentResolving` と `ContentKit.ExamContentResolver` を追加し、受験に記録した版を同梱／インストール済みパックから解決する。最新版へ置き換えず、試験・版・ベンダー・索引の整合を確認する。Presentation → Data の依存は追加していない。
- 解答は `record` の原子的保存を確認した時点で表示へ反映し、続いて `save(snapshot:)` を呼ぶ。後者だけ失敗しても保存済み解答と画面を一致させる。移動・フラグは保存成功後に反映する。await中の重複操作を拒否し、保存待ち中のバックグラウンド移行は完了後に処理する。
- タイマーは期限から残り秒を計算し、10分・5分を越えたときに警告と触覚フィードバックを要求する。バックグラウンド中も時間が進み、再開時の時間切れも採点・`finalize`・`unpin`・結果経路への置換を行う。解除だけ失敗した場合は提出を重複させず再試行する。結果先には保存済みの提出理由・正答数を表示する最小の確認画面を接続した。
- 先行テストで未実装型によるコンパイル失敗を確認した。Presentation 全55テストが成功（保存待ち中の重複操作とバックグラウンド移行も検証）。AppComposition 全9テスト（実ディスクでの選択・フラグ・位置の復元と時間切れ提出を含む）、Data 既存120テストと新規の固定版解決2テストが成功。AppComposition の Release ビルドも成功。UI検証ではタイマーの再描画ループを発見し、安定した開始時刻と秒単位のtask IDに修正した。選択肢がボタンとして認識されない問題も共通部品のアクセシビリティ属性で修正した。Simulator UIテストは既存5件と、修正後の解答・強制終了復元・期限超過提出2件が成功（計7件）。選択済みの解答画面と期限超過の提出画面はスクリーンショットでも目視確認した。
- 次は **P4-S08 見直し一覧と手動提出**。S09の詳細な結果・解説、自動カード化、本番 App Group・識別子・パック、リモートCI、実機 VoiceOver の確認は未完了。

### 継続実装: P4-S08 見直しと提出（2026-10-30）

- `ExamReviewViewModel`・`ExamReviewView` を追加し、未解答・見直しフラグの件数と全問題の状態を表示する。問題番号から `closeReview` → 指定問題へ移動し、保存に成功してから解答画面に戻る。提出には件数を示す確認ダイアログを挟み、キャンセルも可能。
- `ExamSessionStore` が受験IDごとに同じ解答ViewModelを共有し、解答と見直しを往復しても問題本文を再取得しない。画面間のpush/popでは中断せず、タブ移動・バックグラウンドでは中断する。見直し中に復帰すると `.reviewing` を復元し、見直し・提出確認中の期限超過は自動提出を優先する。
- `ExamSubmission` に採点・`finalize`・カード追加・`unpin` を集約し、時間切れと手動提出で共用した。カード機能と `autoCardFromMistakes` が有効な場合、選択して誤答した問題だけをカード化する（未解答は含めない）。部分的な失敗後はインスタンス内の進捗を使って未完了処理を再試行し、提出・追加済みカードを重複処理しない。永続的な提出後処理キューは追加していない。
- 先行テストで未実装APIによるコンパイル失敗を確認した。Presentation 全66テスト（S08の11件を含む）、AppComposition 全10テスト、Releaseビルドが成功。実ストアでの手動提出・カード保存・パック固定解除と、再起動後の結果・カードの存在も検証した。Simulatorの既存7件と、確認ボタンのテスト対象指定を修正後に再実行した見直し・手動提出1件が成功（計8件）。見直し一覧・手動提出後の画面をスクリーンショットでも目視確認した。
- 追補（S09 後のレビュー対応）: 提出時の `unpin` は `retain` に置き換えた。結果・解説で受験時の版を開けるよう、試験ごとに直近 20 件の受験は固定を残す（DDD-P2 3.4）。
- S07とS08の実装は利用者が `dev` へコミット済みで、PR #12 でレビュー中。追加された解答履歴の修正を含む HEAD `fc5ede0` でも、受験リポジトリ8件、AppComposition全10件、強制終了復元・期限超過提出と見直し・手動提出のUIテスト2件が成功した。次は **P4-S09 結果と解説**。エージェントによるコミットは行っていない。

### 継続実装: P4-S09 結果と解説（2026-10-30）

- `ExamResultViewModel`・`ExamResultView` で提出確認画面を置き換えた。総合正答数と正答率、所要時間、試験定義順のドメイン名と集計、出題されたケース名と集計、全問の解説へのリンクを表示する。出題なしは0%と区別し、ケース機能が無効なら集計欄を出さない。時間切れ後の遅い再起動でも所要時間は保存済みタイマーの試験時間を超えない。
- `SubmittedExamContent` は提出済み履歴から受験時の `packVersion` を解決し、保存済み `QuestionOrder` を検証して問題・選択肢の順を復元する。現在の版に置き換えない。総合成績は保存済み解答から再採点し、提出時の正答数との一致も確認する。版の欠落・出題順の破損・成績不一致は再読み込み可能なエラー表示にする。
- `ExplanationViewModel`・`ExplanationView` は全選択肢の正誤・選択状態・理由、誤答タグ、出典を表示する。日英切り替えは英訳がなければ日本語へフォールバックする。`ReferenceLink` は CC BY 4.0 / Apache 2.0 を表示し、link-only はリンクだけを表示する。
- カード機能が有効なら手動追加でき、既存の `Q:<questionID>` を読み込んで「追加済み」を表示する。追加失敗は再試行可能で、連打を拒否する。関連資料があり docs 機能が有効な場合だけ `.doc(subObjective:)` へ進む。資料本文はS12の接続点のまま。誤り報告は問題ID・revision・試験ID・パック版を持つシートまで接続し、フォームと永続キューはS15で実装する。
- 先行テストの未実装APIによるコンパイル失敗を確認してから実装した。Presentation 全81テスト（DesignSystem 7、その他74）が成功。AppCompositionの実ストアテストは提出後の再起動から結果・解説・自動追加済みカードの復元まで拡張した。Simulatorの結果は [S09引き継ぎ](../../docs/handoffs/2026-10-30-p4-s09-results-explanations.md) に記録する。
- 利用者の指示によりS09で区切り、次は **P4-S10 練習モード**。`dev` の未コミット変更として残し、コミットは利用者が行う。本番App Group・本番パック・リモートCIは今回の対象外。

### 設計時の前提（未完了項目を含む）

- P2 と P3 が完了している。
- 外部依存 `swift-snapshot-testing` と `swift-markdown` の採否を確認済みである([DDD 8 章](../DDD.md#8-外部依存の候補))。
- TBD-10(試験の切り替え UI の位置)を決めてある。本書では「ホームのナビゲーションバーの試験名をタップしてシートで選ぶ」方式を前提にする。
- ブランチは、機能ごとに `feat/p4-<機能>` を作る。

---

### 継続実装: P4-S10 練習モード（2026-10-30）

- `PracticeFeature` の `PracticeViewModel`・`PracticeView` を追加し、ホームの今日の学習・弱点と試験トップから接続した。ドメイン・サブ項目・ケースは試験定義由来、ケース機能無効なら非表示。難易度・誤答／未解答／フラグ・5／10／20／すべてを指定できる。
- `QuestionSelector` に履歴と条件を渡し、選択した本文の全件取得・出題記録の保存後に開始する。該当なしと取得・保存失敗を区別する。本文は開始時に保持し、後から別の版に差し替えない。
- 解答は共有の `QuestionRendererRegistry`、解説は練習用の入口を追加した `ExplanationViewModel`・`ExplanationView` を使う。必要な選択数を満たして「解答する」を押すと、`.practice` の解答履歴保存成功後に正誤・全選択肢の解説を表示する。カード手動追加・日英切り替え・関連資料・版付き報告も共有する。
- フラグの保存、保存失敗の再試行、保存中の二重操作防止、全問終了時の総合・ドメイン別集計を実装した。練習の段階は一つの ViewModel の値型 `state` で管理し、`.practiceSetup` の画面内で切り替える。予約済みの `.practiceSession` / `.practiceResult` ルートは使っていない。アプリ終了からの練習位置の復元は対象外だが、確定した履歴は永続化する。
- Presentation 91テスト、AppComposition 11テスト、Releaseビルド、Simulator UIテスト3件が成功した。
- 次は **P4-S11 フラッシュカード**。検証結果と既存境界は `docs/handoffs/2026-10-30-p4-s10-practice.md` を参照。

### 継続実装: P4-S11 フラッシュカード（2026-10-31）

- `FlashcardFeature` を追加し、カードタブに `DeckListViewModel`・`DeckListView`（SCR-030）、`.cardSession(DeckID)` に `CardSessionViewModel`・`CardSessionView`（SCR-031/032）を接続した。`features.flashcards` が無効なら読み込まず「この試験にはカードがありません」を表示する。
- デッキは すべて → 試験定義順のドメイン・サブ項目 → 間違えた問題（`Q:` カード）。カードのないデッキは出さない。`Q:` カードの分類は問題索引から引き、索引にない問題のカードは除外する。`DeckID` は `all`・`domain:<n>`・`sub:<id>`・`mistakes` で符号化する。予約済みの `.deck` ルートは使っていない。
- 内部の `CardLibrary` がデッキ一覧と学習で同じキューを作る。復習は状態あり・`.new` 以外、新規は状態なしのコンテンツカード → `.new` の `Q:` カードの順で `DailyQueueBuilder` に渡す。上限は `ExamPreference` の値から、注入 Calendar での今日の試験全体の実績（`reviewCount`）を差し引く。
- 学習は表 → 「答えを見る」→ 4評価。各ボタンに `FSRSScheduler.review` から求めた次の間隔（分・時間・日・か月・年）を出す。`apply` の保存成功後にだけ次へ進め、失敗時は位置を保ち同じ結果（時刻を含む）で再試行する。保存中の連打は拒否する。`Q:` カードは表に問題文、裏に正解の選択肢と理由を出す。日英は英語があれば併記する（FR-CARD-06）。完了画面に学習枚数と評価別の枚数を出す。
- 同じセッション内では、Again などで今日中に期限が来るカードを再出題しない（デッキ一覧の今日の枚数に残り、次のセッションで出る）。
- Presentation 104テスト（DesignSystem 7、AppCoreTests 97、S11 13件）、AppComposition 12テスト（実ストアの評価・再起動後の状態と今日の枚数）、Releaseビルド、Simulator UIテスト（S11 1件・既存2件）が成功した。
- 次は **P4-S12 関連ドキュメント**。引き継ぎは `docs/handoffs/2026-10-31-p4-s11-flashcards.md`。

### 継続実装: P4-S12 ドキュメント（2026-10-31）

- 利用者の承認により `swift-markdown` 0.9.0（swift-cmark 0.9.0 を含む）を Presentation に追加した（DDD 8 章）。パースだけに使い、描画は自前の SwiftUI。
- `DesignSystem` に `MarkdownDocument`（中間表現）と `MarkdownView` を追加。見出し・段落・箇条書き・引用・表・コード・画像・区切り線に変換し、インラインは Markdown 文字列のまま `AttributedString` で描画する。HTML と未対応ブロックは段落の文字列にする。`format()` は祖先の記号（引用の `> `）も出力するため、親から切り離して整形する。
- 画像はパックのルートからの相対パスに解決する（`packAssetPath`）。スキーム付き・絶対パス・`..`（パーセントエンコードを含む）・空の区切りは表示しない。パック形式に assets がないため、利用者の決定により画像は代替テキストの表示までとし、同梱は後続で扱う。
- `LearnFeature` を追加。`LearnModuleRegistry.standard` は docs → `.docsIndex`、caseStudies → `.caseList`（本文は S13）だけを登録する（ツリーとドリルは P6）。`DocsIndexViewModel` は試験定義の順にサブ項目を並べ、ドキュメントのないものは「準備中」で選べない。`DocViewModel` は本文を読み込み、出典を `ReferenceLink`（CC BY 4.0／Apache 2.0 の表示）で出す。索引にないサブ項目は notFound、読込失敗は再試行できる。
- 学ぶタブと `.docsIndex`・`.doc` を Composition root に接続し、解説画面の「関連ドキュメント」から本文まで遷移できるようになった。
- Presentation 117テスト（DesignSystem 13、AppCoreTests 104。S12 は 13件）、AppComposition 13テスト（同梱パックの本文変換）、Releaseビルド、Simulator UIテスト（S12 1件、関連ドキュメントの遷移先を確認する既存1件を強化）が成功した。目次・本文のスクリーンショットを目視確認した。
- 次は **P4-S13 ケーススタディの要約**。引き継ぎは `docs/handoffs/2026-10-31-p4-s12-docs.md`。

### 継続実装: P4-S13 ケーススタディの要約（2026-10-31）

- `LearnFeature` に `CaseListViewModel`（SCR-043）と `CaseDetailViewModel`（SCR-044）、`CaseListView`・`CaseDetailView` を追加。一覧は試験定義の `caseStudies` の順に並べ、定義にないケースは出さない。詳細は定義にない ID と無効な試験では読み込まずに notFound、読込失敗は一覧・詳細とも再試行できる。
- 「このケースの問題を解く」は `.practiceSetup(.caseStudy(id))` を開き、試験タブの練習条件設定（S10 のプリセット処理）へ移る。
- 要約・ビジネス要件・技術要件・既存環境・公式リンク（LG-03）の表示を `DesignSystem` の `CaseStudySections` に移し、解答中の `CaseSheetView` と共有した。対応する文字列も DesignSystem へ移した。
- Composition root の `.caseList`・`.caseDetail` を接続した。要件マッピング（FR-CASE-02）は P6-S06。
- Presentation 123テスト（DesignSystem 13、AppCoreTests 110。S13 は 6件）、AppComposition 13テスト、Releaseビルド、Simulator UIテスト（S13 1件と S12 のドキュメント1件）が成功した。一覧・詳細のスクリーンショットを目視確認した。
- 次は **P4-S14 基本の分析**。引き継ぎは `docs/handoffs/2026-10-31-p4-s13-cases.md`。

### 継続実装: P4-S14 基本の分析（2026-10-31）

- Presentation に `AnalyticsFeature` を追加（Swift Charts は OS 同梱で外部依存は増えない）。`AnalyticsViewModel` は選択中の試験の `outcomes(examID:)` だけを読み、`AccuracySummary` で集計する。ドメインは試験定義の順で全件、サブ項目は定義の順で解答のあるものだけを出す。
- 正答率は四捨五入の整数 %。解答0件は `ScoreTally.ratio` が nil なので「—」とし、全問不正解の「0%」と区別する。読み込み中の再要求は完了後に再実行し（`HomeViewModel` と同じ）、失敗時は前回の集計を保って再試行できる。
- `AnalyticsView`（SCR-050）は解答のあるドメインの横棒グラフ（ドメイン配色）と、ドメインごとの「ドメイン全体」・サブ項目の行を出す。タブ表示・引き下げ・フォアグラウンド復帰で再集計する。Composition root の分析タブに接続した。SCR-051（`.analyticsDomain`）と合格準備度（FR-ANLY-02）は範囲外。
- Presentation 130テスト（DesignSystem 13、AppCoreTests 117。S14 は 7件）、AppComposition 13テスト、Releaseビルド、Simulator UIテスト（S14 1件）が成功した。解答なしの画面のスクリーンショットを目視確認した。
- 次は **P4-S15 誤り報告のシートと送信キュー**。引き継ぎは `docs/handoffs/2026-10-31-p4-s14-analytics.md`。

### 継続実装: P4-S15 誤り報告のシートと送信キュー（2026-11-01）

- `DomainInterfaces/ReportQueue.swift` に `ReportReason`（BDD 7.2 の6種・同順）、`PendingReportEntry`（C-11 の文脈）、`ReportQueue`（enqueue／pending／remove／removeAll）、`ReportSending`（P5 の `ReportClient` が実装）を追加。
- キューは学習履歴と**別ストア**（`ReportQueue.store`、`ReportQueueSchemaV1`・`ReportQueueMigrationPlan`、CloudKit なし）。学習履歴を同期すると端末ごとに同じ報告を送り、自由記述も iCloud に複製されるため。これにより本節 Green の「SchemaV1/V2 に追加」案は採らず、学習履歴のスキーマは変更していない。`SwiftDataReportQueue` は `Storage` を共用する。
- Presentation に `SettingsFeature`（`ReportSheetViewModel`・`ReportSheetView`）を追加。`QuestionReportContext` は AppCore へ移し、`ReportMetadata`（アプリの版・BCP-47 ロケール）を追加。`AppDependencies` に `reports`・`reportSender`（P4 は nil）・`reportMetadata` を追加した。報告は先に保存し、送信の仕組みがなければ「受け付けました」、送信できなければ E-08、送信できればキューから外す。コメントは書記素単位で500文字、保存失敗は再試行でき、送信中の重複を拒否する。結果とエラーは画面下端に出す。
- 解説画面（模試の結果・練習の即時解説）の報告シートを差し替えた。
- テスト: Data 6件（`queuePersists` ほか）、Presentation 8件（DDD の Red 表5件＋送信済みの削除・保存失敗の再試行・重複拒否）。Domain・Data・Presentation（139）・AppComposition（13）、Releaseビルド、Simulator UIテスト（結果→解説→報告の送信）が成功した。
- 次は **P4-S16 設定**。全データ削除では `ReportQueue.removeAll(examID:)` も呼ぶ。引き継ぎは `docs/handoffs/2026-11-01-p4-s15-report.md`。

### 継続実装: P4-S16 設定（2026-11-01）

- `SettingsFeature` に `SettingsViewModel`・`SettingsView`（SCR-002）を追加。ホーム右上の歯車からシートで開く。
- 試験ごとの設定（1日の新規カード数・復習上限・誤答のカード化）は `ExamPreference` の検証付き初期化で作って保存し、失敗したら元の値に戻す。選択肢のシャッフルは保存の直前に `UserSettings` を読み直して `shuffleChoices` だけを変える。出題順は受験記録に固定されるので、反映されるのは次に開始する模試から。
- データの書き出しは全試験の `export(nil)` を `cloudrill-export-<yyyyMMdd>.json` に書き、`ShareLink` に渡す。削除は「<試験> の学習データを削除」と「すべて削除」の2つで（利用者の決定）、確認ダイアログで確定したときだけ `deleteAll` と `ReportQueue.removeAll` を同じ範囲で実行する。確定ボタンより先にダイアログを閉じる処理が走るため、削除の範囲は確定ボタンから明示的に渡す。
- `ActiveExamContext.didDeleteData(examID:)` は経路をリセットし、`ActiveExamState.dataRevision` を増やす。`MainTabView` の `.id` を試験 ID と `dataRevision` の組にして、保持中の ViewModel を作り直す。すべて削除した場合は起動時と同じ規則で試験を選び直す（試験が1つなら自動で選び、複数なら選択画面）。about には `ActiveExamContext.vendors` の商標表示、非公式であること、合格を保証しないこと（LG-04・LG-05）、アプリの版を出す。
- Presentation 137テスト（S16 は SettingsViewModel 8件と ActiveExamContext 3件）、AppComposition 13テスト、Releaseビルド、Simulator UIテスト（設定1件の追加と既存の報告1件）が成功した。スクリーンショットを目視確認した。
- 次は **P4-S17 UI テスト（受け入れ基準）**。引き継ぎは `docs/handoffs/2026-11-01-p4-s16-settings.md`。

### 継続実装: P4-S17 UI テスト（受け入れ基準）（2026-11-01）

- `ExamPrepAppUITests/UITestSupport.swift` に共通の起動引数・`reveal`・スクリーンショットと、Page Object の `ExamScreen`・`ReviewScreen` を置いた。`answerCurrent()` は「Nつ選択」を読んで、複数選択にも必要な数だけ解答する。
- `ExamFlowUITests`: `testCompleteExamAndSubmit`（test-alpha の55問に解答し、見直しから提出して結果画面へ）、`testAutoSubmitOnTimeout`（7201秒後に起動すると「制限時間を過ぎたため提出しました」と結果画面）、`testBetaExamHasNoCaseUI`、見直しからの手動提出（StartupTests から移動）。
- `ResumeUITests.testResumeAfterTermination`: 5問に解答して強制終了し、10分後に起動すると「問題 6 / 40」、「残り 80 分」、未解答35問・見直し1問、1問目の解答とフラグが復元される。製品側は解答画面のタイマーに `session-timer` を付けただけ。
- `OfflineUITests.testAllFeaturesOffline`（模試→練習→カード→ドキュメント）と `LaunchPerformanceTests.testLaunchPerformance`（`XCTApplicationLaunchMetric`。Simulator では記録のみ）。
- StartupTests の、上記と重なる3件を新しいファイルへ移し、共通部品を使うようにした。
- 完了条件の `xcodebuild test -scheme ExamPrepApp -only-testing:ExamPrepAppUITests` は 19件すべて成功した（iPhone 18 Pro Simulator、約11分）。Presentation 137テストと Release ビルドも成功した。
- 起動時間は Simulator（Debug・UI テスト用の設定）で平均 5.28 秒だった。NFR-01 の 2 秒を大きく上回るため、Release の実機で計測して要因を調べる必要がある（P4 の残課題）。
- 2026-11-01: 起動時間の調査用に AppComposition の OSLog 区間計測（ストア生成・パック起動・選択復元）と、試験選択が操作可能になるまでの UI 計測（`testLaunchToExamPickerPerformance`）を追加。上記の19件全件成功はこの追加前の結果で、追加したテストは単体で成功した（参考値）が、追加後の UI テスト全件は再実行していない。実機は接続不可で、Release 起動には本番 App Group・パックも必要なため NFR-01 は未判定。P4-S18 は未着手で、P4 は未完了。手順と残課題は `docs/handoffs/2026-11-01-p4-startup-profiling.md`。
- 引き継ぎは `docs/handoffs/2026-11-01-p4-s17-ui-tests.md`。

### 継続実装: P4-S18 アクセシビリティとスナップショット（2026-12-01）

- `swift-snapshot-testing`（1.19.7、`.upToNextMinor`）を Presentation のテストターゲット `SnapshotTests` だけに追加した（第2節の採用確認に基づく）。アプリ本体と pbxproj は変更していない。
- `ScreenSnapshotTests` で SCR-001・012・014・015・031・042 をライト・ダーク・最大の文字サイズ（`accessibility5`）の3条件で記録した（18枚、`Tests/SnapshotTests/__Snapshots__/`）。固定データは `SnapshotFixtures`（test-alpha の定義、固定日時・UUID・文言）で、AppCoreTests は変更していない。
- 参照端末は iPhone 17 / iOS 27.0 の Simulator。ほかの端末では `.enabled(if:)` でスキップし、macOS の `swift test`（CI）では `#if canImport(UIKit)` で空のターゲットになる。利用者の判断により CI には iOS ジョブを追加していない。
- 撮影用のウィンドウはシーンを持たず scenePhase が active にならないため、模試が中断扱いになり操作部品が無効で写った。`environment(\.scenePhase, .active)` を与えて解消した。あわせて、`.task` の副作用が終わった後の状態を撮るため `.wait` を入れている。製品コードは変更していない。
- 記録後に2回続けて実行し、18枚すべて一致した。Presentation の macOS テスト143件も成功した。
- 未実施: Accessibility Inspector の監査（警告0件）、実機 VoiceOver による模試の開始から提出まで（AC-07。端末は接続不可）、視差効果を減らす設定の確認（`withAnimation`・`.transition` は0件で、遷移はシステム標準）。完了条件の「手動テストの記録が PR にある」を満たしていないため、S18 と P4 は未完了。
- 引き継ぎは `docs/handoffs/2026-12-01-p4-s18-snapshots.md`。

### 継続実装: P4-S18 アクセシビリティ監査（2026-12-06）

- 検証手順2（監査）を、UI テスト `AccessibilityAuditUITests` で自動にした（TST E2E-06 の未決事項 No.2 を決定）。実行は参照端末（iPhone 17 / iOS 27.0 の Simulator）だけで、ほかの端末と CI では skip する。監査の種類・位置・除外は TST E2E-06 第3節に記載した。
- 指摘への対処として、DesignSystem に配色を追加した（`StudyColors.accent`・`onAccent`・`secondaryText`、`studyTint()`・`studyForeground(_:)`・`studyOnAccentLabel()`）。値は、4.5:1 以上を単体テストで保証する。
  - アクセントカラー: システム標準の青は、iOS 27 で #0088FF。白とのコントラスト比は 3.52:1 だった。これをライト #005EC2・ダーク #4DA3FF に変え、`AppRootView` とスナップショットに適用した。
  - セクション見出しと `.secondary` の文字: #85858B / #F2F2F7 は 3.29:1 だった。指摘された画面で、補助の文字色に変えた。
  - `.borderedProminent` の文字: ダークの明るい塗りの上では黒にする。無効のときは、システムの表示に任せる。
- 18枚のスナップショットを再記録した（16枚が変化）。2回続けて成功した。PracticeView（6画面の外）も、ダークでの悪化を避けるため、`studyOnAccentLabel()` を適用した。
- 監査は2回続けて0件だった。UI テストは全件（既存20件と監査5件の計25件）成功した（iPhone 17 / iOS 27.0）。Accessibility Inspector での確認（PR の記録用）、実機 VoiceOver、視差効果を減らす設定の確認は未実施。S18 と P4 は未完了。
- 引き継ぎは `docs/handoffs/2026-12-06-p4-s18-accessibility-audit.md`。

### 継続実装: P4-S18 ダークの監査と最大文字サイズの証跡（2026-12-07）

- ダークのコントラストを自動の監査に加えた。`AccessibilityAuditDarkUITests`（`AccessibilityAuditUITests` のサブクラス）が、同じ5テストをダークで contrast だけについて実行する。配色は `XCUIDevice.appearance` で起動前に設定し、テストの終わりに元へ戻す（ライトも明示して設定する）。製品の配色の修正は不要だった。
- 監査の数え方を1つ変えた。バーの縁に接した（隙間が 1pt 未満の）要素の contrast も数えない。ダークの解説の先頭で、大きなタイトルのバーに接した「不正解」が、1pt 未満の位置の差で数えられたり数えられなかったりしたため（3回中2回失敗。同じ位置でバーの項目も指摘された）。スクロールの判定（`BarLayout.covers`）は変えていない。詳細は TST E2E-06 第3節。
- E2E-06-06 の手動の確認の補助として、`LargestTextEvidenceUITests` を追加した。最大の文字サイズで、TST 第3節に列挙した画面の下の方の要素まで送り、スクリーンショットを添付する（合否は人が判断する）。このため、DEBUG の `UITestingConfiguration` が `-UIPreferredContentSizeCategoryName`（値は `UICTContentSizeCategory` で始まるものだけ）を受け付けるようにした。解説の出典のリンクに `explanation-reference-<n>` を付けた（見た目は変わらない）。
- 共通部品（参照端末の判定 `UITestReferenceDevice`、`BarLayout`、`scroll(to:in:)`、`waitForStableLayout(_:)`）は `UITestSupport.swift` へ移した。
- 検証: 数え方の変更後に、監査（ライト5・ダーク5）が2回続けて成功した。変更前の UI テスト全件は32件中31件が成功し、失敗は上のダークの解説の1件だった。スナップショット6テスト、AppComposition 14件、Presentation 143件も成功した。Inspector、実機 VoiceOver、視差効果を減らす設定の確認、E2E-06-06 の目視の判定は未実施で、S18 と P4 は未完了。
- 引き継ぎは `docs/handoffs/2026-12-07-p4-s18-dark-audit-largest-text.md`。

### 継続実装: IT-04 機能間の結合テストと削除時の固定解除（2026-12-08）

- S18 の残作業は手動・実機・GUI だけのため、利用者の選択で、TST IT-04 の「自動(追加)」6件（IT-04-11、15〜19）を `packages/AppComposition/Tests/AppCompositionTests/CrossFeatureTests.swift` に追加した。実際のパック・ディスクのストア・ViewModel をつなぎ、提出済みの受験を受験時の版で開くこと、誤答のカードがデッキとホームに届くこと、模試と練習の解答が分析と弱点に届くこと、設定が次の出題にだけ効くこと、削除で画面と版の固定が消えること、試験ごとにデータが分かれることを確かめる。TST IT-04 の未決事項 No.2 はこの形に決めた。
- IT-04-18 で、設定からのデータの削除が `PackStore` の固定と保持（`pins`・`retained`）を残す不具合を見つけた（固定の残った版は消せない）。`DomainInterfaces.PackPinning` に `unpinAll(for:)` を加え、`PackStore` に実装した（外すものがなければ書かない）。`SettingsViewModel` は `pins` と `allExamIDs` を受け取り、学習データと報告のキューを消した後で、対象の試験（全体の削除ではカタログの全試験と選択中の試験）の固定を外す。`AppRootView` は `dependencies.pins` と `context.catalog` の試験 ID を渡す（利用者の承認による既存 API の変更）。
- IT-04-15 の期待結果（提出直後にホームの復習期限に入る）は、本節 S05 の「新規を除く」と合わなかったため、TST を設計に合わせて直した（Easy で評価し、期限の後に数える）。
- 検証: 製品の変更前に IT-04-18 だけが固定の検証で失敗することを確認した（Red）。変更後、AppComposition 20件（2回）、Presentation 145件、Data 56件・91件、DomainModels 40件、Domain の行カバレッジ 95.41%、スナップショット6件、Release ビルドが成功した。設定からの削除の UI テスト（`testSettingsShuffleAndDeleteExamDataOffline`）は、作業ツリーで4回中2回失敗した。変更前の HEAD は4回、同じ環境で差分を当てたものは6回、すべて成功した。シートが閉じる途中でタップできるかを確かめる、既存の競合（202行）と判断した（詳細は引き継ぎ）。S18 と P4 は未完了のまま。
- 引き継ぎは `docs/handoffs/2026-12-08-it04-cross-feature-tests.md`。

### 継続実装: 提出しても結果画面に進まない不具合の修正（2026-12-16）

- PR #22 のマージ後に main の `app-test` が失敗した。提出を確定しても、見直し一覧に残ったまま結果画面に進まない。S08 の `ExamReviewView` が、確認ダイアログの閉じた通知（`isPresented` の `set(false)`）を捨てていたことが原因だった。iOS 26 では、確定の処理（`Task`）が遅れると SwiftUI がダイアログを開き直し、その途中で経路を `[解答, 見直し]` から `[結果]` に置き換えると、見直しを画面から取り除く動きが失われる。経路の値は正しいままなので、ViewModel のテストでは見つからない。
- 閉じた通知に従って確認の状態を消し、確定する内容は `presenting:` からボタンへ渡すようにした（S16 の削除の確認と同じ書き方。3.2 に規約を加えた）。`ExamReviewViewModel.confirmSubmit` は、確認の内容を省略可能な引数で受け取る。
- 検証（CI、iOS 26.4）: 修正前は35回中11回止まり、そのすべてでダイアログが開き直していた。修正後は70回中0回。UI テスト一式は、iOS 26.4 で20件が成功し、失敗は0件（参照端末専用の12件は、iOS 27.0 で成功）。iOS 27.0 では開き直しが起きず、参照端末では再現しない。
- 残っている危険: 「模試を提出する」を押した直後に時間切れになると、修正後でも止まる。押して 150ms 後では20回中20回止まり、6秒後では20回とも進んだ（間の境界は測っていない）。対処は未決（TST E2E-01 の未決事項 2）。詳細は引き継ぎに書いた。
- あわせて、`StartupTests` の設定の削除のテストで、シートが閉じきるまで待つようにした。`app-test.yml` は、UI テストが失敗したときに結果を成果物として残す。S18 と P4 は未完了のまま。
- 引き継ぎは `docs/handoffs/2026-12-16-submit-dialog-reopen.md`。

---

## 3. 設計

### 3.1 アプリの骨格

```mermaid
flowchart TB
    APP["ExamPrepApp(@main)"] --> ENV["AppEnvironment.live()<br/>Composition root"]
    ENV --> BOOT["ContentBootstrapper.bootstrap()"]
    ENV --> REPO["Persistence のリポジトリ"]
    ENV --> REG["AnswerEvaluatorRegistry<br/>QuestionRendererRegistry<br/>LearnModuleRegistry"]
    APP --> ROOT["RootView"]
    ROOT --> PICK{"選択中の試験が<br/>使えるか"}
    PICK -- いいえ --> SEL["ExamPickerView"]
    PICK -- はい --> TABS["MainTabView<br/>(ActiveExamContext を Environment に置く)"]
    TABS --> H["ホーム"] & X["試験"] & C["カード"] & L["学ぶ"] & A["分析"]
```

| 型 | 置き場所 | 役割 |
|---|---|---|
| `AppDependencies` | AppCore | プロトコル型の依存(リポジトリ、`TimeSource`、登録表、乱数の種の供給)をまとめた struct。`@Entry` で `EnvironmentValues` に置く |
| `AppEnvironment` | `packages/AppComposition/Sources/AppComposition/AppEnvironment.swift` | アプリ専用の Composition root。`live(packsRoot:storeDirectory:)`(本番)、`development(packsRoot:storeDirectory:)`(開発)、`uiTesting(arguments:packsRoot:workingDirectory:)`(UI テスト)で `AppDependencies` を組み立てる。`development` と `uiTesting` は DEBUG 構成でだけコンパイルする |
| `ActiveExamContext` | AppCore | `@MainActor @Observable`。選択中の試験の `ExamContentProvider` と `ExamPreference` を持つ。`switchExam(to:)` で切り替える |
| `AppRouter` | AppCore | タブの選択と、タブごとの `NavigationStack` の path を持つ。画面をまたぐ遷移は `Route` を受け取って処理する |
| `QuestionRendererRegistry` | ExamFeature | 出題形式ごとの View を返す([DDD 4.9](../DDD.md#49-アプリ内の拡張点)) |
| `LearnModuleRegistry` | LearnFeature | `ExamFeatures` に応じて「学ぶ」タブの項目を返す |

**試験を切り替えたとき**: `MainTabView` に `.id(activeExam.examID)` を付け、画面の状態と ViewModel をすべて作り直す。進行中の模試がある場合は、切り替える前に中断する(`suspend`)。

### 3.2 ViewModel の規約

| 項目 | 規約 |
|---|---|
| 型 | `@MainActor @Observable final class <画面>ViewModel` |
| 依存 | 初期化子で `AppDependencies` と `ActiveExamContext` から必要なものだけを受け取る |
| 状態 | 画面に出す値は `private(set) var state: <画面>State`(値型)にまとめる。テストは `state` を比べる |
| 操作 | 利用者の操作 1 つにつき、メソッドを 1 つ用意する(`select(choiceID:)`、`submitTapped()` など) |
| 非同期 | `async` のメソッドにして、テストでは `await` で完了を待つ。`Task { }` を ViewModel の中で作らない(作るのは View の `.task` だけ) |
| エラー | 利用者に見せるエラーは `state.alert`(BDD 9 章の文言)にする。ログは `os.Logger` に出す |
| 文言 | 画面の文言は String Catalog に置く。テストでは文言のキーで比べる |
| 確認ダイアログ | `isPresented` の `set(false)`（閉じた通知）を捨てず、ViewModel の確認の状態を消す。通知は確定ボタンの処理より先に届くので、確定する内容は `presenting:` からボタンへ渡す。捨てると、確定の処理が遅れたときに SwiftUI がダイアログを開き直し、その間の画面遷移が失われる（iOS 26 で確認。P4-S08・S16） |

### 3.3 UI テストの起動引数

| 引数 | 意味 |
|---|---|
| `-ui-testing` | `AppEnvironment.uiTesting` を使う |
| `-fixed-now 2026-11-01T09:00:00Z` | `ManualTimeSource` をこの時刻で作る |
| `-advance-on-launch 7200` | 起動時に時計を指定の秒数だけ進める(時間切れの再現) |
| `-content-fixture test-alpha` | 同梱カタログを利用可能な `test-alpha` に絞り込み、バージョン `1.0.0` を選択する |
| `-store-in-memory` / `-store-path <path>` | インメモリのストア / 指定した保存先ディレクトリ内のストア(強制終了後の復元の確認用) |
| `-network offline` | ネットワークを常に失敗させる |

---

## 4. ステップ

画面のステップは、次の順で進める。

1. ViewModel のテスト(Red)
2. ViewModel の実装(Green)
3. View の実装と Preview での確認
4. 必要なら UI テスト

各ステップの表には、ViewModel のテストだけを載せる。

### P4-S01 アプリの設定と Composition root

| 項目 | 内容 |
|---|---|
| 対応要件 | [DDD 3 章](../DDD.md#3-名称)、C-14、[DDD 5.4](../DDD.md#54-ci-のワークフロー) |
| 前提 | P2、P3 |
| 成果物 | `packages/Presentation/Package.swift`、`Sources/AppCore/AppDependencies.swift`、`packages/AppComposition/Sources/AppComposition/AppEnvironment.swift`、`ExamPrepApp/Resources/Packs/`、`.github/workflows/app-test.yml` |

**Xcode の設定**(Build Settings で変更する。`project.pbxproj` は手で編集しない):

| 設定 | 現在 | 変更後 |
|---|---|---|
| `IPHONEOS_DEPLOYMENT_TARGET` | 27.0 | 18.0 |
| `SUPPORTED_PLATFORMS` | iphoneos、iphonesimulator、macosx、xros、xrsimulator | iphoneos、iphonesimulator |
| `TARGETED_DEVICE_FAMILY` | 1,2,7 | 1,2 |
| `SWIFT_VERSION` | 5.0 | 6.0 |
| `PRODUCT_BUNDLE_IDENTIFIER` | 仮の値 | `<逆ドメイン>.examprep`(TBD-04 の確定後) |
| App Groups(Signing & Capabilities) | なし | `group.<逆ドメイン>.examprep` |

ローカルパッケージ `packages/Domain`、`packages/Data`、`packages/Presentation` は、**File > Add Package Dependencies… > Add Local…** から追加する(CLAUDE.md)。

**Red**:

| テスト | 条件(Arrange) | 期待(Assert) |
|---|---|---|
| `AppEnvironmentTests.uiTestingParsesArguments` | [3.3](#33-ui-テストの起動引数) の引数 | `TimeSource.now()` が指定の時刻。ストアがインメモリ |
| `AppEnvironmentTests.liveUsesSystemTime` | `live()` | `TimeSource` が `SystemTimeSource` |
| `AppEnvironmentTests.supportedKindsMatchRegistry` | `live()` | `ContentIntegrityChecker` に渡す対応形式が、`AnswerEvaluatorRegistry.standard` と `QuestionRendererRegistry.standard` の両方で対応している形式と一致する(片方だけに登録された形式を検出する) |
| `BundledPacksResourceTests.packsArePresent` | アプリのバンドル | `Packs/catalog.json` と、カタログの `available` の試験のパックがある |

**Green**: `AppDependencies`、`AppEnvironment` を実装する。同梱パックは、ビルドの前に `build_pack.py` と `sign_manifest.py` で作り、`ExamPrepApp/Resources/Packs/` にコピーするスクリプト `scripts/bundle_packs.sh` を用意する(本番のビルドでは本番の鍵で署名したパックを使い、ローカルの開発ではテスト用の鍵を使う)。

**Refactor**: 依存の組み立てを、層ごとの関数(`makeContent()`、`makePersistence()`)に分ける。

**完了条件**: `xcodebuild test -scheme ExamPrepApp -destination 'platform=iOS Simulator,name=iPhone 16'` が通る。`app-test.yml` が PR で通る。

---

### P4-S02 選択中の試験と切り替え(ActiveExamContext)

| 項目 | 内容 |
|---|---|
| 対応要件 | [DDD 4.1 X-02](../DDD.md#41-拡張性の設計方針)、TBD-10、E-01 |
| 前提 | P4-S01 |
| 成果物 | `Sources/AppCore/ActiveExamContext.swift`、`Sources/HomeFeature/ExamPickerViewModel.swift`、テスト |

**Red**:

| テスト | 条件(Arrange) | 期待(Assert) |
|---|---|---|
| `restoresLastExam` | 設定の `currentExamID == test-beta`、2 試験とも利用可能 | `test-beta` が選択される |
| `singleExamAutoSelected` | 利用可能な試験が 1 つ、設定なし | その試験が選択され、選択画面は出ない |
| `multipleExamsShowPicker` | 利用可能な試験が 2 つ、設定なし | `needsSelection == true` |
| `lastExamUnavailable` | 設定の試験が `failures` にある | 選択画面を出し、「この試験のデータを読み込めませんでした」を表示する |
| `noExamAvailable` | 全試験が読めない | `state.fatal == .contentLoadFailed`(E-01) |
| `switchSavesSetting` | `test-alpha` から `test-beta` に切り替える | 設定の `currentExamID` が更新される |
| `switchSuspendsRunningExam` | `test-alpha` の模試が進行中 | 切り替えの前に、その受験のスナップショットが中断の状態で保存される |
| `pickerShowsCatalogStatus` | カタログに `comingSoon` の試験 | 一覧に「近日公開」として出るが、選べない |
| `pickerShowsTrademarkNotice` | 選択中の試験のベンダー | `vendor.trademarkNotice` が表示用の状態に入る(LG-04) |

**Green**: `ActiveExamContext` と `ExamPickerViewModel` を実装する。

**Refactor**: 起動時の判定(どの試験を選ぶか)を純粋関数にする。

**完了条件**: `swift test --package-path packages/Presentation --filter ActiveExamContextTests` と `ExamPickerViewModelTests` が通る。

---

### P4-S03 画面遷移(AppRouter)

| 項目 | 内容 |
|---|---|
| 対応要件 | BDD 3.3、BDD 4.3、[DDD 5.3 R-04](../DDD.md#53-依存のルール) |
| 前提 | P4-S02 |
| 成果物 | `Sources/AppCore/AppRouter.swift`、`Route.swift`、テスト |

```swift
public enum Tab: Hashable, Sendable { case home, exam, cards, learn, analytics }

public enum Route: Hashable, Sendable {
    case examStart(examSet: Int)
    case examSession(attemptID: UUID)
    case examReview(attemptID: UUID)
    case examResult(attemptID: UUID)
    case explanation(attemptID: UUID?, questionID: String)
    case practiceSetup(PracticePreset?)
    case practiceSession(PracticeSessionID)
    case practiceResult(PracticeSessionID)
    case deck(DeckID)
    case cardSession(DeckID)
    case docsIndex(domain: Int?)
    case doc(subObjective: String)
    case caseList
    case caseDetail(CaseStudyID)
    case analyticsDomain(Int)
}
```

**Red**:

| テスト | 条件(Arrange) | 期待(Assert) |
|---|---|---|
| `openSwitchesTab` | ホームで `open(.practiceSetup(.domain(4)))` | `selectedTab == .exam`、試験タブの path の末尾がその Route |
| `pathsArePerTab` | 試験タブで 2 画面進み、カードタブに移る | 試験タブの path は 2 件のまま |
| `submitReplacesStack` | 模試の解答 → 見直し → 提出 | path が `[examResult]` だけになる(戻るボタンで解答画面に戻れない) |
| `resetOnExamSwitch` | 試験を切り替える | 全タブの path が空になる |
| `routeTabMapping`(表形式) | 全 Route | それぞれ決まったタブに属する |

**Green**: `AppRouter` を実装する。

**Refactor**: Route とタブの対応を、`Route.tab` の computed property にまとめる。

**完了条件**: `swift test --package-path packages/Presentation --filter AppRouterTests` が通る。

---

### P4-S04 デザインシステム

| 項目 | 内容 |
|---|---|
| 対応要件 | NFR-06、NFR-07、BDD 4.5、[DDD 4.9](../DDD.md#49-アプリ内の拡張点) の `DomainPalette` |
| 前提 | P4-S01 |
| 成果物 | `Sources/DesignSystem/` の各ファイル、テスト |

**Red**:

| テスト | 条件(Arrange) | 期待(Assert) |
|---|---|---|
| `paletteAssignsByIndex` | ドメインの並び順 0〜5 | 6 色がすべて異なる |
| `paletteHandlesMoreDomains` | 並び順 6〜11 | 色を循環させ、同じ色のドメインには異なる記号(●▲■…)を組み合わせる。(色, 記号) の組がすべて異なる |
| `paletteContrast`(表形式) | 各色のライト・ダーク | 背景色とのコントラスト比が 4.5 以上(WCAG 2.1 AA。比は相対輝度の式で計算する) |
| `choiceRowAccessibilityLabel` | 選択肢 B、選択済み | 「選択肢B、選択済み」(BDD 8.4) |
| `resultBadgeNotColorOnly` | 正解・不正解のバッジ | アイコン名(✅/❌ に対応する SF Symbols)と文言を持つ |
| `timerLabelAccessibility` | 残り 87 分 42 秒 | 読み上げ用の文言は「残り 87 分」(1 分単位。BDD 8.4) |

共通コンポーネントは、BDD 4.5 の `ChoiceRow`、`DomainBadge`、`CaseBadge`、`TimerLabel`、`MistakeTagChip`、`ReferenceLink`、`MarkdownView` である。`MarkdownView` は P4-S12 で作る。

**Green**: 色(セマンティックカラー)、文字のスタイル(Dynamic Type)、共通コンポーネントを実装する。アクセシビリティの文言は、コンポーネントから切り出した関数(`ChoiceRow.accessibilityLabel(for:)` など)にして、テストする。

**Refactor**: コンポーネントごとに Preview を、ライト・ダーク・最大の文字サイズの 3 種類で用意する。

**完了条件**: `swift test --package-path packages/Presentation --filter DesignSystemTests` が通る。

---

### P4-S05 ホーム(SCR-001)

| 項目 | 内容 |
|---|---|
| 対応要件 | SCR-001(MVP では今日の学習、弱点、復習期限のカード数) |
| 前提 | P4-S04 |
| 成果物 | `Sources/HomeFeature/HomeViewModel.swift`、`HomeView.swift`、テスト |

**Red**:

| テスト | 条件(Arrange) | 期待(Assert) |
|---|---|---|
| `showsExamName` | 選択中の試験 `test-beta` | ナビゲーションのタイトルが `shortName` |
| `dueCardCount` | 期限切れのカード 42 枚 | `state.dueCards == 42` |
| `weakestDomain` | ドメイン別の正答率(ドメイン 4 が最低) | `state.weakDomain == 4`。ボタンの Route は `.practiceSetup(.domain(4))` |
| `noDataYet` | 解答 0 件 | 弱点の欄に「まず練習を始めましょう」を出す |
| `resumeBanner` | 進行中の模試がある | 「模試を再開する」のバナーを出す |

準備度とカウントダウンは P6(v1.2、v2.0)で追加する。

**Green**: `HomeViewModel` と `HomeView` を実装する。

**Refactor**: 集計(ドメイン別の正答率)は、分析画面(P4-S14)と共有する `AccuracySummary` に切り出す。

**完了条件**: `swift test --package-path packages/Presentation --filter HomeViewModelTests` が通る。

---

### P4-S06 試験トップと模試の開始(SCR-010、SCR-011)

| 項目 | 内容 |
|---|---|
| 対応要件 | FR-EXAM-01 |
| 前提 | P4-S05 |
| 成果物 | `Sources/ExamFeature/ExamTopViewModel.swift`、`ExamStartViewModel.swift`、View、テスト |

**Red**:

| テスト | 条件(Arrange) | 期待(Assert) |
|---|---|---|
| `listsCompleteExamSets` | `complete` の模試 1 つ、`draft` 1 つ | `complete` だけを表示する(`draft` は DEBUG 構成でのみ表示) |
| `examSetCountFromDefinition` | `test-beta`(`setCount: 2`) | 表示する模試は最大 2 回 |
| `startShowsFormat` | `test-beta` | 開始確認に「40 問・90 分」(`ExamDefinition` から) |
| `startShowsCases` | `test-alpha` の模試 1 | ケース名 2 件を表示する |
| `startCreatesAttemptAndPins` | 開始をタップ | `ExamAttemptRepository.start` と `PackStore.pin` が呼ばれ、Route が `.examSession` |
| `startBlockedWhenInProgress` | 同じ試験で別の模試が進行中 | 「進行中の模試があります」と、再開または破棄の選択肢を出す |
| `abandonUnpins` | 進行中の模試を破棄する | `abandon` と `unpin` が呼ばれる |

**Green**: ViewModel と View を実装する。出題順は `ExamOrderBuilder.make` で作り、乱数の種は `AppDependencies.seedProvider` から得る。

**Refactor**: なし。

**完了条件**: 該当する ViewModel のテストが通る。

---

### P4-S07 模試の解答(SCR-012、SCR-091)

| 項目 | 内容 |
|---|---|
| 対応要件 | FR-EXAM-02、03、04、06、07、11、12、NFR-02、NFR-04、E-06、E-07 |
| 前提 | P4-S06 |
| 成果物 | `Sources/ExamFeature/ExamSessionViewModel.swift`、`ExamSessionView.swift`、`QuestionRendererRegistry.swift`、`ChoiceQuestionRenderer.swift`、`CaseSheetView.swift`、テスト |

**Red**:

| テスト | 条件(Arrange) | 期待(Assert) |
|---|---|---|
| `loadsAllQuestionsAtStart` | 55 問の模試を開く | `questions(ids:)` を 1 回だけ呼び、以後の問題の切り替えでは読み込まない(NFR-02) |
| `noCorrectnessShown` | 解答を選ぶ | `state` に正誤の情報がない(FR-EXAM-03) |
| `selectPersistsImmediately` | 選択肢を選ぶ | `record` と `save(snapshot:)` が、選ぶたびに呼ばれる(NFR-04) |
| `multipleShowsRequiredCount` | multiple(2) の問題 | 「2つ選択」と表示する |
| `multipleRejectsExtraSelection` | multiple(2) で 2 つ選んだ後に 3 つ目を選ぶ | 3 つ目は選択されず、選択済みの 2 つはそのまま。「選択できるのは 2 つまでです」を表示する |
| `flagToggle` | 見直しフラグを切り替える | スナップショットに反映される |
| `timerTicks` | `ManualTimeSource` を 61 秒進めて `tick()` | 残り時間の表示が 1 分減る |
| `warningAtTenMinutes` | 残り 10:01 から 9:59 に進める | `state.warning == .tenMinutes`、触覚フィードバックの要求が 1 回 |
| `autoSubmitOnExpiry` | 期限を過ぎて `tick()` | `finalize(reason: .timeExpired)` が呼ばれ、Route が `.examResult`(E-06) |
| `suspendOnBackground` | `scenePhaseChanged(.background)` | 状態が `suspended` で保存される |
| `resumeAfterExpiry` | 中断中に期限を過ぎ、`scenePhaseChanged(.active)` | 自動で提出し、「制限時間を過ぎたため提出しました」を表示する(E-06) |
| `restoresFromSnapshot` | 保存済みのスナップショットで開く | 現在の問題、解答、フラグ、残り時間が復元される(AC-02) |
| `caseSheetOnlyForCaseQuestions` | ケース問題とそれ以外 | ケース問題でだけ「ケースを見る」を出す(FR-EXAM-11) |
| `shuffleSettingApplied` | 設定 `shuffleChoices: true` で開始した模試 | 表示順が `QuestionOrder` の順(FR-EXAM-12) |
| `usesPinnedPack` | 1.0.0 で開始し、その後 1.1.0 が有効になった | 1.0.0 の問題を表示し続ける(E-07) |
| `rendererRegistryCoversKinds` | `QuestionRendererRegistry.standard` | `QuestionKind.allCases` のすべてに対応している |

**Green**: ViewModel、View、`QuestionRendererRegistry`、ケース文のシートを実装する。タイマーの表示は `TimelineView(.periodic(by: 1))` で、各回に `tick()` を呼ぶ。

**Refactor**: 解答の保存とタイマーの処理を、ViewModel から `ExamSessionController`(View に依存しない)に切り出し、ViewModel は表示用の変換だけにする。

**完了条件**: `ExamSessionViewModelTests` が通る。

---

### P4-S08 見直しと提出(SCR-013)

| 項目 | 内容 |
|---|---|
| 対応要件 | FR-EXAM-05、BDD 6.4 |
| 前提 | P4-S07 |
| 成果物 | `Sources/ExamFeature/ExamReviewViewModel.swift`、View、テスト |

**Red**:

| テスト | 条件(Arrange) | 期待(Assert) |
|---|---|---|
| `listsUnansweredAndFlagged` | 未解答 3 問、フラグ 2 問 | 一覧に件数と問題番号が出る |
| `jumpToQuestion` | 一覧の問題 12 をタップ | `closeReview` の後に、問題 12 に移動する |
| `submitAsksConfirmation` | 未解答がある状態で提出をタップ | 確認ダイアログに「未解答 3 問、見直し 2 問」 |
| `confirmSubmitScores` | 確認する | `ScoringPolicy.score` → `finalize(reason: .user)` → `retain` の順に呼ばれ、Route が `.examResult` |
| `confirmationSurvivesDialogDismissal` | ダイアログが閉じた通知の後に、確定が届く（2026-12-16 追加） | 確認の表示は消えるが、確定は失われず、1 回だけ提出して Route が `.examResult` |
| `autoCardFromMistakes` | 設定 ON、誤答 4 問 | `addCardFromQuestion` が 4 回呼ばれる(FR-CARD-04) |
| `autoCardDisabled` | 設定 OFF | 呼ばれない |
| `expiryWhileReviewing` | 見直し中に期限を過ぎる | 自動で提出する(C-10) |

**Green**: ViewModel と View を実装する。

**Refactor**: 提出の処理(採点、保存、カード化)を `ExamSubmission` にまとめ、時間切れの自動提出(P4-S07)と共有する。

**完了条件**: `ExamReviewViewModelTests` が通る。

---

### P4-S09 結果と解説(SCR-014、SCR-015)

| 項目 | 内容 |
|---|---|
| 対応要件 | FR-EXAM-08、FR-EXAM-09、FR-PRAC-05、FR-PRAC-06、FR-PRAC-08、FR-CARD-04、LG-02 |
| 前提 | P4-S08 |
| 成果物 | `Sources/ExamFeature/ExamResultViewModel.swift`、`ExplanationViewModel.swift`、View、テスト |

**Red**:

| テスト | 条件(Arrange) | 期待(Assert) |
|---|---|---|
| `showsTotals` | 55 問中 40 問正解、所要時間 98 分 | 「40 / 55(73%)」「98 分」 |
| `domainBreakdownUsesDefinitionNames` | `test-beta` | ドメイン名が `exam.json` の名前で、4 行 |
| `caseBreakdownHiddenWhenDisabled` | `test-beta` | ケース別の欄を出さない |
| `explanationShowsAllRationales` | 解説を開く | 全選択肢の「なぜ正しいか / なぜ誤りか」が出る(FR-PRAC-05) |
| `mistakeTagsOnWrongChoices` | 誤答の選択肢 | 誤答タグを表示する(FR-PRAC-06) |
| `referencesShowLicense` | `license: CC-BY-4.0` と `link-only` | 前者には「CC BY 4.0」の表示、後者にはリンクだけを出す(LG-02) |
| `addToCards` | 「カードに追加」をタップ | `addCardFromQuestion` が呼ばれ、ボタンが「追加済み」になる |
| `reportOpensSheet` | 「誤りを報告」をタップ | 誤り報告のシート(SCR-090)を、問題 ID と版を渡して開く |
| `relatedDocLink` | 問題のサブ項目 3.2 に docs がある | 「関連ドキュメント 3.2」の Route が `.doc(subObjective: "3.2")` |

**Green**: ViewModel と View を実装する。

**Refactor**: 解説の View は、練習(P4-S10)と共有する。

**完了条件**: `ExamResultViewModelTests`、`ExplanationViewModelTests` が通る。

---

### P4-S10 練習モード(SCR-020〜022)

| 項目 | 内容 |
|---|---|
| 対応要件 | FR-PRAC-01〜05、FR-CASE-03 |
| 前提 | P4-S09 |
| 成果物 | `Sources/PracticeFeature/` の各 ViewModel と View、テスト |

**Red**:

| テスト | 条件(Arrange) | 期待(Assert) |
|---|---|---|
| `filterOptionsFromDefinition` | `test-beta` | ドメイン 4 つ、サブ項目は `exam.json` の一覧。ケースの絞り込みは出さない |
| `caseFilterWhenEnabled` | `test-alpha` | ケース 4 件を選べる(FR-CASE-03) |
| `countOptions` | 条件設定 | 5、10、20、すべて(FR-PRAC-04) |
| `emptyResult` | 該当なし | 「該当する問題がありません」 |
| `startUsesSelector` | 条件を指定して開始 | `QuestionSelector.select` に条件と履歴が渡され、`markServed` が呼ばれる |
| `immediateFeedback` | 解答する | すぐに正誤と解説が出る(FR-PRAC-02) |
| `recordsPracticeAnswer` | 解答する | `AnswerHistoryRepository.record` が `mode: .practice` で呼ばれる |
| `resultSummary` | 10 問を終える | 正答数とドメイン別の内訳 |

**Green**: ViewModel と View を実装する。

**Refactor**: 解答の画面は、`QuestionRendererRegistry` を模試と共有する。

**完了条件**: `PracticeFeature` のテストが通る。

---

### P4-S11 フラッシュカード(SCR-030〜032)

| 項目 | 内容 |
|---|---|
| 対応要件 | FR-CARD-01、FR-CARD-02、FR-CARD-03 |
| 前提 | P4-S10 |
| 成果物 | `Sources/FlashcardFeature/` の各 ViewModel と View、テスト |

**Red**:

| テスト | 条件(Arrange) | 期待(Assert) |
|---|---|---|
| `decksByDomainAndSubObjective` | カードのあるドメイン | ドメイン別とサブ項目別のデッキ。「間違えた問題」のデッキ(`Q:` で始まるカード)も出す |
| `hiddenWhenFeatureDisabled` | `features.flashcards: false` の試験 | カードのタブに「この試験にはカードがありません」を出す |
| `queueFromDailyBuilder` | 復習 3 枚、新規 5 枚 | `DailyQueueBuilder` の順に出す |
| `flipThenRate` | 表 → 裏 → Good | `FSRSScheduler.review` → `CardStateRepository.apply` |
| `ratingButtonsShowIntervals` | 裏を表示した状態 | 4 つのボタンに次の間隔(例: 「10分」「1日」「3日」「8日」)を出す |
| `finishShowsSummary` | キューを終える | 学習完了画面(SCR-032)に枚数を出す |

**Green**: ViewModel と View を実装する。

**Refactor**: なし。

**完了条件**: `FlashcardFeature` のテストが通る。

---

### P4-S12 ドキュメント(SCR-040〜042)

| 項目 | 内容 |
|---|---|
| 対応要件 | FR-DOCS-01、FR-DOCS-02、FR-DOCS-06、LG-02、[DDD 4.9](../DDD.md#49-アプリ内の拡張点) の `LearnModuleRegistry` |
| 前提 | P4-S04 |
| 成果物 | `Sources/LearnFeature/LearnModuleRegistry.swift`、`DocsIndexViewModel.swift`、`DocViewModel.swift`、`Sources/DesignSystem/MarkdownView.swift`、テスト |

**Red**:

| テスト | 条件(Arrange) | 期待(Assert) |
|---|---|---|
| `learnModulesFollowFeatures`(表形式) | `test-alpha` / `test-beta` | alpha: ドキュメント、ケース(要約のみ)。beta: ドキュメントだけ(ツリーとドリルは P6 で登録する) |
| `docsGroupedByDomain` | `docsIndex` | ドメインの順に、サブ項目の順で並ぶ |
| `missingDocsShown` | 定義にあるがドキュメントのないサブ項目 | 「準備中」として表示する |
| `docShowsReferences` | ドキュメントを開く | 出典の一覧と、ライセンスの表示(FR-DOCS-06) |
| `markdownBlocks`(表形式) | 見出し、段落、箇条書き、表、コードブロック、画像 | それぞれ対応するブロックの種類に変換される(FR-DOCS-02。`MarkdownView` が描画に使う中間表現をテストする) |
| `unsupportedMarkdownFallsBack` | HTML のブロック | 段落の文字列として表示し、落ちない |
| `imagesFromPackAssets` | `![](assets/x.svg)` | パックの `assets/x.svg` の URL に解決される。パックの外を指すパスは表示しない |

**Green**: `LearnModuleRegistry`、ViewModel、`MarkdownView` を実装する。

**Refactor**: Markdown の中間表現への変換(`MarkdownDocument`)を、描画と分ける。

**完了条件**: `LearnFeature` と `DesignSystem` のテストが通る。

---

### P4-S13 ケーススタディの要約(SCR-043、SCR-044)

| 項目 | 内容 |
|---|---|
| 対応要件 | FR-CASE-01、LG-03 |
| 前提 | P4-S12 |
| 成果物 | `Sources/LearnFeature/CaseListViewModel.swift`、`CaseDetailViewModel.swift`、View、テスト |

**Red**:

| テスト | 条件(Arrange) | 期待(Assert) |
|---|---|---|
| `casesInDefinitionOrder` | `exam.json` の `caseStudies` の順 | その順に並ぶ |
| `detailShowsSummarySections` | ケースを開く | 要約、ビジネス要件、技術要件、既存環境 |
| `officialLinkShown` | 同上 | 公式ページへのリンクを出す(全文は転載しない。LG-03) |
| `practiceForCase` | 「このケースの問題を解く」 | Route が `.practiceSetup(.caseStudy(id))` |
| `notRegisteredWhenDisabled` | `test-beta` | 「学ぶ」タブに項目が出ない |

要件マッピング(FR-CASE-02)は P6-S06 で追加する。

**Green**: ViewModel と View を実装する。

**Refactor**: なし。

**完了条件**: 該当するテストが通る。

---

### P4-S14 基本の分析(SCR-050)

| 項目 | 内容 |
|---|---|
| 対応要件 | FR-ANLY-01 |
| 前提 | P4-S05 |
| 成果物 | `Sources/AnalyticsFeature/AnalyticsViewModel.swift`、View、テスト |

**Red**:

| テスト | 条件(Arrange) | 期待(Assert) |
|---|---|---|
| `accuracyByDomain` | ドメイン 1 で 10 問中 7 問正解 | 70% |
| `accuracyBySubObjective` | サブ項目別 | 解答のあるサブ項目だけを出す |
| `noAnswersDomain` | 解答 0 件のドメイン | 「—」(0% と区別する) |
| `domainNamesFromDefinition` | `test-beta` | 4 行、`exam.json` の名前 |
| `perExamOnly` | 2 試験の解答 | 選択中の試験の解答だけを集計する |

**Green**: ViewModel と View を実装する。グラフは Swift Charts を使う。

**Refactor**: 集計は P4-S05 の `AccuracySummary` を使う。

**完了条件**: `AnalyticsFeature` のテストが通る。

---

### P4-S15 誤り報告のシートと送信キュー(SCR-090)

| 項目 | 内容 |
|---|---|
| 対応要件 | FR-CONT-03、E-08、BDD 7.2 |
| 前提 | P4-S09 |
| 成果物 | `Sources/SettingsFeature/ReportSheetViewModel.swift`(共通のシート)、`DomainInterfaces/ReportQueue.swift`、`packages/Data/Sources/Persistence/SwiftDataReportQueue.swift`、テスト |

送信キューは、報告を端末に保存しておき、P5-S06 の `ReportClient` が送信する。本フェーズでは、送信の部分を Fake にする。

**Red**:

| テスト | 条件(Arrange) | 期待(Assert) |
|---|---|---|
| `reasonsAreSelectable` | シートを開く | BDD 7.2 の 6 種類の理由 |
| `commentLimit` | 501 文字のコメント | 送信できない。残りの文字数を表示する |
| `privacyNoticeShown` | シートを開く | 「氏名・メールアドレスなどの個人情報は書かないでください」(BDD 7.2) |
| `enqueueContainsContext` | 送信する | キューの項目に `examID`、`questionID`、`questionRevision`、`packVersion`、`appVersion`、`locale` が入る(C-11) |
| `offlineMessage` | `-network offline` 相当の Fake | 「オフラインのため、あとで送信します」(E-08) |
| `queuePersists` | キューに入れてから、新しいコンテナで開き直す | 項目が残っている |

**Green**: ViewModel、キューのモデル(`PendingReport`。SwiftData に追加するので、P3 の `SchemaV1` に含める。P3 の完了後に追加する場合は `SchemaV2` にする)を実装する。

**Refactor**: なし。

**完了条件**: 該当するテストが通る。

---

### P4-S16 設定(SCR-002)

| 項目 | 内容 |
|---|---|
| 対応要件 | FR-CARD-05、FR-EXAM-12、FR-ACCT-03、LG-04 |
| 前提 | P4-S02 |
| 成果物 | `Sources/SettingsFeature/SettingsViewModel.swift`、View、テスト |

**Red**:

| テスト | 条件(Arrange) | 期待(Assert) |
|---|---|---|
| `editsExamPreference` | 新規カードの上限を 30 にする | 選択中の試験の `ExamPreference` だけが変わる |
| `shuffleSetting` | シャッフルを ON にする | 以後に開始する模試に反映される(進行中の模試は変わらない) |
| `exportData` | 「データを書き出す」 | `DataManagementRepository.export` の結果を、共有シートに渡すファイルとして作る |
| `deleteRequiresConfirmation` | 「すべて削除」 | 確認ダイアログを出し、確定したときだけ `deleteAll` を呼ぶ |
| `deleteReleasesPinsAfterData` | 試験・全体のデータを削除する | 学習データと報告のキューを消した後で、対象の試験(全体ではカタログの全試験と、`PackPinning.pinnedExamIDs` が返す、保存先に固定が残っている試験)の版の固定を `PackPinning.unpinAll` ですべて外す。学習データの削除に失敗したら外さない。解除だけ失敗したら削除の失敗を表示し、再実行で完了する。1試験の解除や保存先の一覧の失敗で残りの試験を止めず、すべて試してから失敗を表示し、外せなかった試験 ID をログに残す(`pinReleaseContinuesPastFailingExam`・`pinListingFailureStillReleasesCatalogExams`)(2026-12-08 に追加、2026-12-09 にカタログ外の試験を追加、2026-12-12 に試験ごとの継続を追加。FT-08-18) |
| `partialDeletionRefreshesOnDismiss` | 学習データの削除は成功し、報告のキューか版の固定の解除だけが失敗する | 削除の失敗をシートに表示したまま、再試行の成功時か、シートを閉じたとき(`didDismiss`)に一度だけ `onDeleted` を呼んで画面を作り直す。全体の削除の後片付けが残っていれば、試験の削除で再試行しても、後片付け(報告のキュー・版の固定)と作り直しは全体として行う。学習データの削除は確定した範囲だけで行い、全体に広げない(前回の失敗の後に保存した設定を消さない。`partialAllDeletionRetryKeepsConfirmedScope`)(2026-12-09 に追加。2026-12-12 に修正。FT-08-20) |
| `dismissDuringCleanupWaitsForCleanup` | 学習データの削除の後、後片付けの途中でシートが閉じる | 削除の途中(`isDeleting`)は閉じるボタンとスワイプを無効にする。それでも閉じられたら、`didDismiss` は閉じたことだけを記録し、後片付けが成功・失敗のどちらで終わっても、その時点で一度だけ `onDeleted` を呼ぶ。作り直しが残った状態での再試行が学習データの削除で失敗しても同じ(`dismissDuringFailedRetryRefreshes`。2026-12-10 に追加。FT-08-20) |
| `aboutShowsNotices` | 「このアプリについて」 | 全ベンダーの `trademarkNotice` と、「非公式」「合格を保証するものではありません」の文言(LG-04、LG-05) |

**Green**: ViewModel と View を実装する。

**Refactor**: なし。

**完了条件**: `SettingsFeature` のテストが通る。

---

### P4-S17 UI テスト(受け入れ基準)

| 項目 | 内容 |
|---|---|
| 対応要件 | AC-01、AC-02、AC-04、NFR-01、NFR-03 |
| 前提 | P4-S16 |
| 成果物 | `ExamPrepAppUITests/ExamFlowUITests.swift`、`ResumeUITests.swift`、`OfflineUITests.swift`、`LaunchPerformanceTests.swift` |

**Red**(XCUITest。それぞれ、対応する画面を作る前に書いて失敗を確認してもよいし、P4-S06 以降の各ステップで少しずつ追加してもよい):

| テスト | 手順 | 期待 |
|---|---|---|
| `testCompleteExamAndSubmit`(AC-01) | `test-alpha` の模試を開始し、全問に解答し、見直しから提出する | 結果画面が出る |
| `testAutoSubmitOnTimeout`(AC-01) | 開始後、`-advance-on-launch` 付きで起動し直す | 「制限時間を過ぎたため提出しました」と結果画面 |
| `testResumeAfterTermination`(AC-02) | `-store-path` を指定して 5 問解答し、`app.terminate()` → 同じ引数で起動 | 5 問の解答と、残り時間(終了中に経過した分を引いた値)が復元される |
| `testAllFeaturesOffline`(AC-04) | `-network offline` で、模試、練習、カード、ドキュメントを順に開く | すべて利用できる |
| `testBetaExamHasNoCaseUI` | `-content-fixture test-beta` | 「学ぶ」タブにケースがなく、模試の開始確認が「40 問・90 分」 |
| `testLaunchPerformance`(NFR-01) | `XCTApplicationLaunchMetric` | 記録する(2 秒以内かは実機で確認する) |

**Green**: 失敗した箇所の画面やアクセシビリティ識別子を直す。

**Refactor**: 画面の操作を Page Object(`ExamScreen`、`ReviewScreen`)にまとめる。

**完了条件**: `xcodebuild test -scheme ExamPrepApp -only-testing:ExamPrepAppUITests` が通る。

---

### P4-S18 アクセシビリティとスナップショット

| 項目 | 内容 |
|---|---|
| 対応要件 | NFR-06、NFR-07、AC-07 |
| 前提 | P4-S17 |
| 成果物 | `packages/Presentation/Tests/SnapshotTests/`、手動テストの記録(`Documentation.docc/` には置かず、PR に添付する) |

TDD の対象外(見た目の回帰の検出と、手動の確認)。

**検証手順**:

1. 主要な画面(SCR-001、012、014、015、031、042)のスナップショットを、ライト、ダーク、最大の文字サイズの 3 条件で記録する。
2. Xcode の Accessibility Inspector の監査を、上の画面で実行し、警告を 0 件にする。
3. 実機の VoiceOver で、模試を開始から提出まで操作する(AC-07)。確認項目は BDD 8.4 の表とする。
4. 「視差効果を減らす」を ON にして、画面遷移のアニメーションが簡略化されることを確認する。

**完了条件**: スナップショットテストが通り、手動テストの記録が PR にある。

---

## 5. フェーズの完了条件

[DDD 7.8](../DDD.md#78-フェーズの完了条件共通) の共通条件に加えて、次を満たすこと。

| No. | 条件 | 確認方法 |
|---|---|---|
| 1 | AC-01、02、04 の UI テストが通る | P4-S17 |
| 2 | `test-beta` でも、すべての画面が開けて、無効な機能の UI が出ない | `testBetaExamHasNoCaseUI` と手動の確認 |
| 3 | Presentation が Data を import していない | `git grep -n -e 'import ContentKit' -e 'import Persistence' -- packages/Presentation` が 0 件 |
| 4 | AC-07 の手動テストを実施した | PR の記録 |

---

## 6. 申し送り

| 宛先 | 内容 |
|---|---|
| P5 | 誤り報告は `ReportQueue` に溜まっている。`ReportClient` は、起動時とオンライン復帰時にキューを送信する |
| P5 | `PackUpdater` は、`ActiveExamContext` に「模試の受験中か」を問い合わせ、受験中なら `activate` を遅らせる |
| P6 | 「学ぶ」タブの新しい機能は、`LearnModuleRegistry` に登録する。ホームの準備度とカウントダウンは、`HomeViewModel` の状態に追加する |
