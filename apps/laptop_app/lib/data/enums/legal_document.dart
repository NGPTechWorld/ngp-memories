/// The legal pages Settings links to. Their texts are markdown assets, one per language.
enum LegalDocument {
  privacy('privacy'),
  terms('terms');

  const LegalDocument(this.fileStem);

  final String fileStem;

  static String assetPath(LegalDocument document, String languageCode) =>
      'assets/legal/${document.fileStem}_$languageCode.md';
}
