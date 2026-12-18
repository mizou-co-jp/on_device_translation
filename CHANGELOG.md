## 0.1.2

- README: add an overview, a quick start and a platform support table.

## 0.1.1

- Shorten the pubspec description and document the remaining public API.

## 0.1.0

First release (iOS 26+).

- `supportedLanguages`, `languageStatus`, `languageStatusForText`
- `prepare` for language data downloads with the system sheet
- `translate`, `translateBatch`, `translateStream`, with automatic source
  identification and `downloadIfNeeded`
- `detectLanguage` with candidates, hints and constraints
- `TranslationStrategy` (iOS 26.4+)
- Typed exceptions
