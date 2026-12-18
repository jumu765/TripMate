import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../data/explore_models.dart';
import '../data/explore_providers.dart';
import '../explore_strings.dart';

/// Bangla script needs a little more line height than Latin text.
TextStyle? exploreTextStyle(TextStyle? base, ExploreLang lang) =>
    lang == ExploreLang.bn ? base?.copyWith(height: 1.65) : base;

/// [ English | বাংলা ] switch for destination content.
class ExploreLanguageSelector extends ConsumerWidget {
  const ExploreLanguageSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(exploreLanguageProvider);
    final s = ExploreStrings.of(lang);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: s.languageLabel,
          child: SegmentedButton<ExploreLang>(
            key: const Key('explore-language-selector'),
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: ExploreLang.en,
                label: Text('English', key: Key('explore-lang-en')),
              ),
              ButtonSegment(
                value: ExploreLang.bn,
                label: Text('বাংলা', key: Key('explore-lang-bn')),
              ),
            ],
            selected: {lang},
            onSelectionChanged: (v) =>
                ref.read(exploreLanguageProvider.notifier).set(v.first),
          ),
        ),
        if (lang == ExploreLang.bn) ...[
          const SizedBox(height: 8),
          Text(
            s.translationNote,
            key: const Key('explore-translation-note'),
            style: exploreTextStyle(
              context.text.labelSmall?.copyWith(color: context.palette.muted),
              lang,
            ),
          ),
        ],
      ],
    );
  }
}

/// [text] in the selected language, or a clear "not available in Bangla"
/// message when the translation is missing (never the other language).
class ExploreLocalizedText extends StatelessWidget {
  const ExploreLocalizedText(
    this.text, {
    super.key,
    required this.lang,
    this.style,
    this.maxLines,
  });

  final String? text;
  final ExploreLang lang;
  final TextStyle? style;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final t = text;
    if (t == null) return ExploreUnavailable(lang: lang);
    return Text(
      t,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: exploreTextStyle(style ?? context.text.bodyMedium, lang),
    );
  }
}

class ExploreUnavailable extends StatelessWidget {
  const ExploreUnavailable({super.key, required this.lang});
  final ExploreLang lang;

  @override
  Widget build(BuildContext context) {
    return Text(
      ExploreStrings.of(lang).unavailable,
      key: const Key('explore-translation-unavailable'),
      style: exploreTextStyle(
        context.text.bodyMedium?.copyWith(
          color: context.palette.muted,
          fontStyle: FontStyle.italic,
        ),
        lang,
      ),
    );
  }
}
