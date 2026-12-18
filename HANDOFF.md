# HANDOFF — on_device_translation

iOS 26 以降の Apple Translation と NLLanguageRecognizer を Flutter から使うプラグイン。
issue: mizou-co-jp/tasks#443。リポジトリ mizou-co-jp/on_device_translation（public）、作業枝 `dev`。

**2026-12-12 時点: GitHub は public、pub.dev に 0.1.0 公開済み。同日、発行元を mizou.co.jp に移し、GitHub Actions からの自動公開（タグ `v{{version}}`、push イベント）を有効にした。**次の版は version を上げて `v<版>` タグを push すれば公開される（0.1.0 は公開済みなので `v0.1.0` タグの push は失敗する）。

## できていること（0.1.0）

| 機能 | Dart | Swift |
| --- | --- | --- |
| 対応言語一覧・ペアの状態・文から判定した状態 | `supportedLanguages` / `languageStatus` / `languageStatusForText` | `Availability.swift` |
| ダウンロード | `prepare` | `Downloads.swift` + `HostedSession.swift` |
| 翻訳 1 文・まとめて・逐次 | `translate` / `translateBatch` / `translateStream` | `Translator.swift` |
| 言語判定（候補と確率、hints、constraints） | `detectLanguage` | `Detection.swift` |
| 翻訳方式（26.4+） | `TranslationStrategy` | `Support.swift` |
| 型付き例外 8 種 | `lib/src/exceptions.dart` | `Support.swift` の `PluginError` |

- 導入済みのペアは `TranslationSession(installedSource:target:)` で UI 無しに翻訳する。
- 未導入（supported）のときだけ、最前面の VC に 1x1・透明・操作不可の `UIHostingController` を子として付け、
  `.translationTask` の中で実行してから外す（システムのダウンロード確認シートを出せるのはこの経路だけ）。
  `downloadIfNeeded: false`（既定）なら `LanguageNotInstalledException`。
- まとめて翻訳は依頼の添字を clientIdentifier にして送り、Dart 側で依頼順に並べ直して利用者の id を付け直す
  （利用者の id が重複・null でも対応が崩れない）。
- 通信は MethodChannel `jp.co.mizou/on_device_translation` と EventChannel `.../events`（id 付き。見本の speech_analyzer と同じ作り）。
- HostedSession は MainActor 上の待ち行列（`SerialGate`）で 1 本ずつ実行する（シートは同時に 1 枚しか出せないため）。
  `.translationTask` のアクションが 10 秒（`HostedSession.startTimeout`）以内に始まらない、または始まる前に
  ホストが消えたら `presentationUnavailable`。アクション開始後（シート表示中）は時間で切らない。
- `prepare` は利用者がシートを断った・閉じた（CancellationError / alreadyCancelled）とき例外にせず状態を返す。
- 一括・逐次翻訳で source を省くと文ごとに判定し、2 言語以上なら `unableToIdentifyLanguage`（混在の旨のメッセージ）。
- EventChannel の onListen（初回・ホットリスタート後）で走っているストリームを全部止め、id の状態を初期化する。
  古い世代のタスクは `streamGeneration` で新しい状態に触れない。
- Dart のストリームはイベントの decode が例外を投げたら addError → 閉じる → cancelStream を送る。

## コードレビュー指摘 7 件の対応（2026-12-12）

`5197d33`（見張り＋待ち行列）/ `360c0b5`（prepare の辞退）/ `863442a`（decode 例外）/ `5f76da5`（onListen で初期化）/
`b072c57`（混在言語）/ `fbedcca`（試験 2 本追加）。

## 確認済み（2026-12-12）

- `fvm flutter analyze` 0 件、`fvm flutter test` 11 本通過（指摘対応後）、`fvm flutter pub publish --dry-run` 警告 0（指摘対応前に確認）
- example の `flutter build ios --simulator --no-codesign` が SPM で成功（指摘対応後にも再確認）
- CocoaPods でも成功（作業用の複製で SPM を切り、example の pbxproj から SPM とプラグインフォルダの参照を外してビルド。
  Podfile.lock に on_device_translation 0.1.0、framework に OnDeviceTranslation の記号 56 個）

## 実機・シミュレータで確かめていないこと（要確認）

- **実際の翻訳・ダウンロードの動作は一度も動かしていない**（シミュレータを起動しない指示のため）。型検査とビルドのみ。
- 裏の UIHostingController からシステムのダウンロードシートが本当に出るか、断ったときの戻り値・例外が README の記述どおりか。
- シートを断った・閉じたときに prepareTranslation() が実際に何を投げるか（CancellationError / alreadyCancelled 以外なら、
  prepare が例外を返してしまう）。断っても例外を投げずに戻るなら問題なし。
- 見張りの 10 秒が実機で足りるか（`.translationTask` のアクションが始まるまでの時間）。
- 2 本同時に呼んだとき、2 本目が 1 本目のシートの後に正しく出るか。
- `translateStream` の取り消しで翻訳が止まるか。ホットリスタートで古いストリームが止まるか。
- 文ごとの言語判定で、短い文（"OK" など）が別言語と判定されて混在扱いになる誤判定がどれくらい出るか。
- iOS 26.4 以上での strategy の効き目。

## 次にやること

1. 実機（iOS 26）で example を動かし、上の未確認点を潰す（特にダウンロードシートとキャンセル）。
2. 問題なければ main に合流し、公開するか利用者に確認（pub.dev のアカウント・publisher、リポジトリの公開化）。

## 2026-12-18 README と見本の磨き（#472）

README 冒頭に概要・example の画面（`doc/images/example_home.png`）・Quick start を追加し、pubspec に `screenshots:` を追加。Platform support は podspec / Package.swift（iOS 26.0）と `isSupportedPlatform`（iOS のみ）で照合して正確。example は既定の対象言語を地域付き（ja-JP）に寄せ、debug 帯を消した。絵はシミュレータ iOS 27 で撮影したもので、翻訳の実行画面ではない（シミュレータ操作の許可が得られず起動直後の画面のみ。ステータスは unsupported と表示された）。版上げ・公開・タグは未実施。
