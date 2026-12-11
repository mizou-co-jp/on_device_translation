# HANDOFF — on_device_translation

iOS 26 以降の Apple Translation と NLLanguageRecognizer を Flutter から使うプラグイン。
issue: mizou-co-jp/tasks#443。リポジトリ mizou-co-jp/on_device_translation（private）、作業枝 `dev`。
**pub.dev への公開とリポジトリの公開化はしていない**（利用者の判断待ち）。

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

## 確認済み（2026-12-12）

- `fvm flutter analyze` 0 件、`fvm flutter test` 9 本通過、`fvm flutter pub publish --dry-run` 警告 0
- example の `flutter build ios --simulator --no-codesign` が SPM で成功
- CocoaPods でも成功（作業用の複製で SPM を切り、example の pbxproj から SPM とプラグインフォルダの参照を外してビルド。
  Podfile.lock に on_device_translation 0.1.0、framework に OnDeviceTranslation の記号 56 個）

## 実機・シミュレータで確かめていないこと（要確認）

- **実際の翻訳・ダウンロードの動作は一度も動かしていない**（シミュレータを起動しない指示のため）。型検査とビルドのみ。
- 裏の UIHostingController からシステムのダウンロードシートが本当に出るか、断ったときの戻り値・例外が README の記述どおりか。
- シートを閉じたときに `.translationTask` の処理が終わらず future が返らない可能性（外す処理は処理の終了時と取り消し時だけ）。
- `translateStream` の取り消しで翻訳が止まるか。
- iOS 26.4 以上での strategy の効き目。

## 次にやること

1. 実機（iOS 26）で example を動かし、上の未確認点を潰す（特にダウンロードシートとキャンセル）。
2. 問題なければ main に合流し、公開するか利用者に確認（pub.dev のアカウント・publisher、リポジトリの公開化）。
