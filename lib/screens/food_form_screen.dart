import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../logic/expiry.dart';
import '../logic/shelf_life.dart';
import '../models/food_item.dart';
import '../navigation.dart';
import '../services/photo_store.dart';
import '../theme/bao_theme.dart';
import '../widgets/doodles.dart';
import '../widgets/journal.dart';

class FoodFormRoute extends StatelessWidget {
  const FoodFormRoute({
    super.key,
    this.existing,
    this.initialName,
    this.initialImagePath,
    this.popToHomeOnSave = false,
  });

  final FoodItem? existing;
  final String? initialName;
  final String? initialImagePath;
  final bool popToHomeOnSave;

  @override
  Widget build(BuildContext context) {
    final store = FoodScope.of(context);
    return FoodFormScreen(
      existing: existing,
      initialName: initialName ?? existing?.name ?? '',
      initialImagePath: initialImagePath ?? existing?.imagePath,
      places: store.places,
      onSubmit: (draft) async {
        final outcome = existing == null
            ? await store.create(draft)
            : await store.updateDraft(existing!, draft);
        if (!context.mounted) return;
        if (!outcome.notificationsEnabled) {
          await showDialog<void>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: const Text('食物已经记下了'),
              content: const Text('通知权限没打开，所以到时候手机不会响。可以现在去系统设置里打开。'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('先这样')),
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                    store.notifications.openNotificationSettings();
                  },
                  child: const Text('去打开'),
                ),
              ],
            ),
          );
        }
        if (!context.mounted) return;
        final navigator = Navigator.of(context);
        if (popToHomeOnSave) {
          navigator.popUntil((route) => route.isFirst);
        } else {
          navigator.pop();
        }
        rootMessengerKey.currentState?.showSnackBar(SnackBar(content: Text(outcome.message)));
      },
    );
  }
}

class FoodFormScreen extends StatefulWidget {
  const FoodFormScreen({
    required this.initialName,
    required this.onSubmit,
    super.key,
    this.existing,
    this.initialImagePath,
    this.places = const [],
  });

  final FoodItem? existing;
  final String initialName;
  final String? initialImagePath;
  final List<String> places;
  final Future<void> Function(FoodDraft draft) onSubmit;

  @override
  State<FoodFormScreen> createState() => _FoodFormScreenState();
}

class _FoodFormScreenState extends State<FoodFormScreen> {
  late final TextEditingController _name = TextEditingController(text: widget.initialName);
  late final TextEditingController _years = TextEditingController(text: _shelfText(widget.existing?.shelfYears));
  late final TextEditingController _months = TextEditingController(text: _shelfText(widget.existing?.shelfMonths));
  late final TextEditingController _days = TextEditingController(text: _shelfText(widget.existing?.shelfDays));
  late final TextEditingController _leadDays = TextEditingController(text: '30');
  late DateTime? _production = widget.existing == null ? dateOnly(DateTime.now()) : dateOnly(widget.existing!.productionDate);
  late DateTime? _expiry = widget.existing == null ? null : dateOnly(widget.existing!.expiryDate);
  late String _location = widget.existing?.location ?? '';
  late DateTime? _remind = widget.existing?.remindOn ?? (widget.existing == null ? null : defaultRemindDay(widget.existing!.expiryDate));
  late bool _remindLocked = widget.existing?.remindOn != null;
  late StorageMethod _method = widget.existing?.method ?? StorageMethod.cold;
  late String? _imagePath = _existingPhoto(widget.initialImagePath);
  final ImagePicker _picker = ImagePicker();
  String? _error;
  bool _saving = false;
  bool _picking = false;

  static String? _existingPhoto(String? path) {
    if (path == null || path.isEmpty) return null;
    return File(path).existsSync() ? path : null;
  }

  bool get _editing => widget.existing != null;

  static String _shelfText(int? value) => value == null ? '' : '$value';

  @override
  void dispose() {
    _name.dispose();
    _years.dispose();
    _leadDays.dispose();
    _months.dispose();
    _days.dispose();
    super.dispose();
  }

  void _applyDuration() {
    try {
      final life = parseShelfLife(_years.text, _months.text, _days.text);
      if (life == null || _production == null) return;
      _expiry = addCalendarDuration(_production!, life);
      _followExpiry();
    } on FormatException {
      // Leave the expiry date until the numbers are valid.
    }
  }

  void _setMethod(StorageMethod method) {
    setState(() => _method = method);
  }

