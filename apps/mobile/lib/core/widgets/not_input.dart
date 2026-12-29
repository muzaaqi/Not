import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

class NotInput extends StatelessWidget {
  const NotInput({
    super.key,
    required this.label,
    this.controller,
    this.focusNode,
    this.hintText,
    this.helperText,
    this.errorText,
    this.maxLines = 1,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
    this.textInputAction,
    this.enabled = true,
  });

  final String label;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hintText;
  final String? helperText;
  final String? errorText;
  final int? maxLines;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final TextInputAction? textInputAction;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final isMultiline = maxLines == null || maxLines! > 1;
    final borderRadius = BorderRadius.circular(
      isMultiline ? NotRadius.xl2 : NotRadius.xl3,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(child: Text(label, style: textTheme.labelLarge)),
        const SizedBox(height: NotSpacing.xs + NotSpacing.xxs),
        Semantics(
          label: label,
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            enabled: enabled,
            autofocus: autofocus,
            maxLines: maxLines,
            textInputAction: textInputAction,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            style: textTheme.bodyMedium,
            decoration: InputDecoration(
              hintText: hintText,
              hintStyle: textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
              helperText: helperText,
              helperStyle: textTheme.bodySmall,
              errorText: errorText,
              errorStyle: textTheme.bodySmall?.copyWith(color: scheme.error),
              filled: true,
              fillColor: NotBorder.inputFill(scheme),
              constraints: const BoxConstraints(
                minHeight: NotSizes.minTouchTarget,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: NotSpacing.lg,
                vertical: NotSpacing.md,
              ),
              border: OutlineInputBorder(
                borderRadius: borderRadius,
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: borderRadius,
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: borderRadius,
                borderSide: BorderSide(
                  color: scheme.primary,
                  width: NotBorder.focusWidth,
                ),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: borderRadius,
                borderSide: BorderSide(
                  color: scheme.error,
                  width: NotBorder.width,
                ),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: borderRadius,
                borderSide: BorderSide(
                  color: scheme.error,
                  width: NotBorder.focusWidth,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
