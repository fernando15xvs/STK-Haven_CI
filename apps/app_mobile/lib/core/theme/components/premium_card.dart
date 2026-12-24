import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_colors.dart';
import '../app_card_surface.dart';

class PremiumCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final Color? backgroundColor;
  final Color? borderColor;
  /// Explicitly mark customized, non-semantic outlines as decorative.
  final bool decorativeBorder;

  const PremiumCard({
    super.key,
    required this.child,
    this.padding,
    this.onTap,
    this.backgroundColor,
    this.borderColor,
    this.decorativeBorder = false,
  });

  @override
  State<PremiumCard> createState() => _PremiumCardState();
}

class _PremiumCardState extends State<PremiumCard> {
  bool _isPressed = false;

  void _handleTapDown(TapDownDetails details) {
    if (widget.onTap != null) {
      HapticFeedback.lightImpact();
      setState(() => _isPressed = true);
    }
  }

  void _handleTapUp(TapUpDetails details) {
    if (widget.onTap != null) {
      setState(() => _isPressed = false);
    }
  }

  void _handleTapCancel() {
    if (widget.onTap != null) {
      setState(() => _isPressed = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = widget.backgroundColor ?? AppColors.of(context).surface;
    final bColor = widget.borderColor ?? AppColors.of(context).surfaceBorder;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final ui = AppUiTokens.of(context);

    final content = AnimatedContainer(
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      transform: Matrix4.diagonal3Values(
        _isPressed ? 0.985 : 1.0,
        _isPressed ? 0.985 : 1.0,
        1.0,
      ),
      padding: widget.padding ?? EdgeInsets.all(ui.cardPadding),
      decoration: AppCardSurface.decoration(context,
        background: bgColor, border: bColor, decorativeBorder: widget.decorativeBorder),
      child: widget.child,
    );

    if (widget.onTap == null) return content;

    return Semantics(
      button: true,
      child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onTapDown: _handleTapDown,
      onTapUp: _handleTapUp,
      onTapCancel: _handleTapCancel,
      child: content,
      ),
    );
  }
}

