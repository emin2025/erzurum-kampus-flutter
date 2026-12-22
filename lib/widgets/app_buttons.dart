import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// Sayfanın ana düğmesi: marka geçişli, tam genişlikte.
///
/// [isLoading] iken rengi korur ve gösterge döner; [onPressed] null ise
/// soluk ve basılamaz görünür.
class PrimaryButton extends StatefulWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.height = 56,
    this.borderRadius = 16,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isLoading;
  final double height;
  final double borderRadius;

  @override
  State<PrimaryButton> createState() => _PrimaryButtonState();
}

class _PrimaryButtonState extends State<PrimaryButton> {
  bool _basili = false;

  @override
  Widget build(BuildContext context) {
    final pasif = widget.onPressed == null && !widget.isLoading;
    final yaricap = BorderRadius.circular(widget.borderRadius);
    final yazi = pasif ? context.kcMuted : Colors.white;

    return Semantics(
      button: true,
      enabled: !pasif && !widget.isLoading,
      label: widget.isLoading ? '${widget.label}, bekleniyor' : widget.label,
      excludeSemantics: true,
      child: AnimatedScale(
        scale: _basili ? 0.98 : 1,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOut,
        child: Container(
          width: double.infinity,
          constraints: BoxConstraints(minHeight: widget.height),
          decoration: BoxDecoration(
            gradient: pasif
                ? null
                : const LinearGradient(
                    colors: [Color(0xFF4F46E5), Color(0xFF6366F1)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
            color: pasif ? context.kcAlan : null,
            borderRadius: yaricap,
            boxShadow: pasif || context.isDark
                ? null
                : const [
                    BoxShadow(
                      color: AppColors.accentGlow,
                      blurRadius: 16,
                      offset: Offset(0, 6),
                    ),
                  ],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: yaricap,
              onTap: widget.isLoading ? null : widget.onPressed,
              onHighlightChanged: (b) => setState(() => _basili = b),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Center(
                  // Verilmezse düğme alt çubukta bütün ekranı kaplar.
                  heightFactor: 1,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 160),
                    child: widget.isLoading
                        ? const SizedBox.square(
                            dimension: 22,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          )
                        : FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (widget.icon != null) ...[
                                  Icon(widget.icon, size: 20, color: yazi),
                                  const SizedBox(width: 8),
                                ],
                                Text(
                                  widget.label,
                                  style: TextStyle(
                                    color: yazi,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.1,
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
