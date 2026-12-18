import 'package:material_ui/material_ui.dart';

/// Scrollable body for a [Form].
///
/// Use this instead of a [ListView] inside forms. A ListView builds its
/// children lazily, so fields scrolled far off screen are unmounted and
/// `FormState.validate()` silently skips them: on a small phone a user who
/// scrolls down to the submit button could save a form with an empty
/// required field. This view keeps every field mounted, so validation always
/// covers the whole form.
class FormScrollView extends StatelessWidget {
  const FormScrollView({
    super.key,
    required this.children,
    this.padding,
    this.keyboardDismissBehavior = ScrollViewKeyboardDismissBehavior.manual,
  });

  final List<Widget> children;
  final EdgeInsetsGeometry? padding;
  final ScrollViewKeyboardDismissBehavior keyboardDismissBehavior;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: padding,
      keyboardDismissBehavior: keyboardDismissBehavior,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}
