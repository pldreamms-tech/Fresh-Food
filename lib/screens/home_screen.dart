import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../logic/expiry.dart';
import '../models/food_item.dart';
import '../theme/bao_theme.dart';
import '../widgets/doodles.dart';
import '../widgets/food_art.dart';
import '../widgets/journal.dart';

enum HomeFilter { all, soon, expired }

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    required this.items,
    required this.today,
    required this.onAdd,
    required this.onOpen,
    required this.onOpenReminders,
    super.key,
  });

  final List<FoodItem> items;
  final DateTime today;
  final VoidCallback onAdd;
  final void Function(FoodItem item) onOpen;
  final VoidCallback onOpenReminders;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  HomeFilter _filter = HomeFilter.all;

  List<FoodItem> get _visible {
    final filtered = widget.items.where((item) {
      final status = foodStatus(item.expiryDate, widget.today, remindOn: item.remindOn);
      return switch (_filter) {
        HomeFilter.all => true,
        HomeFilter.soon => status == FoodStatus.soon,
        HomeFilter.expired => status == FoodStatus.expired,
      };
    }).toList();
    filtered.sort((a, b) => compareByUrgency(a, b, widget.today));
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Stack(
      children: [
        Column(
          children: [
            _Header(onOpenReminders: widget.onOpenReminders),
            const SizedBox(height: 8),
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  FilterChoice(
                    key: const Key('filter-all'),
                    label: '全部',
                    selected: _filter == HomeFilter.all,
                    onTap: () => setState(() => _filter = HomeFilter.all),
                  ),
                  FilterChoice(
                    key: const Key('filter-soon'),
                    label: '即将到期',
                    selected: _filter == HomeFilter.soon,
                    onTap: () => setState(() => _filter = HomeFilter.soon),
                  ),
                  FilterChoice(
                    key: const Key('filter-expired'),
                    label: '已过期',
                    selected: _filter == HomeFilter.expired,
                    onTap: () => setState(() => _filter = HomeFilter.expired),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: visible.isEmpty
                  ? _Empty(filter: _filter, hasAny: widget.items.isNotEmpty, onAdd: widget.onAdd)
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
                      children: [
                        for (var i = 0; i < visible.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: _FoodCard(
                              item: visible[i],
                              today: widget.today,
                              color: switch (foodStatus(visible[i].expiryDate, widget.today, remindOn: visible[i].remindOn)) {
                                FoodStatus.expired => BaoColors.cardPink,
                                FoodStatus.soon => BaoColors.card,
                                FoodStatus.fresh => i.isOdd ? BaoColors.cardPeach : BaoColors.card,
                              },
                              tapeOnRight: i.isEven,
                              onTap: () => widget.onOpen(visible[i]),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
        if (widget.items.isNotEmpty)
          Positioned(
            right: 18,
            bottom: 12,
            child: _AddPhotoButton(key: const Key('add-photo'), onTap: widget.onAdd),
          ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onOpenReminders});

  final VoidCallback onOpenReminders;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 4, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const WhiskDoodle(),
          Expanded(
            child: Column(
              children: [
                const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('保鲜记', style: logoStyle),
                ),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    HeartDoodle(size: 14),
                    SizedBox(width: 6),
                    Text('家里的食物', style: TextStyle(fontSize: 16, color: BaoColors.inkSoft)),
                  ],
                ),
              ],
            ),
          ),
          Column(
            children: [
              IconButton(
                tooltip: '提醒',
                onPressed: onOpenReminders,
                icon: const Icon(Icons.notifications_rounded, color: BaoColors.primaryDeep),
              ),
              const ShelfDoodle(),
            ],
          ),
        ],
      ),
    );
  }
}

class _FoodCard extends StatelessWidget {
  const _FoodCard({
    required this.item,
    required this.today,
    required this.color,
    required this.tapeOnRight,
    required this.onTap,
  });

  final FoodItem item;
  final DateTime today;
  final Color color;
  final bool tapeOnRight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final days = daysRemaining(item.expiryDate, today);
    final status = foodStatus(item.expiryDate, today, remindOn: item.remindOn);
    final photo = item.imagePath;
    final hasPhoto = photo != null && photo.isNotEmpty && File(photo).existsSync();
    return Stack(
      clipBehavior: Clip.none,
      children: [
        JournalCard(
          color: color,
          onTap: onTap,
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  height: 210,
                  width: double.infinity,
                  child: hasPhoto
                      ? Image.file(File(photo), fit: BoxFit.cover)
                      : ColoredBox(
                          color: const Color(0xFFF6EFE6),
                          child: Center(child: FoodArt(name: item.name, size: 120)),
                        ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                item.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, height: 1.15, color: BaoColors.ink),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.calendar_month_rounded, size: 16, color: BaoColors.inkSoft),
                  const SizedBox(width: 4),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: DaysText(days: days, compact: true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              StatusChip(status: status),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    item.method == StorageMethod.frozen
                        ? Icons.ac_unit_rounded
                        : item.method == StorageMethod.cold
                        ? Icons.kitchen_rounded
                        : Icons.inventory_2_outlined,
                    size: 16,
                    color: BaoColors.inkSoft,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '${item.method.label} · ${item.location}',
                      style: const TextStyle(fontSize: 13, height: 1.3, color: BaoColors.inkSoft),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Positioned(
          top: -6,
          right: tapeOnRight ? 16 : null,
          left: tapeOnRight ? null : 16,
          child: WashiTape(angle: tapeOnRight ? 0.16 : -0.14),
        ),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.filter, required this.hasAny, required this.onAdd});

  final HomeFilter filter;
  final bool hasAny;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final message = switch (filter) {
      HomeFilter.all => '家里还没有记下的食物',
      HomeFilter.soon => '还没有到提醒日的食物',
      HomeFilter.expired => '没有过期的食物',
    };
    final detail = filter == HomeFilter.all
        ? '拍一张包装，记下名字和保质期。默认在到期前 30 天的早上 9 点提醒，可以改。'
        : '切回「全部」可以看家里其余的食物。';
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      children: [
        JournalCard(
          key: const Key('home-empty'),
          child: Column(
            children: [
              const SizedBox(height: 8),
              const FoodArt(name: '罐子', size: 88),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(detail, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.4, color: BaoColors.inkSoft)),
              if (!hasAny) ...[
                const SizedBox(height: 18),
                BaoButton(key: const Key('add-photo'), label: '拍照添加', icon: Icons.photo_camera_rounded, onPressed: onAdd),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _AddPhotoButton extends StatelessWidget {
  const _AddPhotoButton({required this.onTap, super.key});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '拍照添加',
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: const BoxDecoration(
                color: BaoColors.primary,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Color(0x33C24E2E), blurRadius: 12, offset: Offset(0, 6))],
              ),
              child: const Icon(Icons.photo_camera_rounded, color: Colors.white, size: 34),
            ),
            const SizedBox(height: 4),
            const Text('拍照添加', style: TextStyle(color: BaoColors.primaryDeep, fontWeight: FontWeight.w800, fontSize: 14)),
          ],
        ),
      ),
    );
  }
}
