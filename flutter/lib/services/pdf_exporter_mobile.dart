import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Exporte nativement le PDF sur Android & iOS (téléchargement + feuille native Partager / WhatsApp / Imprimer).
class WeerWiPdfExporter {
  static Future<bool> downloadOrSharePdf({
    required String url,
    required String filename,
    String shareSubject = 'WeerWi — Horaires de Prière',
  }) async {
    try {
      final resp = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 20));
      if (resp.statusCode != 200 || resp.bodyBytes.isEmpty) {
        return false;
      }
      final dir = await getTemporaryDirectory();
      final safeName = filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final file = File('${dir.path}/$safeName');
      await file.writeAsBytes(resp.bodyBytes, flush: true);
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'application/pdf', name: safeName)],
        subject: shareSubject,
        text: shareSubject,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openExternalUrl(String url) async {
    try {
      await Share.share(url);
      return true;
    } catch (_) {
      return false;
    }
  }
}
