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

  /// Route geometry shared by stateful editors and simple sheets.
  static Future<T?> open<T>({required BuildContext context, required WidgetBuilder builder,
    bool isScrollControlled = true, Color? backgroundColor, bool showClose = false,
    bool confirmDiscard = false, bool readOnly = false}) =>
      showModalBottomSheet<T>(context: context, useSafeArea: true, isScrollControlled: isScrollControlled,
        isDismissible: readOnly && !confirmDiscard,
        enableDrag: readOnly && !confirmDiscard,
        showDragHandle: readOnly && !confirmDiscard,
        backgroundColor: backgroundColor ?? AppColors.of(context).surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppUiTokens.of(context).cardRadius + 4))),
        sheetAnimationStyle: MediaQuery.disableAnimationsOf(context) ? AnimationStyle.noAnimation : null,
        builder: showClose ? (ctx) => _ExplicitCloseFrame<T>(builder:builder,confirmDiscard:confirmDiscard) : builder);

  static Future<T?> show<T>({
    required BuildContext context,
    required String title,
    List<Widget> children = const [],
    WidgetBuilder? contentBuilder,
    WidgetBuilder? footerBuilder,
    Widget? footer,
    Future<bool> Function()? confirmClose,
    String closeTooltip = 'Cerrar',
  }) {
    return open<T>(context: context,
      builder: (ctx) {
        final ui = AppUiTokens.of(ctx);
        return _SheetFrame<T>(
          title:title,closeTooltip:closeTooltip,children:contentBuilder==null?children:[Builder(builder:contentBuilder)],footer:footerBuilder==null?footer:Builder(builder:footerBuilder),confirmClose:confirmClose,
          padding:ui.pageInsets(top:0,bottom:ui.cardPadding),
        );
      },
    );
  }
}

class _SheetFrame<T> extends StatefulWidget {
  const _SheetFrame({required this.title,required this.children,required this.footer,
    required this.confirmClose,required this.padding,required this.closeTooltip});
  final String title;
  final List<Widget> children;
  final Widget? footer;
  final Future<bool> Function()? confirmClose;
  final EdgeInsets padding;
  final String closeTooltip;

  @override
  State<_SheetFrame<T>> createState()=>_SheetFrameState<T>();
}

class _SheetFrameState<T> extends State<_SheetFrame<T>> {
  bool _closing=false;
  Future<void> _close() async {
    if(_closing)return;
    _closing=true;
    try {
      if(widget.confirmClose!=null && !await widget.confirmClose!())return;
      if(mounted)Navigator.of(context).pop();
    } finally {
      _closing=false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<T>(
      canPop:widget.confirmClose==null,
      onPopInvokedWithResult:(didPop,_) {if(!didPop)_close();},
      child: AppSheetFrame(title: widget.title, onClose: _close,closeTooltip:widget.closeTooltip,
        content: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.children),
        footer: widget.footer, padding: widget.padding),
    );
  }
}

/// Content-sized sheet with a pinned footer and a scrollable body at small
/// heights. Controllers and route guards belong to the editor.
class AppSheetFrame extends StatelessWidget {
  const AppSheetFrame({super.key, required this.title, required this.content,
    required this.onClose, this.footer, this.padding, this.scrollKey, this.closeTooltip='Cerrar',
    this.headerAction, this.maxHeightFraction, this.closeKey, this.keyboardAccessory,
    this.showCloseButton = true, this.pageMode = false});
  final String title;
  final Widget content;
  final VoidCallback? onClose;
  final Widget? footer;
  final EdgeInsets? padding;
  final Key? scrollKey;
  final String closeTooltip;
  final Widget? headerAction;
  final double? maxHeightFraction;
  final Key? closeKey;
  final Widget? keyboardAccessory;
  final bool showCloseButton;
  /// Use the same content and action layout inside a dedicated screen.
  final bool pageMode;

