import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/widgets/states.dart';
import 'routes.dart';

/// Fallback for unknown routes or records that no longer exist.
class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({
    super.key,
    this.location,
    this.title = 'Page not found',
    this.message,
  });

  final String? location;
  final String title;
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: EmptyState(
        icon: LucideIcons.mapPinned,
        title: title,
        message:
            message ??
            "We couldn't find ${location ?? 'this page'}. It may have been "
                'moved or deleted.',
        actionLabel: 'Go to Home',
        onAction: () => context.go(AppRoutes.home),
      ),
    );
  }
}
