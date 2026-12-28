import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

/// Injected in tests; the default opens the Android share sheet.
typedef FileShareCallback = Future<void> Function({
  required String path,
  required String subject,
  required String text,
  String? mimeType,
});

Future<void> shareGeneratedFile({
  required String path,
  required String subject,
  required String text,
  String? mimeType,
}) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(path, name: p.basename(path), mimeType: mimeType)],
      subject: subject,
      text: text,
    ),
  );
}

/// A backup, CSV export or other file written into app storage.
class GeneratedFile {
  const GeneratedFile({
    required this.path,
    required this.fileName,
    required this.createdAt,
    required this.sizeBytes,
  });

  final String path;
  final String fileName;
  final DateTime createdAt;
  final int sizeBytes;

  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    final kb = sizeBytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(kb < 10 ? 1 : 0)} KB';
    return '${(kb / 1024).toStringAsFixed(1)} MB';
  }
}
