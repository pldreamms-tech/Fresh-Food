import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../logic/expiry.dart';
import '../models/food_item.dart';
import '../navigation.dart';
import '../theme/bao_theme.dart';
import '../widgets/doodles.dart';
import '../widgets/journal.dart';
import 'food_form_screen.dart';

class DetailRoute extends StatelessWidget {
  const DetailRoute({required this.foodId, super.key});

  final int foodId;

  @override
  Widget build(BuildContext context) {
    final store = FoodScope.of(context);
    final item = store.byId(foodId);
    if (item == null) {
      return const _MissingRecord();
    }
    return DetailScreen(
      item: item,
      today: DateTime.now(),
      onEaten: item.isActive
          ? () async {
              final note = await store.markEaten(item.id!);
              if (!context.mounted) return;
              Navigator.of(context).pop();
              rootMessengerKey.currentState?.showSnackBar(
                SnackBar(content: Text(note == null ? '已把「${item.name}」从首页拿走' : '已把「${item.name}」从首页拿走。$note')),
              );
            }
          : null,
      onRestore: item.isActive
          ? null
          : () async {
              final note = await store.restore(item.id!);
              if (!context.mounted) return;
              Navigator.of(context).pop();
              rootMessengerKey.currentState?.showSnackBar(
                SnackBar(content: Text(note == null ? '「${item.name}」回到首页了' : '「${item.name}」回到首页了。$note')),
              );
            },
      onEdit: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => FoodFormRoute(existing: item)),
        );
      },
      onDelete: () async {
        final ok = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('删除这条记录？'),
            content: Text('「${item.name}」会从这台手机删掉，提醒也会取消。如果开了家庭共享，下次同步会把坚果云上的这条记录和照片一起删掉，其他手机也不再保留。'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('再想想')),
              TextButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('删除')),
            ],
          ),
        );
        if (ok != true || !context.mounted) return;
        await store.delete(item.id!);
        if (!context.mounted) return;
        Navigator.of(context).pop();
      },
    );
  }
}

class _MissingRecord extends StatelessWidget {
  const _MissingRecord();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BaoColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconButton(onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.arrow_back_ios_new_rounded)),
              const SizedBox(height: 24),
              const Text('这条记录已经不在了', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    );
  }
}

class DetailScreen extends StatelessWidget {
  const DetailScreen({
    required this.item,
    required this.today,
    required this.onEdit,
    required this.onDelete,
    super.key,
    this.onEaten,
    this.onRestore,
  });

  final FoodItem item;
  final DateTime today;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final Future<void> Function()? onEaten;
  final Future<void> Function()? onRestore;

