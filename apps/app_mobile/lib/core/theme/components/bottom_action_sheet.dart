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
    List<Widget> children = const [],
    WidgetBuilder? contentBuilder,
    WidgetBuilder? footerBuilder,
    Widget? footer,
    Future<bool> Function()? confirmClose,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: false,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: AppColors.of(context).surfaceHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppUiTokens.of(context).cardRadius + 4),
        ),
      ),
      builder: (ctx) {
        final ui = AppUiTokens.of(ctx);
        return adapt(ctx,child:_SheetFrame<T>(
          title:title,children:contentBuilder==null?children:[Builder(builder:contentBuilder)],footer:footerBuilder==null?footer:Builder(builder:footerBuilder),confirmClose:confirmClose,
          padding:ui.pageInsets(top:0,bottom:ui.cardPadding),
        ));
      },
    );
  }
}

class _SheetFrame<T> extends StatefulWidget {
  const _SheetFrame({required this.title,required this.children,required this.footer,
    required this.confirmClose,required this.padding});
  final String title;
  final List<Widget> children;
  final Widget? footer;
  final Future<bool> Function()? confirmClose;
  final EdgeInsets padding;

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
    final ui=AppUiTokens.of(context);
    return PopScope<T>(
      canPop:widget.confirmClose==null,
      onPopInvokedWithResult:(didPop,_) {if(!didPop)_close();},
      child:SafeArea(top:false,child:Column(mainAxisSize:MainAxisSize.min,children:[
        Padding(padding:ui.pageInsets(top:ui.itemGap,bottom:ui.itemGap),
          child:Row(children:[
            Expanded(child:Semantics(header:true,child:Text(widget.title,style:Theme.of(context).textTheme.titleLarge))),
            IconButton(tooltip:'Cerrar',onPressed:_close,icon:const Icon(Icons.close)),
          ])),
        Flexible(child:SingleChildScrollView(
          keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
          padding:widget.padding,
          child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:widget.children),
        )),
        if(widget.footer!=null)
          Padding(padding:ui.pageInsets(top:ui.itemGap,bottom:ui.cardPadding),
            child:SizedBox(width:double.infinity,child:widget.footer!)),
      ])),
    );
  }
}
