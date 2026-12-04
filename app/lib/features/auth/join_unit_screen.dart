import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/tokens.dart';
import '../../data/auth_repository.dart';
import '../../data/models/sign_up_roster.dart';
import '../../data/providers.dart';
import '../shared/ncc_logo.dart';

/// Shown to signed-in users who don't belong to a unit yet: enter the unit
/// code, then pick your own name from the nominal roll. Members who joined
/// before the roll was loaded go straight to picking their name.
class JoinUnitScreen extends ConsumerStatefulWidget {
  const JoinUnitScreen({super.key});

  @override
  ConsumerState<JoinUnitScreen> createState() => _JoinUnitScreenState();
}

class _JoinUnitScreenState extends ConsumerState<JoinUnitScreen> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  /// The code that opened the list; null for a member already in the unit.
  String? _usedCode;
  List<RosterChoice>? _choices;
  String _query = '';

  @override
  void initState() {
    super.initState();
    final user = ref.read(authControllerProvider);
    if (user != null && user.needsRoster) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _load(null));
    }
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() task) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await task();
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Something went wrong. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load(String? code) => _run(() async {
        final choices = await ref.read(authRepositoryProvider).rosterChoices(code: code);
        if (choices.isEmpty && code != null) {
          // A unit without a nominal roll: the code alone is enough.
          await ref.read(authControllerProvider.notifier).joinUnit(code);
          return;
        }
        if (mounted) {
          setState(() {
            _usedCode = code;
            _choices = choices;
          });
        }
      });

  void _next() {
    final code = _code.text.trim();
    if (code.isEmpty) {
      setState(() => _error = 'Enter the unit code your CSUO / SUO shared.');
      return;
    }
    _load(code);
  }

  Future<void> _pick(RosterChoice choice) async {
    final rank = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _ConfirmSheet(choice: choice),
    );
    if (rank == null || !mounted) return;
    await _run(() => ref
        .read(authControllerProvider.notifier)
        .claimRoster(code: _usedCode, entryId: choice.id, rank: rank.isEmpty ? null : rank));
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final choices = _choices;
    final signOut = TextButton(
      onPressed: _busy ? null : () => ref.read(authControllerProvider.notifier).signOut(),
      child: const Text('Sign out'),
    );

    if (choices == null) {
      final waiting = user?.needsRoster ?? false;
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Space.xl),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: waiting
                    ? Column(mainAxisSize: MainAxisSize.min, children: [
                        if (_error == null) const CircularProgressIndicator() else ...[
                          Text(_error!, textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: c.error)),
                          const SizedBox(height: Space.lg),
                          FilledButton(onPressed: _busy ? null : () => _load(null), child: const Text('Try again')),
                        ],
                        const SizedBox(height: Space.lg),
                        signOut,
                      ])
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        const Align(alignment: Alignment.centerLeft, child: NccLogo(height: 72)),
                        const SizedBox(height: Space.md),
                        Text('Join your unit', style: t.headlineSmall),
                        const SizedBox(height: Space.xs),
                        Text(
                          'Welcome${user == null ? '' : ', ${user.firstName}'}. Enter the 8-character code your CSUO / SUO '
                          'or senior cadet shared. Next, you pick your name from the nominal roll.',
                          style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
                        ),
                        const SizedBox(height: Space.xl),
                        TextField(
                          controller: _code,
                          autofocus: true,
                          textCapitalization: TextCapitalization.characters,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
                            LengthLimitingTextInputFormatter(12),
                          ],
                          decoration: InputDecoration(labelText: 'Unit code', errorText: _error),
                          onSubmitted: (_) => _busy ? null : _next(),
                        ),
                        const SizedBox(height: Space.lg),
                        FilledButton(onPressed: _busy ? null : _next, child: Text(_busy ? 'Checking…' : 'Next')),
                        const SizedBox(height: Space.sm),
                        signOut,
                      ]),
              ),
            ),
          ),
        ),
      );
    }

    final groups = groupChoices(choices, _query);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pick your name'),
        leading: _usedCode == null
            ? null
            : IconButton(
                tooltip: 'Back',
                icon: const Icon(Icons.arrow_back),
                onPressed: _busy ? null : () => setState(() => _choices = null),
              ),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.xl, Space.sm, Space.xl, Space.sm),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(
                    user?.needsRoster ?? false
                        ? 'Phoenix is now only for cadets on the NCC RVCE nominal roll. Find your name and tap it once.'
                        : 'Find your name on the NCC RVCE nominal roll and tap it. Your year, SD / SW and rank are filled in for you.',
                    style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
                  ),
                  const SizedBox(height: Space.md),
                  TextField(
                    autofocus: true,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: const InputDecoration(labelText: 'Search your name', prefixIcon: Icon(Icons.search)),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: Space.sm),
                    Text(_error!, style: t.bodyMedium?.copyWith(color: c.error)),
                  ],
                ]),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.xl),
                  children: [
                    if (groups.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(Space.xl),
                        child: Text(
                          choices.isEmpty ? 'Every name has been picked.' : 'No name matches "$_query".',
                          textAlign: TextAlign.center,
                          style: t.bodyLarge,
                        ),
                      ),
                    for (final (year, list) in groups) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(Space.sm, Space.lg, Space.sm, Space.xs),
                        child: Text(
                          year == null ? 'OTHERS' : '${ordinalYear(year).toUpperCase()} YEAR',
                          style: t.labelLarge?.copyWith(color: c.onSurfaceVariant, letterSpacing: 1.2),
                        ),
                      ),
                      Card(
                        margin: EdgeInsets.zero,
                        child: Column(children: [
                          for (final ch in list)
                            ListTile(
                              key: ValueKey('roster-${ch.id}'),
                              enabled: !_busy,
                              title: Text(ch.fullName),
                              subtitle: Text(ch.subtitle),
                              trailing: ch.rank == null
                                  ? const Icon(Icons.chevron_right)
                                  : Chip(label: Text(ch.rank!), visualDensity: VisualDensity.compact),
                              onTap: () => _pick(ch),
                            ),
                        ]),
                      ),
                    ],
                    const SizedBox(height: Space.lg),
                    Text(
                      "Name not on the list? If you made two Phoenix accounts, your name is already linked to the other one: "
                      "sign out and sign in with that email. Otherwise ask your CSUO / SUO. They can add names and fix wrong picks.",
                      textAlign: TextAlign.center,
                      style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                    ),
                    Center(child: signOut),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// "Is this you?" — and a 3rd year without an appointment picks a rank.
