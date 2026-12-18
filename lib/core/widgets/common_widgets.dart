import 'package:flutter/material.dart';

import '../../app/app_theme.dart';
import '../utils/money_format.dart';

/// Full-width primary action button shared by forms.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  /// Text shown in the button.
  final String label;

  /// Callback invoked when the user taps; null disables the button.
  final VoidCallback? onPressed;

  /// Optional leading icon; defaults to a checkmark.
  final IconData? icon;

  /// Builds the standardized full-width Material button.
  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: 52,
    child: FilledButton.icon(
      onPressed: onPressed,
      icon: Icon(icon ?? Icons.check_rounded),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      style: FilledButton.styleFrom(
        backgroundColor: AppTheme.purple,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      ),
    ),
  );
}

/// Compact card showing one money total, its label, and a semantic color/icon.
class SummaryCard extends StatelessWidget {
  const SummaryCard({
    super.key,
    required this.title,
    required this.amountPaise,
    required this.color,
    required this.icon,
  });

  /// Label such as `To receive` or `Net balance`.
  final String title;

  /// Amount in integer paise, formatted when rendered.
  final int amountPaise;

  /// Color applied to the icon and total.
  final Color color;

  /// Icon identifying this summary category.
  final IconData icon;

  /// Builds the responsive summary card used on the money overview.
  @override
  Widget build(BuildContext context) => Expanded(
    child: Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(height: 8),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: Color(0xFF73758A)),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                formatMoney(amountPaise),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Section heading with an optional trailing count or action widget.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.trailing});

  /// Main heading text.
  final String title;

  /// Optional widget aligned to the heading's right side.
  final Widget? trailing;

  /// Builds the title row used to separate content sections.
  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(
        title,
        style: const TextStyle(
          color: AppTheme.navy,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
      ?trailing,
    ],
  );
}
