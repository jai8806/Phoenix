import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/tokens.dart';

/// The Android app, published with the website by the release script.
const androidApkUrl = 'https://phoenix-rvce.vercel.app/app/Phoenix.apk';

/// On the website only: how to get Phoenix on Android (APK) and on an iPhone
/// (Add to Home Screen, which installs it like an app).
class GetTheAppCard extends StatelessWidget {
  const GetTheAppCard({super.key, this.force = false});

  /// Show it outside the website too (for tests and previews).
  final bool force;

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb && !force) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.install_mobile, color: c.primary),
            const SizedBox(width: Space.sm),
            Expanded(child: Text('Get the Phoenix app', style: t.titleMedium)),
          ]),
          const SizedBox(height: Space.xs),
          Text('Same account and data as this website.', style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
          const SizedBox(height: Space.md),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => launchUrl(Uri.parse(androidApkUrl), mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.android),
                label: const Text('Android'),
              ),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: () => showIphoneSteps(context),
                icon: const Icon(Icons.phone_iphone),
                label: const Text('iPhone'),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

Future<void> showIphoneSteps(BuildContext context) => showDialog<void>(
      context: context,
      builder: (ctx) {
        final t = Theme.of(ctx).textTheme;
        Widget step(int n, IconData icon, String text) => Padding(
              padding: const EdgeInsets.only(bottom: Space.md),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CircleAvatar(radius: 13, child: Text('$n', style: t.labelMedium)),
                const SizedBox(width: Space.md),
                Icon(icon, size: 20),
                const SizedBox(width: Space.sm),
                Expanded(child: Text(text, style: t.bodyMedium)),
              ]),
            );
        return AlertDialog(
          icon: const Icon(Icons.phone_iphone),
          title: const Text('Phoenix on iPhone / iPad'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            step(1, Icons.public, 'Open phoenix-rvce.vercel.app in Safari.'),
            step(2, Icons.ios_share, 'Tap the Share button (the square with an arrow).'),
            step(3, Icons.add_box_outlined, 'Tap "Add to Home Screen", then "Add". Phoenix opens full screen from its own icon.'),
            Text('Updates arrive on their own: there is nothing to reinstall.', style: t.bodySmall),
          ]),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Got it'))],
        );
      },
    );
