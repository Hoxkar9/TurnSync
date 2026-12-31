import '../core/lab.dart';
import 'lab_page.dart';
import 'account.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../core/organization.dart';
import '../core/strings.dart';
import 'menu.dart';

class Access extends StatelessWidget {
  const Access({
    super.key,
    required this.directory,
    required this.changeLanguage,
  });
  final Directory directory;
  final ValueChanged<Locale> changeLanguage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        actions: [
          TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: theme.colorScheme.surface,
            ),
            onPressed: () =>
                changeLanguage(Locale(context.spanish ? 'en' : 'es')),
            icon: const Icon(Icons.language),
            label: Text(context.spanish ? 'English' : 'Español'),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary,
                      borderRadius: BorderRadius.circular(32),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Icon(
                        Icons.event_available_rounded,
                        size: 72,
                        color: theme.colorScheme.surface,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'TurnSync',
                    style: theme.textTheme.displayMedium!.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -2,
                      color: theme.colorScheme.surface,
                    ),
                  ),
                  const SizedBox(height: 40),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              width: 40,
                              height: 5,
                              color: theme.colorScheme.secondary,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            context.welcome,
                            style: theme.textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 24),
                          if (offlineLab) ...[
                            FilledButton.icon(
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const LabPage(),
                                ),
                              ),
                              icon: const Icon(Icons.science_outlined),
                              label: Text(
                                context.tr('Laboratorio local', 'Local lab'),
                              ),
                            ),
                            const SizedBox(height: 12),
                          ] else if (Firebase.apps.isNotEmpty) ...[
                            FilledButton.icon(
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const AccountPage(),
                                ),
                              ),
                              icon: const Icon(Icons.lock_outline),
                              label: Text(context.login),
                            ),
                            const SizedBox(height: 12),
                          ],
                          FilledButton.icon(
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => Login(directory: directory),
                              ),
                            ),
                            icon: const Icon(Icons.arrow_forward),
                            label: Text(
                              !offlineLab && Firebase.apps.isEmpty
                                  ? context.login
                                  : context.tr(
                                      'Abrir demo local',
                                      'Open local demo',
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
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

class Login extends StatefulWidget {
  const Login({super.key, required this.directory});
  final Directory directory;

  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  late Future<List<Membership>> memberships = widget.directory.memberships(
    'demo',
  );
  int selected = 0;
  String role = 'demo';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.login)),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: FutureBuilder(
                  future: memberships,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final items = snapshot.data;
                    if (items == null || items.isEmpty) {
                      return Text(context.placeholder);
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          context.account,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Text(context.notice),
                        DropdownButton<String>(
                          isExpanded: true,
                          value: role,
                          items: [
                            DropdownMenuItem(
                              value: 'demo',
                              child: Text(
                                context.tr('Trabajador · 101', 'Worker · 101'),
                              ),
                            ),
                            DropdownMenuItem(
                              value: 'second',
                              child: Text(
                                context.tr('Trabajador · 102', 'Worker · 102'),
                              ),
                            ),
                            DropdownMenuItem(
                              value: 'manager',
                              child: Text(
                                context.tr('Gestión · 101', 'Management · 101'),
                              ),
                            ),
                          ],
                          onChanged: (value) => setState(() {
                            role = value!;
                            memberships = widget.directory.memberships(role);
                          }),
                        ),
                        const SizedBox(height: 20),
                        for (final (index, item) in items.indexed)
                          RadioListTile<int>(
                            contentPadding: EdgeInsets.zero,
                            value: index,
                            groupValue: selected,
                            onChanged: (value) =>
                                setState(() => selected = value!),
                            title: Text(item.company.name),
                            subtitle: Text(
                              '${item.site.name} · ${item.category.code}',
                            ),
                          ),
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => MainMenu(
                                member: items[selected],
                                scopes: items,
                              ),
                            ),
                          ),
                          child: Text(context.enter),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
