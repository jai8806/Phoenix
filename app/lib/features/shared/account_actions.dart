import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../../data/unit_repository.dart';

/// Asks the member to confirm, then deletes their own account and signs out.
Future<void> confirmDeleteAccount(BuildContext context, WidgetRef ref) async {
  final repo = ref.read(unitRepositoryProvider);
  if (repo == null) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sample mode has no account to delete.')));
    return;
  }
  final ok = await showDialog<bool>(context: context, builder: (_) => const _DeleteDialog());
  if (ok != true || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await repo.deleteMyAccount();
    await ref.read(authControllerProvider.notifier).signOut();
    messenger.showSnackBar(const SnackBar(content: Text('Your account has been deleted.')));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e is UnitDataFailure ? e.message : "Couldn't delete your account: $e")));
  }
}

class _DeleteDialog extends StatefulWidget {
  const _DeleteDialog();

  @override
  State<_DeleteDialog> createState() => _DeleteDialogState();
}

class _DeleteDialogState extends State<_DeleteDialog> {
  final _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final ready = _typed.text.trim().toUpperCase() == 'DELETE';
    return AlertDialog(
      icon: Icon(Icons.warning_amber_rounded, color: c.error),
      title: const Text('Delete your account?'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Your Phoenix account, profile, practice progress and training diary are deleted for good. '
            'Attendance, reports and notices stay with the unit; anonymous queries were never linked to you and stay anonymous.\n\n'
            'You can sign up again later with the same email.'),
        const SizedBox(height: 12),
        TextField(
          controller: _typed,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'Type DELETE to confirm'),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: c.error, foregroundColor: c.onError),
          onPressed: ready ? () => Navigator.pop(context, true) : null,
          child: const Text('Delete account'),
        ),
      ],
    );
  }
}
