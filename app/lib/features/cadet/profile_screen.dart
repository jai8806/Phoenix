import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/tokens.dart';
import '../../data/providers.dart';
import '../command/nominal_roll_screen.dart';
import '../shared/account_actions.dart';
import '../shared/get_app.dart';
import '../shared/report_screens.dart';
import '../shared/widgets.dart';
import '../command/training_screens.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider);
    final record = ref.watch(myRecordProvider);
    final mode = ref.watch(themeModeProvider);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    if (user == null) return const SizedBox.shrink();

    final initials = user.fullName.split(' ').where((p) => p.isNotEmpty).take(2).map((p) => p[0]).join();

    return Scaffold(
      appBar: AppBar(title: const Text('Me')),
      body: PageBody(children: [
        Row(children: [
          CircleAvatar(
            radius: 32,
            backgroundColor: c.primaryContainer,
            child: Text(initials, style: t.titleLarge?.copyWith(color: c.onPrimaryContainer)),
          ),
          const SizedBox(width: Space.lg),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(user.displayName, style: t.titleLarge),
              Text(
                [user.role.label, if (user.wing != null) user.wing!.label, if (user.division != null) user.division!.label]
                    .join(' · '),
                style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
              ),
            ]),
          ),
        ]),
        const SizedBox(height: Space.lg),
        OutlinedButton.icon(
          onPressed: () => context.push(Routes.editProfile),
          icon: const Icon(Icons.edit_outlined),
          label: const Text('Edit profile'),
        ),
        const SectionHeader('Service record'),
        ListCard(children: [
          ListTile(title: const Text('Rank'), trailing: Text(user.rank ?? '—')),
          ListTile(title: const Text('Regimental number'), trailing: Text(user.regimentalNo ?? '—')),
          ListTile(title: const Text('Unit'), subtitle: Text(user.unitName ?? '—')),
          ListTile(title: const Text('Training year'), trailing: Text(user.trainingYear?.toString() ?? '—')),
          if (record != null) ...[
            ListTile(
              title: const Text('Attendance'),
              trailing: Text('${record.periodsAttended} / ${record.periodsHeld} periods'),
            ),
            ListTile(title: const Text('Annual Training Camp'), trailing: Text(record.campDone ? 'Attended' : 'Not yet')),
            ListTile(
              title: const Text('Certificates'),
              trailing: Text(record.certificatesHeld.isEmpty ? 'None yet' : record.certificatesHeld.join(', ')),
            ),
          ],
        ]),
        const SectionHeader('Appearance'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('System'), icon: Icon(Icons.brightness_auto)),
                ButtonSegment(value: ThemeMode.light, label: Text('Light'), icon: Icon(Icons.light_mode_outlined)),
                ButtonSegment(value: ThemeMode.dark, label: Text('Dark'), icon: Icon(Icons.dark_mode_outlined)),
              ],
              selected: {mode},
              onSelectionChanged: (s) => ref.read(themeModeProvider.notifier).set(s.first),
            ),
          ),
        ),
        const GetTheAppCard(),
        if (user.canRunTraining && !user.role.canAdminister) ...[
          const SectionHeader('Training juniors'),
          ListCard(children: [
            ListTile(
              leading: const Icon(Icons.sports_gymnastics),
              title: const Text('Start a training session'),
              subtitle: const Text('Pick the type and years, then take attendance'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => startTrainingSession(context, ref),
            ),
            ListTile(
              leading: const Icon(Icons.timeline),
              title: const Text('Training timeline'),
              subtitle: const Text('Every session so far, with turnout. Tap one to fix attendance'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TimelineScreen())),
            ),
            ListTile(
              leading: const Icon(Icons.monitor_heart_outlined),
              title: const Text('Attendance monitor'),
              subtitle: const Text('Who is falling behind at training'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AttendanceMonitorScreen())),
            ),
          ]),
        ],
        const SectionHeader('Paperwork'),
        ListCard(children: [
          ListTile(
            leading: const Icon(Icons.summarize_outlined),
            title: const Text('Event report'),
            subtitle: const Text('Answers and photos become the unit\'s Word report'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ReportsScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.table_view_outlined),
            title: const Text('Nominal roll'),
            subtitle: const Text('Pick cadets, get the roll in the unit\'s Excel format'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const NominalRollScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('Camp documents'),
            subtitle: const Text('Fill any blank AJI or camp form for the ticked cadets'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const NominalRollScreen(forCampDocs: true))),
          ),
        ]),
        const SectionHeader('Help'),
        Card(
          child: ListTile(
            leading: const Icon(Icons.shield_outlined),
            title: const Text('Ask a senior anonymously'),
            subtitle: const Text('Only the CSUO / SUO read it. Your name is never stored; the ANO does not see it.'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.askSeniors),
          ),
        ),
        const SectionHeader('Account'),
        ListCard(children: [
          if (user.role.canAdminister)
            ListTile(
              leading: const Icon(Icons.shield_outlined),
              title: const Text('Open Command Center'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go(Routes.overview),
            ),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Sign out'),
            onTap: () => ref.read(authControllerProvider.notifier).signOut(),
          ),
          ListTile(
            leading: Icon(Icons.person_remove_outlined, color: Theme.of(context).colorScheme.error),
            title: Text('Delete account', style: TextStyle(color: Theme.of(context).colorScheme.error)),
            subtitle: const Text('Remove your account and personal data from Phoenix'),
            onTap: () => confirmDeleteAccount(context, ref),
          ),
        ]),
      ]),
    );
  }
}
