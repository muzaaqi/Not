import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../strings/app_strings.dart';
import '../theme/theme.dart';

class NotSearchBar extends StatefulWidget {
  const NotSearchBar({
    super.key,
    this.controller,
    this.hintText = AppStrings.searchHint,
    this.onChanged,
    this.onClear,
  });

  final TextEditingController? controller;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onClear;

  @override
  State<NotSearchBar> createState() => _NotSearchBarState();
}

class _NotSearchBarState extends State<NotSearchBar> {
  TextEditingController? _internalController;

  TextEditingController get _effectiveController =>
      widget.controller ?? (_internalController ??= TextEditingController());

  @override
  void dispose() {
    _internalController?.dispose();
    super.dispose();
  }

  void _handleClear() {
    _effectiveController.clear();
    widget.onChanged?.call('');
    widget.onClear?.call();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final borderRadius = BorderRadius.circular(NotRadius.xl3);

    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _effectiveController,
      builder: (context, value, _) {
        final hasText = value.text.isNotEmpty;

        return TextField(
          controller: _effectiveController,
          onChanged: widget.onChanged,
          textInputAction: TextInputAction.search,
          style: textTheme.bodyMedium,
          decoration: InputDecoration(
            hintText: widget.hintText,
            hintStyle: textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
            filled: true,
            fillColor: NotBorder.inputFill(scheme),
            constraints: const BoxConstraints(
              minHeight: NotSizes.minTouchTarget,
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: NotSpacing.lg,
              vertical: NotSpacing.md,
            ),
            prefixIcon: Icon(
              LucideIcons.search,
              size: NotIconSize.md,
              color: scheme.onSurfaceVariant,
            ),
            suffixIcon: hasText
                ? Semantics(
                    button: true,
                    label: AppStrings.clearSearchLabel,
                    excludeSemantics: true,
                    child: InkResponse(
                      onTap: _handleClear,
                      radius: NotSizes.minTouchTarget / 2,
                      child: SizedBox(
                        width: NotSizes.minTouchTarget,
                        height: NotSizes.minTouchTarget,
                        child: Icon(
                          LucideIcons.x,
                          size: NotIconSize.md,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                : null,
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
          ),
        );
      },
    );
  }
}
