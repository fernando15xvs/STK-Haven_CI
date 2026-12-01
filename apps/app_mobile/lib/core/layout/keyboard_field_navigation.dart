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

/// The focused editable supplies its actual group without a global registry or
/// cross-route focus state. This lets a single accessory dock above the IME
/// while lists scroll or rebuild their rows.
class KeyboardFieldGroup extends InheritedWidget {
  const KeyboardFieldGroup({super.key,required this.fields,required super.child});
  final List<FocusNode> fields;
  static List<FocusNode> activeFields(){
    final context=FocusManager.instance.primaryFocus?.context;
    return context?.getInheritedWidgetOfExactType<KeyboardFieldGroup>()?.fields??const [];
  }
  @override
  bool updateShouldNotify(KeyboardFieldGroup oldWidget)=>!identical(fields,oldWidget.fields);
}

/// Place in the already resized form, not on the Navigator or over the IME.
/// Caller supplies the actual editable nodes in reading order. Buttons, hidden
/// fields and locked fields must not participate. Android may opt in when its
/// numeric IME lacks a usable action; iOS is enabled by default.
class KeyboardFieldNavigation extends StatelessWidget {
  const KeyboardFieldNavigation({super.key, this.fields=const [], this.androidFallback = false, this.keyboardVisible,this.useActiveGroup=false});
  final List<FocusNode> fields;
  final bool androidFallback;
  final bool? keyboardVisible;
  final bool useActiveGroup;

  static List<FocusNode> available(List<FocusNode> fields) => fields.where((node) =>
    node.context != null && node.canRequestFocus && !node.skipTraversal).toList();

  // The global dock sits beside the Navigator, not inside its Overlay.
  // A semantic button remains accessible there without a Tooltip portal.
  static Widget _arrow(BuildContext context, String label, IconData icon,
      VoidCallback? onPressed, String id) {
    final hasOverlay = Overlay.maybeOf(context) != null;
    final button = IconButton(
      key: ValueKey(id),
      tooltip: hasOverlay ? label : null,
      icon: Icon(icon, semanticLabel: hasOverlay ? null : label),
      onPressed: onPressed,
    );
    return button;
  }

  static void next(FocusNode current,List<FocusNode> fields) {
    final nodes=available(fields);
    final index=nodes.indexOf(current);
    if(index>=0&&index+1<nodes.length){nodes[index+1].requestFocus();}
    else {current.unfocus();}
  }

  @override
  Widget build(BuildContext context) {
    if (_GlobalKeyboardDockScope.of(context)) return const SizedBox.shrink();
    final platform = Theme.of(context).platform;
    if (!(keyboardVisible ?? MobileKeyboard.isVisible(context)) ||
        (platform != TargetPlatform.iOS &&
         !(platform == TargetPlatform.android && androidFallback))) {
      return const SizedBox.shrink();
    }
    return AnimatedBuilder(
      animation: FocusManager.instance,
      builder: (context, _) {
        final active = available(useActiveGroup?KeyboardFieldGroup.activeFields():fields);
        final index = active.indexWhere((node) => node.hasFocus);
        if (index < 0) return const SizedBox.shrink();
        return Material(
          color: AppColors.of(context).surface,
          child: TextFieldTapRegion(child: ExcludeFocus(child: Row(children: [
            _arrow(context, 'Campo anterior', Icons.chevron_left,
              index == 0 ? null : active[index - 1].requestFocus, 'keyboard_previous'),
            _arrow(context, 'Campo siguiente', Icons.chevron_right,
              index + 1 == active.length ? null : active[index + 1].requestFocus, 'keyboard_next'),
            const Spacer(),
            TextButton(onPressed: MobileKeyboard.dismiss, child: const Text('Listo')),
          ]))),
        );
      },
    );
  }
}


/// The app shell owns one dock for every route, including modal forms.
/// Existing form-specific docks remain available for standalone widget tests,
/// but never render twice inside the app. Only the accessory height is
/// reserved here; Scaffold and modal sheets still own the native IME inset.
class GlobalKeyboardDock extends StatelessWidget {
  const GlobalKeyboardDock({super.key, required this.child});
  final Widget child;

  static EditableText? _editor(FocusNode node) {
    final context = node.context;
    if (context == null) return null;
    final widget = context.widget;
    if (widget is EditableText) return widget;
    return context.findAncestorStateOfType<EditableTextState>()?.widget;
  }

  static List<FocusNode> _fields(FocusNode focused) {
    final explicit = KeyboardFieldNavigation.available(KeyboardFieldGroup.activeFields());
    if (explicit.contains(focused)) return explicit;
    final scope = focused.enclosingScope;
    if (scope == null) return [focused];
    final editable = KeyboardFieldNavigation.available(scope.traversalDescendants.toList())
        .where((node) {
          final editor = _editor(node);
          return editor != null && !editor.readOnly;
        }).toList();
    // Scope traversal order is local to the active route/dialog. Never
    // navigate into background tabs or into disabled or read-only controls.
    if (!editable.contains(focused)) return [focused];
    return editable;
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final platform = Theme.of(context).platform;
    return AnimatedBuilder(animation: FocusManager.instance, child: child,
      builder: (context, content) {
        final focused = FocusManager.instance.primaryFocus;
        final editor = focused == null ? null : _editor(focused);
        final enabled = inset > 0 && editor != null && !editor.readOnly &&
            (platform == TargetPlatform.iOS ||
                (platform == TargetPlatform.android &&
                    editor.keyboardType.index == TextInputType.number.index));
        final height = enabled ? (MediaQuery.textScalerOf(context).scale(14) + 28).clamp(48.0, 100.0).toDouble() : 0.0;
        return Stack(fit: StackFit.expand, children: [
          Padding(padding: EdgeInsets.only(bottom: height),
            child: _GlobalKeyboardDockScope(active: enabled, child: content!)),
          if (enabled)
            Positioned(left: 0, right: 0, bottom: inset, height: height,
              child: KeyboardFieldNavigation(fields: _fields(focused!),
                keyboardVisible: true, androidFallback: true)),
        ]);
      },
    );
  }
}

class _GlobalKeyboardDockScope extends InheritedWidget {
  const _GlobalKeyboardDockScope({required this.active, required super.child});
  final bool active;
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_GlobalKeyboardDockScope>()?.active ?? false;
  @override
  bool updateShouldNotify(_GlobalKeyboardDockScope oldWidget) => active != oldWidget.active;
}