  @override
  Widget build(BuildContext context) {
    final ui = AppUiTokens.of(context);
    if (pageMode) {
      return SafeArea(top:false, child: LayoutBuilder(builder: (context, bounds) {
        final body = Padding(padding:padding??ui.pageInsets(top:ui.itemGap,bottom:ui.itemGap), child:content);
        final actions = footer == null ? null : Padding(padding:ui.pageInsets(top:ui.itemGap,bottom:ui.itemGap),
          child:SizedBox(width:double.infinity,child:footer));
        final compact = bounds.maxHeight < 360 || MediaQuery.textScalerOf(context).scale(14)>21;
        return Column(children:[
          Expanded(child:SingleChildScrollView(key:scrollKey,primary:false,
            keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
            child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[body,if(compact&&actions!=null)actions]))),
          if(keyboardAccessory!=null)keyboardAccessory!,
          if(!compact&&actions!=null)actions,
        ]);
      }));
    }
    final header = Padding(padding: ui.pageInsets(top: ui.itemGap, bottom: ui.itemGap),
      child: Row(children: [
        Expanded(child: Semantics(header: true, child: Text(title,
          style: Theme.of(context).textTheme.titleLarge))),
        if(headerAction!=null) headerAction!,
        if (showCloseButton)
          IconButton(key: closeKey, tooltip: closeTooltip, onPressed: onClose, icon: const Icon(Icons.close)),
      ]));
    final body = Padding(padding: padding ?? ui.pageInsets(top: 0, bottom: ui.itemGap),
      child: content);
    final bottom = footer == null ? null : Padding(
      padding: ui.pageInsets(top: ui.itemGap, bottom: ui.itemGap),
      child: SizedBox(width: double.infinity, child: footer!));
    // adapt owns both the IME and the bottom system inset. Do not add it twice.
    return BottomActionSheet.adapt(context, child: SafeArea(top: false,bottom:false,
      child: LayoutBuilder(builder: (context, limits) {
        final enlarged = MediaQuery.textScalerOf(context).scale(14) > 21;
        if (limits.maxHeight < (enlarged ? 440 : 300)) {
          // Landscape, a tall keyboard, or accessibility text: avoid a fixed
          // header/footer consuming the entire usable viewport.
          final scroll = SingleChildScrollView(key: scrollKey,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              header, body, if (bottom != null) bottom,
            ]));
          if (keyboardAccessory == null) return scroll;
          return Column(children: [
            Expanded(child: scroll),
            keyboardAccessory!,
          ]);
        }
        final fraction=maxHeightFraction;
        final cap=fraction!=null&&limits.maxHeight>=500
            ? limits.maxHeight*fraction : limits.maxHeight;
        return ConstrainedBox(constraints:BoxConstraints(maxHeight:cap),
          child:Column(mainAxisSize: MainAxisSize.min, children: [
            header,
            Flexible(child: SingleChildScrollView(key: scrollKey,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: body)),
            if (keyboardAccessory != null) keyboardAccessory!,
            if (bottom != null) bottom,
          ]));
      }),
    ));
  }
}

/// Compatibility frame for specialized bodies that own their scroll/controller
/// lifetime. Uses the same route policy without adding a second scroll view.
class _ExplicitCloseFrame<T> extends StatefulWidget {
  const _ExplicitCloseFrame({required this.builder,required this.confirmDiscard});
  final WidgetBuilder builder;
  final bool confirmDiscard;
  @override
  State<_ExplicitCloseFrame<T>> createState()=>_ExplicitCloseFrameState<T>();
}
class _ExplicitCloseFrameState<T> extends State<_ExplicitCloseFrame<T>> {
  bool _closing=false;
  Future<void> _close() async {
    if(_closing)return;
    _closing=true;
    try {
      if(widget.confirmDiscard) {
        final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
          title:const Text('¿Descartar cambios?'),
          content:const Text('Los cambios sin guardar se perderán.'),
          actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Seguir editando')),
            FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Descartar'))],
        ));
        if(yes==true&&mounted)Navigator.pop(context);
      } else if(mounted) {
        await Navigator.maybePop(context);
      }
    } finally {_closing=false;}
  }
  @override
  Widget build(BuildContext context) {
    final ui=AppUiTokens.of(context);
    return PopScope<T>(canPop:!widget.confirmDiscard,
      onPopInvokedWithResult:(didPop,_) {if(!didPop&&widget.confirmDiscard)_close();},
      child:Column(mainAxisSize:MainAxisSize.min,children:[
        Padding(padding:EdgeInsets.symmetric(horizontal:ui.pageHorizontalPadding),
          child:Align(alignment:Alignment.centerRight,child:IconButton(
            tooltip:'Cerrar',onPressed:_close,icon:const Icon(Icons.close)))),
        Flexible(child:Builder(builder:widget.builder)),
      ]));
  }
}


