import 'package:material_ui/material_ui.dart';

/// Scrollable body for one tab of the trip workspace.
///
/// The workspace uses a [NestedScrollView] with a collapsing header; each
/// tab must inject the header's overlap so content is not hidden behind it.
class WorkspaceTab extends StatelessWidget {
  const WorkspaceTab({
    super.key,
    required this.storageKey,
    required this.slivers,
  });

  final String storageKey;
  final List<Widget> slivers;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      bottom: false,
      child: Builder(
        builder: (context) => CustomScrollView(
          key: PageStorageKey<String>(storageKey),
          slivers: [
            SliverOverlapInjector(
              handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
            ),
            ...slivers,
            // Room for the floating action button.
            const SliverToBoxAdapter(child: SizedBox(height: 110)),
          ],
        ),
      ),
    );
  }
}
