import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

/// Six boxes for a 6-digit email code.
///
/// One real (invisible) [TextField] sits on top of the boxes, so typing,
/// pasting a whole code, the keyboard's one-time-code suggestion and screen
/// readers all work as with a normal field. Only digits are accepted.
class OtpCodeField extends StatefulWidget {
  const OtpCodeField({
    super.key,
    required this.controller,
    this.length = 6,
    this.onCompleted,
    this.enabled = true,
    this.hasError = false,
    this.autofocus = true,
  });

  final TextEditingController controller;
  final int length;
  final ValueChanged<String>? onCompleted;
  final bool enabled;
  final bool hasError;
  final bool autofocus;

  @override
  State<OtpCodeField> createState() => _OtpCodeFieldState();
}

class _OtpCodeFieldState extends State<OtpCodeField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    _focus.addListener(_changed);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _focus.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    final text = widget.controller.text;
    if (text.length == widget.length && _focus.hasFocus) {
      widget.onCompleted?.call(text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.controller.text;
    final colors = context.colors;
    final palette = context.palette;
    final active = _focus.hasFocus
        ? text.length.clamp(0, widget.length - 1)
        : -1;

    Widget box(int i) {
      final filled = i < text.length;
      final isActive = i == active;
      final border = widget.hasError
          ? colors.error
          : isActive
          ? colors.primary
          : filled
          ? colors.primary.withValues(alpha: 0.5)
          : colors.outlineVariant;
      return Expanded(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 58,
          margin: EdgeInsets.only(right: i == widget.length - 1 ? 0 : 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: filled
                ? colors.primary.withValues(alpha: 0.06)
                : palette.surfaceAlt,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border, width: isActive ? 2 : 1.2),
          ),
          child: Text(
            filled ? text[i] : '',
            style: context.text.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: widget.enabled ? null : palette.muted,
            ),
          ),
        ),
      );
    }

    return Semantics(
      label: 'Verification code, ${widget.length} digits',
      child: Stack(
        alignment: Alignment.center,
        children: [
          Row(children: [for (var i = 0; i < widget.length; i++) box(i)]),
          // The real input, invisible but covering the boxes so a tap
          // anywhere focuses it.
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              child: TextField(
                key: const Key('otp-input'),
                controller: widget.controller,
                focusNode: _focus,
                enabled: widget.enabled,
                autofocus: widget.autofocus,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.oneTimeCode],
                maxLength: widget.length,
                showCursor: false,
                enableInteractiveSelection: false,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(widget.length),
                ],
                decoration: const InputDecoration(
                  counterText: '',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
