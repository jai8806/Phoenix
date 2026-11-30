import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/tokens.dart';
import '../../data/app_update.dart';

/// "A new version is available" card with a one-tap download of the APK.
class UpdateBanner extends ConsumerWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final update = ref.watch(appUpdateProvider).value;
    if (update == null) return const SizedBox.shrink();
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Card(
      color: c.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.system_update, color: c.onPrimaryContainer),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Text('Phoenix ${update.version} is available',
                  style: t.titleSmall?.copyWith(color: c.onPrimaryContainer)),
            ),
          ]),
          if (update.notes.isNotEmpty) ...[
            const SizedBox(height: Space.xs),
            Text(update.notes, style: t.bodySmall?.copyWith(color: c.onPrimaryContainer)),
          ],
          const SizedBox(height: Space.sm),
          Text('Tap Update, open the downloaded file and tap Install. Your account and data stay.',
              style: t.bodySmall?.copyWith(color: c.onPrimaryContainer)),
          const SizedBox(height: Space.sm),
          FilledButton.icon(
            onPressed: () => launchUrl(Uri.parse(update.apkUrl), mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.download),
            label: const Text('Update'),
          ),
        ]),
      ),
    );
  }
}
