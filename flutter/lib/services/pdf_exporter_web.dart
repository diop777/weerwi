// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;

/// Exporte / télécharge un fichier PDF sur navigateur Web.
class WeerWiPdfExporter {
  static Future<bool> downloadOrSharePdf({
    required String url,
    required String filename,
    String shareSubject = 'WeerWi — Horaires de Prière',
  }) async {
    try {
      final anchor = html.AnchorElement(href: url)
        ..setAttribute('download', filename)
        ..target = '_blank';
      html.document.body?.append(anchor);
      anchor.click();
      anchor.remove();
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openExternalUrl(String url) async {
    try {
      html.window.open(url, '_blank');
      return true;
    } catch (_) {
      return false;
    }
  }
}
