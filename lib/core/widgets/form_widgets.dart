import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// Orange primary CTA with a built-in loading state that also blocks double taps.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, this.onPressed, this.loading = false});

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: loading ? null : onPressed,
      child: loading
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.white),
            )
          : Text(label),
    );
  }
}

/// Text field with its label above the input (Brex form style).
class LabeledField extends StatelessWidget {
  const LabeledField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.validator,
    this.keyboardType,
    this.textInputAction,
    this.obscure = false,
    this.enabled = true,
    this.autofillHints,
    this.onSubmitted,
    this.errorText,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final String? Function(String?)? validator;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool obscure;
  final bool enabled;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onSubmitted;
  final String? errorText;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500)),
        const SizedBox(height: Gap.sm),
        obscure
            ? _PasswordInput(field: this)
            : TextFormField(
                controller: controller,
                enabled: enabled,
                validator: validator,
                keyboardType: keyboardType,
                textInputAction: textInputAction,
                autofillHints: autofillHints,
                onFieldSubmitted: onSubmitted,
                onChanged: onChanged,
                decoration: InputDecoration(
                  hintText: hint,
                  errorText: errorText,
                  fillColor: enabled ? AppColors.white : AppColors.surfaceMuted,
                ),
              ),
      ],
    );
  }
}

class _PasswordInput extends StatefulWidget {
  const _PasswordInput({required this.field});
  final LabeledField field;

  @override
  State<_PasswordInput> createState() => _PasswordInputState();
}

class _PasswordInputState extends State<_PasswordInput> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    final f = widget.field;
    return TextFormField(
      controller: f.controller,
      enabled: f.enabled,
      validator: f.validator,
      obscureText: _hidden,
      textInputAction: f.textInputAction,
      autofillHints: f.autofillHints,
      onFieldSubmitted: f.onSubmitted,
      onChanged: f.onChanged,
      decoration: InputDecoration(
        hintText: f.hint,
        errorText: f.errorText,
        suffixIcon: IconButton(
          tooltip: _hidden ? 'Show password' : 'Hide password',
          icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
              color: AppColors.gray, size: 20),
          onPressed: () => setState(() => _hidden = !_hidden),
        ),
      ),
    );
  }
}
