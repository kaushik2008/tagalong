import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

BoxDecoration inputDecoration() => BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.border),
    );

/// Label + child, the layout of the Figma Form Field.
class Labeled extends StatelessWidget {
  const Labeled(this.label, {super.key, required this.child, this.gap = 6});

  final String label;
  final Widget child;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppText.label),
        SizedBox(height: gap),
        child,
      ],
    );
  }
}

/// Figma Form Field with an editable value.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    this.label,
    required this.controller,
    this.hint,
    this.maxLength,
    this.keyboardType,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.textCapitalization = TextCapitalization.sentences,
    this.prefix,
    this.autofocus = false,
  });

  final String? label;
  final TextEditingController controller;
  final String? hint;
  final int? maxLength;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextCapitalization textCapitalization;
  final Widget? prefix;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final input = Container(
      decoration: inputDecoration(),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          if (prefix != null) ...[prefix!, const SizedBox(width: 10)],
          Expanded(
            child: TextField(
              controller: controller,
              autofocus: autofocus,
              keyboardType: keyboardType,
              textCapitalization: textCapitalization,
              inputFormatters: [
                if (maxLength != null)
                  LengthLimitingTextInputFormatter(maxLength),
                ...?inputFormatters,
              ],
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              style: AppText.body,
              cursorColor: AppColors.navy,
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                hintText: hint,
                hintStyle: AppText.body.copyWith(color: AppColors.textMuted),
              ),
            ),
          ),
        ],
      ),
    );
    if (label == null) return input;
    return Labeled(label!, child: input);
  }
}

/// Figma Form Field that opens a picker when tapped (date, time).
class TapField extends StatelessWidget {
  const TapField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Labeled(
      label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: double.infinity,
          decoration: inputDecoration(),
          padding: const EdgeInsets.all(14),
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.body,
          ),
        ),
      ),
    );
  }
}
