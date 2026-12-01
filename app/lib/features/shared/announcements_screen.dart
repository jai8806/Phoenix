import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/tokens.dart';
import '../../data/models/comms.dart';
import '../../data/providers.dart';
import '../../data/unit_repository.dart';
import 'widgets.dart';

/// Unit announcements. Cadets read them; admins can post.
class AnnouncementsScreen extends ConsumerWidget {
  const AnnouncementsScreen({super.key, required this.editable});

  final bool editable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = [...ref.watch(announcementsProvider)]
      ..sort((a, b) => a.pinned == b.pinned ? b.createdAt.compareTo(a.createdAt) : (a.pinned ? -1 : 1));
    final now = ref.watch(clockProvider)();

    final body = PageBody(children: [
      if (editable)
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: () => showDialog<void>(context: context, builder: (_) => const _ComposeDialog()),
            icon: const Icon(Icons.campaign_outlined),
            label: const Text('Post announcement'),
          ),
        ),
      const SizedBox(height: Space.md),
      if (items.isEmpty)
        const EmptyState(icon: Icons.campaign_outlined, title: 'No announcements yet',
            message: 'Posts from your CSUO / SUO and senior cadets will appear here.')
      else
        ListCard(children: [
          for (final a in items)
            AnnouncementTile(
              a,
              now: now,
              menu: editable
                  ? PopupMenuButton<String>(
                      key: ValueKey('notice-menu-${a.id}'),
                      tooltip: 'Edit or delete',
                      icon: const Icon(Icons.more_vert, size: 20),
                      onSelected: (v) => v == 'edit'
                          ? showDialog<void>(context: context, builder: (_) => _ComposeDialog(existing: a))
                          : _delete(context, ref, a),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: ListTile(leading: Icon(Icons.edit_outlined), title: Text('Edit'))),
                        PopupMenuItem(value: 'delete', child: ListTile(leading: Icon(Icons.delete_outline), title: Text('Delete'))),
                      ],
                    )
                  : null,
            ),
        ]),
    ]);

    return editable ? body : Scaffold(appBar: AppBar(title: const Text('Announcements')), body: body);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, Announcement a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this announcement?'),
        content: Text('"${a.title}" will be removed for everyone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(announcementsProvider.notifier).remove(a.id);
      messenger.showSnackBar(const SnackBar(content: Text('Announcement deleted.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e is UnitDataFailure ? e.message : "Couldn't delete it. Try again.")));
    }
  }
}

class _ComposeDialog extends ConsumerStatefulWidget {
  const _ComposeDialog({this.existing});

  /// Editing this notice; null posts a new one.
  final Announcement? existing;

  @override
  ConsumerState<_ComposeDialog> createState() => _ComposeDialogState();
}

class _ComposeDialogState extends ConsumerState<_ComposeDialog> {
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _body = TextEditingController(text: widget.existing?.body ?? '');
  late bool _pinned = widget.existing?.pinned ?? false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  bool _busy = false;

  Future<void> _post() async {
    if (_title.text.trim().isEmpty || _body.text.trim().isEmpty) {
      setState(() => _error = 'Add both a title and a message');
      return;
    }
    final me = ref.read(authControllerProvider);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final notices = ref.read(announcementsProvider.notifier);
      final old = widget.existing;
      if (old != null) {
        await notices.edit(old, title: _title.text.trim(), body: _body.text.trim(), pinned: _pinned);
      } else {
        await notices.post(
          title: _title.text.trim(),
          body: _body.text.trim(),
          author: me?.displayName ?? 'Unit',
          pinned: _pinned,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = e is UnitDataFailure ? e.message : 'Couldn\'t post. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'Post announcement' : 'Edit announcement'),
      content: SizedBox(
        width: 480,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: _title, autofocus: true, decoration: const InputDecoration(labelText: 'Title')),
          const SizedBox(height: Space.md),
          TextField(
            controller: _body,
            minLines: 3,
            maxLines: 6,
            decoration: InputDecoration(labelText: 'Message', errorText: _error),
          ),
          const SizedBox(height: Space.sm),
          CheckboxListTile(
            value: _pinned,
            onChanged: (v) => setState(() => _pinned = v ?? false),
            title: const Text('Pin to the top'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          onPressed: _busy ? null : _post,
          child: Text(widget.existing == null ? 'Post announcement' : 'Save changes'),
        ),
      ],
    );
  }
}