  Future<void> _confirmEaten(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('确定已经吃完了吗？'),
        content: Text('「${item.name}」会从首页拿走，到期提醒也会关掉。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('再想想')),
          TextButton(
            key: const Key('confirm-eaten'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('已吃完'),
          ),
        ],
      ),
    );
    if (ok == true) await onEaten?.call();
  }

  @override
  Widget build(BuildContext context) {
    final days = daysRemaining(item.expiryDate, today);
    final status = foodStatus(item.expiryDate, today, remindOn: item.remindOn);
    final finished = !item.isActive;
    return Scaffold(
      backgroundColor: BaoColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
              child: Row(
                children: [
                  IconButton(
                    tooltip: '返回',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back_ios_new_rounded),
                  ),
                  const Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('保鲜记', style: TextStyle(fontFamily: 'MaShanZheng', fontSize: 28, color: BaoColors.primaryDeep, height: 1)),
                        SizedBox(width: 4),
                        Icon(Icons.energy_savings_leaf_rounded, color: Color(0xFF6E8F62), size: 20),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: '更多',
                    onSelected: (value) {
                      if (value == 'delete') onDelete();
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(value: 'delete', child: Text('删除这条')),
                    ],
                    icon: const Icon(Icons.more_horiz_rounded),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                children: [
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: _DetailTape(),
                  ),
                  const SizedBox(height: 8),
                  CustomPaint(
                    painter: const _TornPaperPainter(),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 28, 18, 22),
                      child: Column(
                        children: [
                          Text(
                            item.name,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900, height: 1.15),
                          ),
                          const SizedBox(height: 12),
                          FoodPhoto(path: item.imagePath),
                          const SizedBox(height: 12),
                          DaysText(days: days),
                          const SizedBox(height: 8),
                          StatusChip(status: finished ? status : status),
                          if (finished) ...[
                            const SizedBox(height: 8),
                            const Text('已经吃完，不在首页了', style: TextStyle(color: BaoColors.sage, fontWeight: FontWeight.w800)),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _info(Icons.calendar_month_rounded, '生产日期', formatYmd(item.productionDate)),
                  _info(Icons.event_available_rounded, '保质期至', formatYmd(item.expiryDate)),
                  _info(Icons.ac_unit_rounded, '保存方式', item.method.label),
                  _info(Icons.kitchen_rounded, '保存地点', item.location),
                  _info(Icons.notifications_rounded, '提醒', finished ? '已关闭' : reminderRuleLabel(item.expiryDate, today)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                children: [
                  if (onEaten != null)
                    BaoButton(
                      key: const Key('eaten-button'),
                      label: '已吃完',
                      icon: Icons.check_circle_rounded,
                      onPressed: () => _confirmEaten(context),
                    ),
                  if (onRestore != null)
                    BaoButton(
                      label: '恢复到首页',
                      icon: Icons.restore_rounded,
                      onPressed: () => onRestore!.call(),
                    ),
                  const SizedBox(height: 8),
                  BaoButton(label: '编辑信息', icon: Icons.edit_rounded, filled: false, onPressed: onEdit),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _info(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: BaoColors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: BaoColors.line),
        ),
        child: Row(
          children: [
            Icon(icon, color: BaoColors.primaryDeep, size: 22),
            const SizedBox(width: 10),
            Text(label, style: const TextStyle(fontSize: 16)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class FoodPhoto extends StatelessWidget {
  const FoodPhoto({required this.path, super.key});

  final String? path;

  bool get _hasFile {
    final value = path;
    if (value == null || value.isEmpty) return false;
    return File(value).existsSync();
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasFile) {
      return Container(
        width: double.infinity,
        height: 160,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFFF6EFE6),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: BaoColors.line),
        ),
        child: const Text('无照片', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: BaoColors.inkSoft)),
      );
    }
    final file = File(path!);
    return GestureDetector(
      onTap: () {
        showDialog<void>(
          context: context,
          builder: (dialogContext) => Dialog(
            backgroundColor: BaoColors.background,
            insetPadding: const EdgeInsets.all(16),
            child: Stack(
              children: [
                InteractiveViewer(child: Image.file(file, fit: BoxFit.contain)),
                Positioned(
                  right: 0,
                  top: 0,
                  child: IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.pop(dialogContext),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ),
              ],
            ),
          ),
        );
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Image.file(file, width: double.infinity, height: 200, fit: BoxFit.cover),
      ),
    );
  }
}

class _DetailTape extends StatelessWidget {
  const _DetailTape();

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: -0.04,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: const Color(0xFFF3D2C4), borderRadius: BorderRadius.circular(4)),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            HeartDoodle(size: 14),
            SizedBox(width: 6),
            Text('食品详情', style: TextStyle(fontWeight: FontWeight.w800, color: BaoColors.primaryDeep)),
            SizedBox(width: 6),
            LeafDoodle(size: 16),
          ],
        ),
      ),
    );
  }
}

class _TornPaperPainter extends CustomPainter {
  const _TornPaperPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    const jag = 8.0;
    path.moveTo(0, jag);
    var high = false;
    for (double x = 0; x <= size.width; x += 12) {
      high = !high;
      path.lineTo(x, high ? 0 : jag);
    }
    path.lineTo(size.width, size.height - jag);
    for (double x = size.width; x >= 0; x -= 12) {
      high = !high;
      path.lineTo(x, high ? size.height : size.height - jag);
    }
    path.close();
    canvas.drawPath(path.shift(const Offset(0, 4)), Paint()..color = const Color(0x14000000));
    canvas.drawPath(path, Paint()..color = const Color(0xFFFFF6E8));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
