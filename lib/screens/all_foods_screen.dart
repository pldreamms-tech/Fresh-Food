import 'package:material_ui/material_ui.dart';

import '../logic/expiry.dart';
import '../models/food_item.dart';
import '../theme/bao_theme.dart';
import '../widgets/journal.dart';

enum EatenFilter { active, finished, all }

class AllFoodsScreen extends StatefulWidget {
  const AllFoodsScreen({required this.items, required this.places, required this.today, required this.onOpen, super.key});

  final List<FoodItem> items;
  final List<String> places;
  final DateTime today;
  final void Function(FoodItem item) onOpen;

  @override
  State<AllFoodsScreen> createState() => _AllFoodsScreenState();
}

class _AllFoodsScreenState extends State<AllFoodsScreen> {
  final TextEditingController _query = TextEditingController();
  EatenFilter _eaten = EatenFilter.active;
  String? _place;
  DateTime? _from;
  DateTime? _until;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<FoodItem> get _visible {
    final needle = _query.text.trim();
    final rows = widget.items.where((item) {
      if (item.deletedAt != null) return false;
      final eatenOk = switch (_eaten) {
        EatenFilter.active => item.finishedAt == null,
        EatenFilter.finished => item.finishedAt != null,
        EatenFilter.all => true,
      };
      if (!eatenOk) return false;
      if (needle.isNotEmpty && !item.name.contains(needle)) return false;
      if (_place != null && item.location != _place) return false;
      final expiry = dateOnly(item.expiryDate);
      if (_from != null && expiry.isBefore(dateOnly(_from!))) return false;
      if (_until != null && expiry.isAfter(dateOnly(_until!))) return false;
      return true;
    }).toList();
    if (_eaten == EatenFilter.finished) {
      rows.sort((a, b) => (b.finishedAt ?? b.createdAt).compareTo(a.finishedAt ?? a.createdAt));
    } else {
      rows.sort((a, b) => compareByUrgency(a, b, widget.today));
    }
    return rows;
  }

  Future<void> _pickRange({required bool from}) async {
    final current = from ? _from : _until;
    final picked = await showDatePicker(
      context: context,
      locale: const Locale('zh', 'CN'),
      initialDate: current ?? widget.today,
      firstDate: DateTime(2020),
      lastDate: DateTime(2045, 12, 31),
      helpText: from ? '到期日起' : '到期日止',
      cancelText: '取消',
      confirmText: '确定',
    );
    if (picked == null) return;
    setState(() {
      if (from) {
        _from = dateOnly(picked);
      } else {
        _until = dateOnly(picked);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    final places = {...widget.places, for (final item in widget.items) item.location.trim()}.where((name) => name.isNotEmpty).toList()..sort();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        const Text('所有食品', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        TextField(
          key: const Key('food-search'),
          controller: _query,
          onChanged: (_) => setState(() {}),
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          decoration: InputDecoration(
            hintText: '搜索名称',
            prefixIcon: const Icon(Icons.search_rounded),
            filled: true,
            fillColor: BaoColors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: BaoColors.line)),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _chip('未吃完', _eaten == EatenFilter.active, () => setState(() => _eaten = EatenFilter.active)),
            _chip('已吃完', _eaten == EatenFilter.finished, () => setState(() => _eaten = EatenFilter.finished)),
            _chip('全部', _eaten == EatenFilter.all, () => setState(() => _eaten = EatenFilter.all)),
          ],
        ),
        const SizedBox(height: 12),
        const Text('存放地', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _chip('不限地点', _place == null, () => setState(() => _place = null)),
            for (final place in places) _chip(place, _place == place, () => setState(() => _place = place)),
          ],
        ),
        const SizedBox(height: 12),
        const Text('保质期到期日', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: _dateButton('从', _from, () => _pickRange(from: true))),
            const SizedBox(width: 8),
            Expanded(child: _dateButton('到', _until, () => _pickRange(from: false))),
          ],
        ),
        if (_from != null || _until != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: () => setState(() { _from = null; _until = null; }), child: const Text('清除日期', style: TextStyle(fontSize: 16))),
          ),
        const SizedBox(height: 8),
        if (visible.isEmpty)
          const JournalCard(child: Text('没有符合条件的食品。', style: TextStyle(fontSize: 18)))
        else
          for (final item in visible) ...[
            JournalCard(
              onTap: () => widget.onOpen(item),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  Text(
                    item.finishedAt == null
                        ? '${daysLabel(daysRemaining(item.expiryDate, widget.today))} · ${formatYmd(item.expiryDate)}'
                        : '已吃完 · ${formatYmd(item.finishedAt!)}',
                    style: const TextStyle(fontSize: 16, color: BaoColors.inkSoft),
                  ),
                  const SizedBox(height: 2),
                  Text('${item.location} · 提醒 ${formatYmd(effectiveRemindDay(item))}', style: const TextStyle(fontSize: 16)),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return ActionChip(
      label: Text(label, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: selected ? Colors.white : BaoColors.ink)),
      backgroundColor: selected ? BaoColors.primary : BaoColors.white,
      side: const BorderSide(color: BaoColors.line),
      onPressed: onTap,
    );
  }

  Widget _dateButton(String label, DateTime? value, VoidCallback onTap) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56), side: const BorderSide(color: BaoColors.line)),
      child: Text(
        value == null ? label : '$label ${formatYmd(value)}',
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: BaoColors.ink),
      ),
    );
  }
}