  void _followExpiry() {
    if (_remindLocked || _expiry == null) return;
    final lead = int.tryParse(_leadDays.text.trim());
    final days = lead == null || lead < 0 ? 30 : lead;
    _remind = dateOnly(_expiry!).subtract(Duration(days: days));
  }

  Future<void> _addPlace() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('新增存放地'),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          decoration: const InputDecoration(hintText: '例如：冰箱'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('添加')),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty || !mounted) return;
    await FoodScope.of(context).addPlace(name);
    if (!mounted) return;
    setState(() => _location = name);
  }

  Future<void> _pickDate({required bool expiry}) async {
    final current = expiry ? _expiry : _production;
    final first = DateTime(2020);
    final last = DateTime(2045, 12, 31);
    final picked = await showDatePicker(
      context: context,
      locale: const Locale('zh', 'CN'),
      initialDate: current ?? _production ?? DateTime.now(),
      firstDate: first,
      lastDate: last,
      helpText: expiry ? '选择保质期' : '选择生产日期',
      cancelText: '取消',
      confirmText: '确定',
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(primary: BaoColors.primary, onPrimary: Colors.white),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
    if (picked == null) return;
    setState(() {
      if (expiry) {
        _expiry = dateOnly(picked);
        _followExpiry();
      } else {
        _production = dateOnly(picked);
        _applyDuration();
      }
      _error = null;
    });
  }

  String? _validate() {
    if (_name.text.trim().isEmpty) return '请填写食品名称';
    if (_production == null) return '请选择生产日期';
    try {
      parseShelfLife(_years.text, _months.text, _days.text);
    } on FormatException catch (error) {
      return error.message;
    }
    if (_expiry == null) return '请选择保质期至，或填写保质期时长';
    if (dateOnly(_expiry!).isBefore(dateOnly(_production!))) return '保质期应不早于生产日期';
    if (_location.trim().isEmpty) return '请选择存放地';
    if (_remind != null && dateOnly(_remind!).isAfter(dateOnly(_expiry!))) return '提醒日期不能晚于保质期';
    return null;
  }

  ShelfLife? _shelfLifeOrNull() => parseShelfLife(_years.text, _months.text, _days.text);

  Future<void> _capture(ImageSource source) async {
    if (_picking || _saving) return;
    if (source == ImageSource.camera) {
      final status = await Permission.camera.request();
      if (!status.isGranted) {
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('需要相机才能拍照'),
            content: const Text('也可以从相册选择一张当初拍过的照片。'),
            actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('知道了'))],
          ),
        );
        return;
      }
    }
    setState(() => _picking = true);
    try {
      final file = await _picker.pickImage(source: source, imageQuality: 85, maxWidth: 2000);
      if (file == null || !mounted) return;
      final stored = await PhotoStore.persist(file.path);
      final previous = _imagePath;
      if (!mounted) return;
      setState(() => _imagePath = stored);
      if (previous != null && previous != stored && previous != widget.initialImagePath) {
        await PhotoStore.deleteIfOwned(previous);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = '没有拿到照片，请再试一次，或从相册选择。');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _removePhoto() async {
    final previous = _imagePath;
    setState(() => _imagePath = null);
    if (previous != null && previous != widget.initialImagePath) {
      await PhotoStore.deleteIfOwned(previous);
    }
  }

  Future<void> _save() async {
    final error = _validate();
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final life = _shelfLifeOrNull();
      var imagePath = _imagePath;
      if (imagePath != null && !imagePath.contains('${Platform.pathSeparator}photos${Platform.pathSeparator}')) {
        imagePath = await PhotoStore.persist(imagePath);
        _imagePath = imagePath;
      }
      await widget.onSubmit(
        FoodDraft(
          name: _name.text.trim(),
          productionDate: _production!,
          expiryDate: _expiry!,
          method: _method,
          location: _location.trim(),
          imagePath: imagePath,
          remindOn: _remind ?? (_expiry == null ? null : defaultRemindDay(_expiry!)),
          shelfYears: life?.years,
          shelfMonths: life?.months,
          shelfDays: life?.days,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = '没有保存成功，请再试一次。');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BaoColors.background,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 12, 0),
              child: Row(
                children: [
                  IconButton(
                    tooltip: '返回',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back_ios_new_rounded),
                  ),
                  const Expanded(
                    child: Column(
                      children: [
                        Text('保鲜记', style: TextStyle(fontFamily: 'MaShanZheng', fontSize: 28, height: 1, color: BaoColors.primaryDeep)),
                        Text('厨房手账', style: TextStyle(fontSize: 13, color: BaoColors.inkSoft)),
                      ],
                    ),
                  ),
                  const Icon(Icons.edit_calendar_rounded, color: BaoColors.primaryDeep),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                children: [
                  Text(_editing ? '编辑食品' : '添加食品', style: Theme.of(context).textTheme.titleLarge),
                  const BrushUnderline(width: 92),
                  const SizedBox(height: 14),
                  _photoBlock(),
                  _block(
                    icon: Icons.kitchen_rounded,
                    label: '食品名称',
                    child: TextField(
                      key: const Key('food-name'),
                      controller: _name,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                      decoration: const InputDecoration(
                        hintText: '例如：纯牛奶',
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                  ),
                  _dateBlock('生产日期', _production, () => _pickDate(expiry: false), Icons.calendar_month_rounded),
                  _block(
                    icon: Icons.timelapse_rounded,
                    label: '保质期时长',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _durationField(_years, '年', const Key('shelf-years')),
                            _durationField(_months, '月', const Key('shelf-months')),
                            _durationField(_days, '天', const Key('shelf-days')),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          '填了年、月、天，就会按生产日期算出到期日。不填也可以，直接选下面的日期。',
                          style: TextStyle(fontSize: 14, height: 1.35, color: BaoColors.inkSoft),
                        ),
                      ],
                    ),
                  ),
                  _dateBlock('保质期至', _expiry, () => _pickDate(expiry: true), Icons.event_available_rounded),
                  _reminderBlock(),
                  _block(
                    icon: Icons.ac_unit_rounded,
                    label: '保存方式',
                    child: Row(
                      children: [
                        for (final method in StorageMethod.values)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 3),
                              child: _MethodPill(
                                label: method.label,
                                selected: _method == method,
                                onTap: () => _setMethod(method),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  _block(
                    icon: Icons.kitchen_rounded,
                    label: '存放地',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_placeOptions.isEmpty)
                          const Text('还没有存放地。点下面添加一个。', style: TextStyle(fontSize: 16, height: 1.35, color: BaoColors.inkSoft))
                        else
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final place in _placeOptions)
                                ActionChip(
                                  key: Key('place-$place'),
                                  label: Text(place, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                                  backgroundColor: _location == place ? BaoColors.primary : BaoColors.white,
                                  labelStyle: TextStyle(color: _location == place ? Colors.white : BaoColors.ink),
                                  side: const BorderSide(color: BaoColors.line),
                                  onPressed: () => setState(() => _location = place),
                                ),
                            ],
                          ),
                        const SizedBox(height: 8),
                        BaoButton(label: '新增存放地', icon: Icons.add_rounded, filled: false, onPressed: _addPlace),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Stack(
                    clipBehavior: Clip.none,
                    children: [
                      JournalCard(
                        color: Color(0xFFF8EBD2),
                        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Row(
                          children: [
                            Icon(Icons.notifications_rounded, color: BaoColors.primaryDeep),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '到期前 30 天的上午 9 点提醒。不足 30 天则保存后尽快提醒。打开系统日历后，会同时打开该条的闹钟提醒。',
                                style: TextStyle(fontSize: 15, height: 1.35),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Positioned(top: -6, left: 28, child: WashiTape(width: 36)),
                    ],
                  ),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  _error!,
                  key: const Key('form-error'),
                  style: const TextStyle(color: BaoColors.danger, fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: BaoButton(
                key: const Key('save-button'),
                label: _saving ? '正在保存…' : (_editing ? '保存修改' : '保存并开启提醒'),
                icon: Icons.check_circle_rounded,
                onPressed: _saving ? null : _save,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _photoBlock() {
    final path = _imagePath;
    final hasPhoto = path != null && File(path).existsSync();
    return _block(
      icon: Icons.photo_camera_rounded,
      label: '照片',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasPhoto)
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.file(File(path), height: 180, width: double.infinity, fit: BoxFit.cover),
            )
          else
            Container(
              height: 120,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFF6EFE6),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Text('无照片', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: BaoColors.inkSoft)),
            ),
          const SizedBox(height: 10),
          if (hasPhoto) ...[
            BaoButton(
              label: _picking ? '请稍等…' : '重拍',
              icon: Icons.photo_camera_rounded,
              onPressed: _picking ? null : () => _capture(ImageSource.camera),
            ),
            const SizedBox(height: 8),
            BaoButton(
              label: '从相册更换',
              icon: Icons.photo_library_rounded,
              filled: false,
              onPressed: _picking ? null : () => _capture(ImageSource.gallery),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(onPressed: _picking ? null : _removePhoto, child: const Text('移除照片')),
            ),
          ] else ...[
            BaoButton(
              label: _picking ? '请稍等…' : '拍照',
              icon: Icons.photo_camera_rounded,
              onPressed: _picking ? null : () => _capture(ImageSource.camera),
            ),
            const SizedBox(height: 8),
            BaoButton(
              label: '从相册选择',
              icon: Icons.photo_library_rounded,
              filled: false,
              onPressed: _picking ? null : () => _capture(ImageSource.gallery),
            ),
          ],
        ],
      ),
    );
  }

  List<String> get _placeOptions {
    final names = {...widget.places};
    if (_location.trim().isNotEmpty) names.add(_location.trim());
    final sorted = names.toList()..sort();
    return sorted;
  }

  Future<void> _pickRemindDate() async {
    if (_expiry == null) return;
    final picked = await showDatePicker(
      context: context,
      locale: const Locale('zh', 'CN'),
      initialDate: _remind ?? defaultRemindDay(_expiry!),
      firstDate: DateTime(2020),
      lastDate: dateOnly(_expiry!),
      helpText: '选择提醒日期',
      cancelText: '取消',
      confirmText: '确定',
    );
    if (picked == null) return;
    setState(() {
      _remindLocked = true;
      _remind = dateOnly(picked);
      _leadDays.text = '${dateOnly(_expiry!).difference(dateOnly(picked)).inDays}';
      _error = null;
    });
  }

  Widget _reminderBlock() {
    return _block(
      icon: Icons.notifications_rounded,
      label: '提醒日期',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _remind == null ? '先选择保质期' : '${formatYmd(_remind!)}  上午 9 点',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          const Text('默认是到期日前 30 天，也就是大约 1 个月。可以改天数，或直接选日期。', style: TextStyle(fontSize: 15, height: 1.35, color: BaoColors.inkSoft)),
          const SizedBox(height: 8),
          Row(
            children: [
              const Text('提前', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(width: 8),
              SizedBox(
                width: 72,
                child: TextField(
                  key: const Key('remind-lead'),
                  controller: _leadDays,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                  decoration: const InputDecoration(isDense: true),
                  onChanged: (_) {
                    setState(() {
                      _remindLocked = false;
                      _followExpiry();
                      _error = null;
                    });
                  },
                ),
              ),
              const SizedBox(width: 8),
              const Text('天', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 8),
          BaoButton(label: '修改提醒日期', icon: Icons.edit_calendar_rounded, filled: false, onPressed: _expiry == null ? null : _pickRemindDate),
        ],
      ),
    );
  }

  Widget _durationField(TextEditingController controller, String unit, Key key) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                key: key,
                controller: controller,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                decoration: InputDecoration(
                  hintText: '0',
                  hintStyle: const TextStyle(color: BaoColors.inkSoft, fontWeight: FontWeight.w600),
                  filled: true,
                  fillColor: const Color(0xFFF6EFE6),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
                onChanged: (_) {
                  setState(() {
                    _error = null;
                    _applyDuration();
                  });
                },
              ),
            ),
            const SizedBox(width: 4),
            Text(unit, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }

  Widget _dateBlock(String label, DateTime? value, VoidCallback onTap, IconData icon) {
    return _block(
      icon: icon,
      label: label,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  value == null ? '请选择日期' : formatYmd(value),
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: value == null ? BaoColors.inkSoft : BaoColors.ink,
                  ),
                ),
              ),
              const Icon(Icons.calendar_month_rounded, color: BaoColors.primaryDeep),
            ],
          ),
        ),
      ),
    );
  }

  Widget _block({required IconData icon, required String label, required Widget child}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: JournalCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: BaoColors.primaryDeep),
                const SizedBox(width: 6),
                Text(label, style: const TextStyle(fontSize: 14, color: BaoColors.inkSoft)),
              ],
            ),
            const SizedBox(height: 4),
            child,
          ],
        ),
      ),
    );
  }
}

class _MethodPill extends StatelessWidget {
  const _MethodPill({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? BaoColors.primary : const Color(0xFFF6EFE6),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          height: 42,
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
    );
  }
}
