import 'package:material_ui/material_ui.dart';

import '../logic/expiry.dart';
import '../theme/bao_theme.dart';

class BaoButton extends StatelessWidget {
  const BaoButton({
    required this.label,
    required this.onPressed,
    super.key,
    this.icon,
    this.filled = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 22),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ],
    );
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(28));
    final style = filled
        ? FilledButton.styleFrom(
            backgroundColor: BaoColors.primary,
            foregroundColor: Colors.white,
            disabledBackgroundColor: BaoColors.primarySoft,
            disabledForegroundColor: Colors.white,
            textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            shape: shape,
            minimumSize: const Size.fromHeight(56),
          )
        : OutlinedButton.styleFrom(
            foregroundColor: BaoColors.primaryDeep,
            side: const BorderSide(color: BaoColors.primary, width: 1.6),
            textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            shape: shape,
            minimumSize: const Size.fromHeight(56),
          );
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: filled
          ? FilledButton(onPressed: onPressed, style: style, child: child)
          : OutlinedButton(onPressed: onPressed, style: style, child: child),
    );
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip({required this.status, super.key});

  final FoodStatus status;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg) = switch (status) {
      FoodStatus.fresh => (BaoColors.sageSoft, BaoColors.sage),
      FoodStatus.soon => (BaoColors.primary, Colors.white),
      FoodStatus.expired => (BaoColors.danger, Colors.white),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(
        statusLabel(status),
        style: TextStyle(color: fg, fontSize: 13, fontWeight: FontWeight.w800, height: 1.1),
      ),
    );
  }
}

class DaysText extends StatelessWidget {
  const DaysText({required this.days, super.key, this.compact = false});

  final int days;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final numberSize = compact ? 22.0 : 40.0;
    final wordSize = compact ? 14.0 : 18.0;
    final color = days < 0 ? BaoColors.danger : BaoColors.primaryDeep;
    if (days == 0) {
      return Text(
        '今天到期',
        style: TextStyle(fontSize: wordSize, fontWeight: FontWeight.w800, color: color),
      );
    }
    final prefix = days > 0 ? '还剩 ' : '已过期 ';
    final suffix = ' 天';
    final number = days > 0 ? '$days' : '${-days}';
    return Text.rich(
      TextSpan(
        style: TextStyle(fontSize: wordSize, color: BaoColors.ink, fontWeight: FontWeight.w600),
        children: [
          TextSpan(text: prefix),
          TextSpan(
            text: number,
            style: TextStyle(fontSize: numberSize, fontWeight: FontWeight.w900, color: color, height: 1),
          ),
          TextSpan(text: suffix),
        ],
      ),
    );
  }
}

class JournalCard extends StatelessWidget {
  const JournalCard({
    required this.child,
    super.key,
    this.color = BaoColors.card,
    this.padding = const EdgeInsets.all(14),
    this.onTap,
  });

  final Widget child;
  final Color color;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: BaoColors.line),
        boxShadow: const [
          BoxShadow(color: Color(0x145A3A28), blurRadius: 10, offset: Offset(0, 4)),
        ],
      ),
      child: child,
    );
    if (onTap == null) return card;
    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(18), child: card),
    );
  }
}

class FilterChoice extends StatelessWidget {
  const FilterChoice({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected ? BaoColors.primary : BaoColors.white,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: Container(
            constraints: const BoxConstraints(minHeight: 40, minWidth: 72),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: selected ? BaoColors.primary : BaoColors.line),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: selected ? Colors.white : BaoColors.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
