import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/downloads.dart';
import '../core/theme.dart';

/// Petite flèche de téléchargement : un toucher lance le téléchargement, puis elle montre l'avancement.
/// Les fichiers se retrouvent dans la bibliothèque, avec les autres téléchargements.
class DlArrow extends ConsumerWidget {
  const DlArrow({
    super.key,
    required this.id,
    required this.title,
    required this.url,
    required this.fileName,
    this.size = 0,
    this.poster,
  });

  final String id, title, url, fileName;
  final int size;
  final String? poster;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final it = ref.watch(downloadsProvider).where((e) => e.id == id).firstOrNull;
    final n = ref.read(downloadsProvider.notifier);
    if (it == null) {
      return IconButton(
        tooltip: 'Télécharger',
        icon: const Icon(Icons.download_rounded),
        color: kRed,
        onPressed: () => n.start(DownloadItem(
          id: id,
          title: title,
          url: url,
          fileName: fileName,
          totalBytes: size,
          poster: poster,
        )),
      );
    }
    switch (it.status) {
      case DlStatus.done:
        return const Padding(
          padding: EdgeInsets.all(12),
          child: Icon(Icons.check_circle, color: Colors.green),
        );
      case DlStatus.downloading:
      case DlStatus.queued:
        return Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(value: it.progress > 0 ? it.progress : null, strokeWidth: 3, color: kRed),
          ),
        );
      case DlStatus.paused:
      case DlStatus.error:
        return IconButton(
          tooltip: 'Reprendre',
          icon: const Icon(Icons.refresh),
          onPressed: () => n.resume(id),
        );
    }
  }
}
