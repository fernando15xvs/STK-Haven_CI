import 'package:flutter/material.dart';
import '../../layout/mobile_content_frame.dart';
import '../app_colors.dart';

class BottomActionSheet {
  /// For modal routes only. A Scaffold body must not add the IME inset again.
  /// The caller owns the content and its controllers; this owns geometry.
  static Widget adapt(BuildContext context, {required Widget child}) =>
      Padding(
        padding: EdgeInsets.only(bottom: MobileKeyboard.sheetBottom(context)),
        child: child,
      );

  static Future<T?> show<T>({
    required BuildContext context,
    required String title,
    required List<Widget> children,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.of(context).surfaceHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppUiTokens.of(context).cardRadius + 4),
        ),
      ),
      builder: (ctx) {
        final ui = AppUiTokens.of(ctx);
        return adapt(ctx, child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: ui.pageInsets(top: 0, bottom: ui.cardPadding),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(header: true, child: Text(title,
                style: Theme.of(ctx).textTheme.titleMedium)),
              SizedBox(height: ui.itemGap),
              ...children,
            ],
          ),
        ));
      },
    );
  }
}
