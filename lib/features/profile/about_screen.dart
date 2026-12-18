import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/brand.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('About')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
        children: [
          const Center(child: TripMateLogo(size: 80)),
          const SizedBox(height: 12),
          const Center(child: TripMateWordmark(size: 32)),
          const SizedBox(height: 4),
          Center(
            child: Text(
              'Version 0.1.0 (UI preview)',
              style: context.text.bodySmall?.copyWith(
                color: context.palette.muted,
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'TripMate helps friends plan trips together: one shared itinerary, '
            'a clear member list, and fair expense splitting with simple '
            'settle-up suggestions.',
            textAlign: TextAlign.center,
            style: context.text.bodyLarge,
          ),
          const SizedBox(height: 16),
          Text(
            'This build uses sample data on the device. Accounts, sync and '
            'notifications will arrive with the backend.',
            textAlign: TextAlign.center,
            style: context.text.bodySmall?.copyWith(
              color: context.palette.muted,
            ),
          ),
          const SizedBox(height: 24),
          ListTile(
            title: const Text('Privacy policy'),
            onTap: () => context.push(AppRoutes.privacy),
          ),
          ListTile(
            title: const Text('Terms of service'),
            onTap: () => context.push(AppRoutes.terms),
          ),
          ListTile(
            title: const Text('Open-source licences'),
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'TripMate',
              applicationVersion: '0.1.0',
            ),
          ),
        ],
      ),
    );
  }
}
