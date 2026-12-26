import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import 'note_editor_screen.dart';

class NoteModePill extends StatelessWidget {
  const NoteModePill({
    super.key,
    required this.selected,
    required this.onChanged,
    this.editEnabled = true,
  });

  final NoteEditorMode selected;
  final ValueChanged<NoteEditorMode> onChanged;
  final bool editEnabled;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations ? Duration.zero : NotDuration.fast;

    Widget buildItem({
      required NoteEditorMode mode,
      required IconData icon,
      required String label,
      bool enabled = true,
    }) {
      final isSelected = selected == mode;
      final color = !enabled
          ? scheme.onSurfaceVariant.withValues(alpha: 0.4)
          : isSelected
          ? scheme.onSurface
          : scheme.onSurfaceVariant;

      return Semantics(
        button: true,
        selected: isSelected,
        enabled: enabled,
        label: label,
        child: Tooltip(
          message: label,
          child: InkWell(
            borderRadius: BorderRadius.circular(NotRadius.full),
            onTap: enabled ? () => onChanged(mode) : null,
            child: AnimatedContainer(
              duration: duration,
              curve: NotCurves.standard,
              constraints: const BoxConstraints(
                minWidth: 38,
                minHeight: NotSizes.minTouchTarget - 8,
              ),
              decoration: BoxDecoration(
                color: isSelected
                    ? (scheme.brightness == Brightness.dark
                          ? NotBorder.inputFill(scheme)
                          : scheme.surfaceContainerLow)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(NotRadius.full),
                border: Border.all(
                  color: isSelected
                      ? NotBorder.ringColor(scheme)
                      : Colors.transparent,
                  width: NotBorder.width,
                ),
              ),
              child: Icon(icon, size: NotIconSize.sm, color: color),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(NotSpacing.xxs),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(NotRadius.full),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          buildItem(
            mode: NoteEditorMode.read,
            icon: LucideIcons.bookOpen,
            label: AppStrings.noteModeRead,
          ),
          buildItem(
            mode: NoteEditorMode.edit,
            icon: LucideIcons.pencil,
            label: AppStrings.noteModeEdit,
            enabled: editEnabled,
          ),
          buildItem(
            mode: NoteEditorMode.source,
            icon: LucideIcons.code,
            label: AppStrings.noteModeSource,
          ),
        ],
      ),
    );
  }
}
