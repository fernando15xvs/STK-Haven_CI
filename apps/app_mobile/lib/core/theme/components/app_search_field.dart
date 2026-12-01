import 'package:flutter/material.dart';
import '../app_colors.dart';

/// Only presentation and focus; each caller keeps its existing search engine.
class AppSearchField extends StatelessWidget {
  const AppSearchField({super.key, required this.controller, required this.hint,
    required this.onChanged, this.autofocus = false, this.focusNode, this.showClear = true});
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final bool autofocus;
  final bool showClear;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<TextEditingValue>(
    valueListenable: controller,
    builder: (context, value, _) => TextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      textInputAction: TextInputAction.search,
      textCapitalization: TextCapitalization.none,
      style: Theme.of(context).textTheme.bodyMedium,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.search_rounded),
        isDense: true,
        suffixIcon: !showClear || value.text.isEmpty ? null : IconButton(
          tooltip: 'Borrar búsqueda',
          onPressed: () { controller.clear(); onChanged(''); },
          icon: Icon(Icons.close_rounded,color:AppColors.of(context).textSecondary),
        ),
      ),
      onChanged: onChanged,
    ),
  );
}
