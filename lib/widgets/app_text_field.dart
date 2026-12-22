import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Formların ortak yazı alanı (profil, şifre, not isteme, destek).
///
/// Açık temada beyaz, karanlıkta kartın bir ton açığı; ikisinde de ince
/// kenarlıklı. [isPassword] verilirse göster/gizle düğmesini kendisi yönetir.
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.controller,
    this.label,
    this.hint,
    this.helper,
    this.prefixIcon,
    this.isPassword = false,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.validator,
    this.inputFormatters,
    this.autofillHints,
    this.onChanged,
    this.textInputAction,
    this.focusNode,
    this.onFieldSubmitted,
    this.autofocus = false,
    this.enabled = true,
    this.minLines,
    this.maxLines = 1,
    this.maxLength,
    this.showCounter = false,
  });

  final TextEditingController controller;
  final String? label;
  final String? hint;

  /// Alanın altında duran kısa açıklama; hata varsa yerini hataya bırakır.
  final String? helper;
  final IconData? prefixIcon;
  final bool isPassword;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final String? Function(String?)? validator;
  final List<TextInputFormatter>? inputFormatters;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onChanged;
  final TextInputAction? textInputAction;
  final FocusNode? focusNode;
  final ValueChanged<String>? onFieldSubmitted;
  final bool autofocus;
  final bool enabled;
  final int? minLines;
  final int maxLines;
  final int? maxLength;

  /// "120/300" sayacı; yalnızca uzun metinlerde anlamlı.
  final bool showCounter;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  bool _gizli = true;

  @override
  Widget build(BuildContext context) {
    final cokSatir = widget.maxLines > 1;
    OutlineInputBorder kenar(Color renk, [double kalinlik = 1.5]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: renk, width: kalinlik),
        );

    // Flutter alanın simgesini dikeyde ortalar; uzun alanda simge ilk satırın
    // hizasında dursun diye yeri boş bırakılıp üstüne ayrıca konur.
    final ustSimge = cokSatir && widget.prefixIcon != null;
    final alan = TextFormField(
      controller: widget.controller,
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      enabled: widget.enabled,
      obscureText: widget.isPassword && _gizli,
      // Şifre klavyenin öneri sözlüğüne girmesin.
      autocorrect: !widget.isPassword,
      enableSuggestions: !widget.isPassword,
      keyboardType: widget.keyboardType ??
          (cokSatir ? TextInputType.multiline : null),
      textCapitalization: widget.textCapitalization,
      validator: widget.validator,
      inputFormatters: widget.inputFormatters,
      autofillHints: widget.enabled ? widget.autofillHints : null,
      onChanged: widget.onChanged,
      textInputAction: widget.textInputAction,
      onFieldSubmitted: widget.onFieldSubmitted,
      minLines: cokSatir ? widget.minLines : null,
      maxLines: widget.isPassword ? 1 : widget.maxLines,
      maxLength: widget.maxLength,
      style: TextStyle(
        fontSize: 15,
        height: cokSatir ? 1.45 : null,
        fontWeight: FontWeight.w500,
        color: context.kcText,
      ),
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        helperText: widget.helper,
        helperMaxLines: 3,
        errorMaxLines: 3,
        alignLabelWithHint: cokSatir,
        labelStyle: TextStyle(color: context.kcSub, fontWeight: FontWeight.w500),
        floatingLabelStyle:
            TextStyle(color: context.kcVurgu, fontWeight: FontWeight.w600),
        hintStyle: TextStyle(color: context.kcMuted, fontWeight: FontWeight.w400),
        helperStyle: TextStyle(fontSize: 12, height: 1.35, color: context.kcSub),
        errorStyle: TextStyle(
          fontSize: 12,
          height: 1.35,
          fontWeight: FontWeight.w500,
          color: context.kcHata,
        ),
        counterText: widget.showCounter ? null : '',
        counterStyle: TextStyle(fontSize: 11.5, color: context.kcMuted),
        prefixIcon: widget.prefixIcon == null
            ? null
            : ustSimge
                ? const SizedBox(width: 48)
                : Icon(widget.prefixIcon, size: 20, color: context.kcMuted),
        prefixIconConstraints:
            ustSimge ? const BoxConstraints(minWidth: 48) : null,
        suffixIcon: widget.isPassword
            ? IconButton(
                tooltip: _gizli ? 'Şifreyi göster' : 'Şifreyi gizle',
                icon: Icon(
                  _gizli
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 20,
                  color: context.kcMuted,
                ),
                onPressed: () => setState(() => _gizli = !_gizli),
              )
            : null,
        filled: true,
        fillColor: context.isDark ? context.kcAlan : context.kcSurf,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        border: kenar(context.kcBord),
        enabledBorder: kenar(context.kcBord),
        disabledBorder: kenar(context.kcBord.withValues(alpha: 0.5)),
        focusedBorder: kenar(AppColors.accent, 2),
        errorBorder: kenar(context.kcHata),
        focusedErrorBorder: kenar(context.kcHata, 2),
      ),
    );
    if (!ustSimge) return alan;
    const simge = 20.0;
    final satir = MediaQuery.textScalerOf(context).scale(15) * 1.45;
    return Stack(
      children: [
        alan,
        Positioned(
          left: 14,
          top: 16 + (satir - simge) / 2,
          child: IgnorePointer(
            child: Icon(widget.prefixIcon, size: simge, color: context.kcMuted),
          ),
        ),
      ],
    );
  }
}

/// Form bölümünün başlığı.
class FormBasligi extends StatelessWidget {
  const FormBasligi(this.metin, {super.key});
  final String metin;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            metin,
            style: TextStyle(
              fontSize: 15,
              letterSpacing: -0.1,
              fontWeight: FontWeight.w800,
              color: context.kcText,
            ),
          ),
        ),
      );
}
