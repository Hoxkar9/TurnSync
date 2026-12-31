import '../core/lab.dart';
import 'lab_page.dart';
import '../core/roster.dart';
import 'calendar.dart';
import 'imports.dart';
import 'package:flutter/material.dart';

import '../core/organization.dart';
import '../core/strings.dart';

extension on Section {
  IconData get icon => switch (this) {
    Section.roster => Icons.calendar_month_outlined,
    Section.swaps => Icons.swap_horiz_rounded,
    Section.desturnes => Icons.event_busy_outlined,
    Section.leave => Icons.beach_access_outlined,
    Section.agreement => Icons.description_outlined,
    Section.alerts => Icons.notifications_none_rounded,
    Section.settings => Icons.settings_outlined,
  };
}

class MainMenu extends StatelessWidget {
  const MainMenu({super.key, required this.member, required this.scopes});
  final Membership member;
  final List<Membership> scopes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('TurnSync'),
        actions: [
          IconButton(
            tooltip: context.logout,
            onPressed: () =>
                Navigator.popUntil(context, (route) => route.isFirst),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${member.company.name} · ${member.site.name}',
                    style: theme.textTheme.titleMedium!.copyWith(
                      color: theme.colorScheme.secondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    context.menu,
                    style: theme.textTheme.headlineMedium!.copyWith(
                      color: theme.colorScheme.surface,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 24),
                  LayoutBuilder(
                    builder: (context, box) {
                      final columns = (box.maxWidth / 300).floor().clamp(1, 3);
                      final width =
                          (box.maxWidth - 12 * (columns - 1)) / columns;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          if (member.manager)
                            SizedBox(
                              width: width,
                              child: FilledButton.icon(
                                icon: const Icon(Icons.upload_file),
                                label: Text(
                                  context.tr(
                                    'Importar cuadrantes',
                                    'Import schedules',
                                  ),
                                ),
                                onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ImportPage(
                                      member,
                                      scopes.where((m) => m.manager).toList(),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          for (final section in Section.values)
                            SizedBox(
                              width: width,
                              child: Card(
                                clipBehavior: Clip.antiAlias,
                                child: ListTile(
                                  minTileHeight: 82,
                                  leading: Icon(
                                    section.icon,
                                    color: theme.colorScheme.primary,
                                  ),
                                  title: Text(context.label(section)),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => section == Section.roster
                                          ? CalendarPage(member)
                                          : SectionPage(section: section),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SectionPage extends StatelessWidget {
  const SectionPage({super.key, required this.section});
  final Section section;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.label(section))),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    section.icon,
                    size: 48,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  if (offlineLab && section == Section.swaps) ...[
                    Text(
                      context.tr(
                        'Abre tu perfil del laboratorio para intercambiar jornadas definitivas. Los datos de la demo se mantienen separados.',
                        'Open your lab profile to swap published shifts. Demo data stays separate.',
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const LabPage()),
                      ),
                      child: Text(context.tr('Laboratorio local', 'Local lab')),
                    ),
                  ] else
                    Text(context.placeholder, textAlign: TextAlign.center),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
