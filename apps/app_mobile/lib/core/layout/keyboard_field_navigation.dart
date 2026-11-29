import 'package:core/core/utils/numeric_input.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_colors.dart';
import 'mobile_content_frame.dart';

/// Preserve intermediate edits, selection and IME composition. Reject an
/// invalid paste as a whole instead of stripping characters into another value.
class NumericDraftFormatter extends TextInputFormatter {
  const NumericDraftFormatter({this.integer = false});
  final bool integer;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    if (newValue.composing.isValid && !newValue.composing.isCollapsed) return newValue;
    return NumericInput.acceptsDraft(newValue.text, integer: integer) ? newValue : oldValue;
  }
}

/// Place in the already resized form, not on the Navigator or over the IME.
/// Caller supplies the actual editable nodes in reading order. Buttons, hidden
/// fields and locked fields must not participate. Android may opt in when its
/// numeric IME lacks a usable action; iOS is enabled by default.
class KeyboardFieldNavigation extends StatelessWidget {
  const KeyboardFieldNavigation({super.key, required this.fields, this.androidFallback = false, this.keyboardVisible});
  final List<FocusNode> fields;
  final bool androidFallback;
  final bool? keyboardVisible;

  @override
  Widget build(BuildContext context) {
    final platform = Theme.of(context).platform;
    if (!(keyboardVisible ?? MobileKeyboard.isVisible(context)) ||
        (platform != TargetPlatform.iOS &&
         !(platform == TargetPlatform.android && androidFallback))) {
      return const SizedBox.shrink();
    }
    return AnimatedBuilder(
      animation: FocusManager.instance,
      builder: (context, _) {
        final active = fields.where((node) => node.context != null &&
          node.canRequestFocus && !node.skipTraversal).toList();
        final index = active.indexWhere((node) => node.hasFocus);
        if (index < 0) return const SizedBox.shrink();
        return Material(
          color: AppColors.of(context).surface,
          child: ExcludeFocus(child: Row(children: [
            IconButton(tooltip: 'Campo anterior', icon: const Icon(Icons.chevron_left),
              onPressed: index == 0 ? null : active[index - 1].requestFocus),
            IconButton(tooltip: 'Campo siguiente', icon: const Icon(Icons.chevron_right),
              onPressed: index + 1 == active.length ? null : active[index + 1].requestFocus),
            const Spacer(),
            TextButton(onPressed: MobileKeyboard.dismiss, child: const Text('Listo')),
          ])),
        );
      },
    );
  }
}