/// Pops the chosen rank ('' for none) or null if cancelled.
class _ConfirmSheet extends StatefulWidget {
  const _ConfirmSheet({required this.choice});

  final RosterChoice choice;

  @override
  State<_ConfirmSheet> createState() => _ConfirmSheetState();
}

class _ConfirmSheetState extends State<_ConfirmSheet> {
  String? _rank;

  @override
  Widget build(BuildContext context) {
    final ch = widget.choice;
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final ready = !ch.picksRank || _rank != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Is this you?', style: t.titleLarge),
        const SizedBox(height: Space.md),
        Text(ch.rank == null ? ch.fullName : '${ch.rank} ${ch.fullName}', style: t.titleMedium),
        Text(ch.subtitle, style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
        if (ch.picksRank) ...[
          const SizedBox(height: Space.lg),
          Text('Your rank', style: t.labelLarge),
          const SizedBox(height: Space.sm),
          Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
            for (final r in thirdYearRanks)
              ChoiceChip(label: Text(r), selected: _rank == r, onSelected: (_) => setState(() => _rank = r)),
          ]),
        ],
        const SizedBox(height: Space.md),
        Text(
          'You can only pick once. Only pick your own name.',
          style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
        ),
        const SizedBox(height: Space.lg),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Not me'))),
          const SizedBox(width: Space.md),
          Expanded(
            child: FilledButton(
              onPressed: ready ? () => Navigator.pop(context, _rank ?? '') : null,
              child: const Text("Yes, that's me"),
            ),
          ),
        ]),
      ]),
    );
  }
}
