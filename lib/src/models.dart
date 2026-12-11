/// Whether a language pair can be translated on this device
/// (`LanguageAvailability.Status`).
enum LanguageStatus {
  /// The pair is supported and its data is on the device; translation works
  /// offline right away.
  installed,

  /// The pair is supported but its data must be downloaded first
  /// (see `OnDeviceTranslation.prepare`).
  supported,

  /// The pair cannot be translated.
  unsupported;

  /// Whether the pair can be translated at all (installed or downloadable).
  bool get isSupported => this != unsupported;
}
