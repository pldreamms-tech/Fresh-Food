import 'package:material_ui/material_ui.dart';

import '../logic/reminder_frequency.dart';
import '../services/calendar_service.dart';
import '../theme/bao_theme.dart';
import '../widgets/journal.dart';

class RemindersScreen extends StatefulWidget {
  const RemindersScreen({
    required this.notificationsOn,
    this.exactAlarmOn,
    required this.onEnable,
    required this.onTestNotification,
    required this.onClearCalendarTest,
    required this.calendarOn,
    this.calendarHint,
    required this.onCalendarChanged,
    required this.onOpenCalendarSettings,
    required this.frequency,
    required this.onFrequency,
    super.key,
  });

  final bool? notificationsOn;
  final bool? exactAlarmOn;
  final bool? calendarOn;
  final String? calendarHint;
  final VoidCallback onEnable;
  final Future<ReminderTestResult> Function() onTestNotification;
  final Future<void> Function() onClearCalendarTest;
  final Future<CalendarToggleResult> Function(bool enabled) onCalendarChanged;
  final Future<void> Function() onOpenCalendarSettings;
  final SoonFrequency frequency;
  final Future<void> Function(SoonFrequency frequency) onFrequency;

  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

class _FrequencyCard extends StatelessWidget {
  const _FrequencyCard({required this.selected, required this.onSelected});

  final SoonFrequency selected;
  final ValueChanged<SoonFrequency>? onSelected;

  @override
  Widget build(BuildContext context) {
    return JournalCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('临期之后怎么提醒', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          const Text(
            '三项里只能选一个。改完后，已经临期的食物会马上按新的方式更新日历闹钟，不会留下旧的重复提醒。',
            style: TextStyle(fontSize: 16, height: 1.4, color: BaoColors.inkSoft),
          ),
          const SizedBox(height: 12),
          _choice(SoonFrequency.once, '只提醒一次', '临期后只提醒这一次，之后不再另写闹钟。'),
          _choice(SoonFrequency.every3, '每三天提醒', '从下一个早上 9 点起，每三天由日历闹钟再响一次。'),
          _choice(SoonFrequency.daily, '每天提醒', '从下一个早上 9 点起，每天由日历闹钟再响一次。'),
        ],
      ),
    );
  }

  Widget _choice(SoonFrequency value, String title, String detail) {
    final on = selected == value;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: on ? BaoColors.primary : const Color(0xFFF6EFE6),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onSelected == null ? null : () => onSelected!(value),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(on ? Icons.check_circle_rounded : Icons.circle_outlined, color: on ? Colors.white : BaoColors.primaryDeep),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: on ? Colors.white : BaoColors.ink),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        detail,
                        style: TextStyle(fontSize: 15, height: 1.3, color: on ? Colors.white : BaoColors.inkSoft),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RemindersScreenState extends State<RemindersScreen> {
  bool _testing = false;
  bool _calendarBusy = false;

  Future<void> _runTest() async {
    setState(() => _testing = true);
    final result = await widget.onTestNotification();
    if (!mounted) return;
    setState(() => _testing = false);
    final reached = result.notificationSent || result.calendarWritten;
    bool? heard;
    if (reached) {
      heard = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('收到测试提醒了吗？'),
          content: Text(_testBody(result)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('没有收到')),
            TextButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('收到了')),
          ],
        ),
      );
    }
    await widget.onClearCalendarTest();
    if (!mounted) return;
    final missed = !result.notificationSent || heard == false;
    final calendarBlocked = result.calendarDenied || result.noCalendar || (!result.calendarEnabled && heard != true);
    if (missed || calendarBlocked) {
      await _showGuide(result: result, missedNotification: missed);
    }
  }

  String _testBody(ReminderTestResult result) {
    final lines = <String>[];
    if (result.notificationSent) {
      lines.add('通知栏里应出现：「这是一条测试提醒，说明通知是通的。」');
    }
    if (result.calendarWritten) {
      lines.add('系统日历里还有一条大约两分钟后的测试提醒，并且已打开该条的闹钟提醒。想确认会响，可以等它响完再点。点任何结果后，这条测试日程都会删掉。');
    }
    if (!result.calendarEnabled) {
      lines.add('系统日历提醒当前是关的。打开下面的开关后，到期提醒会写进日历，并打开该条的闹钟提醒。');
    } else if (!result.calendarWritten && !result.calendarDenied && !result.noCalendar) {
      lines.add('这次没有把带闹钟的日程写进日历，可以再试一次。');
    }
    return lines.join('\n\n');
  }

  Future<void> _showGuide({required ReminderTestResult result, required bool missedNotification}) async {
    final parts = <String>[];
    if (missedNotification) {
      parts.add(
        '应用自己预约的通知如果没收到，可以逐项看一下。下面这些只影响应用内通知，系统日历的闹钟不依赖它们：\n'
        '1. 系统里已允许本应用发送通知。\n'
        '2. 允许本应用在后台运行。\n'
        '3. 若系统设置里有「自启动」或「自动启动」，请允许。\n'
        '4. 电池或省电设置里，把本应用设为「无限制」，不要限制后台耗电。部分手机的系统设置里还有自启动、后台运行或省电限制。\n'
        '5. 不要强制停止本应用。',
      );
    }
    if (!result.calendarEnabled) {
      parts.add('更稳妥的办法是打开「用系统日历提醒」。写入时会同时打开该条的闹钟提醒，到点由日历闹钟响，即使保鲜记没有在后台运行也能提醒。日历闹钟不需要再去开自启动或省电无限制。');
    } else if (result.calendarDenied) {
      parts.add(
        '没有日历权限，保鲜记就不能把到期提醒写进系统日历。只靠应用通知的话，手机在后台时可能响不了。请到系统设置里允许本应用读取和写入日历。这项权限只用来添加、更新和删除保鲜记自己的到期提醒，不会查看或改动你的其他日程。',
      );
    } else if (result.noCalendar) {
      parts.add('系统不允许创建保鲜记自己的日历，这次没有写入。请先在系统里准备好一个可写日历后再试。不会改动你已有的其他日程。');
    }
    parts.add('改完后可以再点一次「提醒测试」。');
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(missedNotification ? '还是没收到' : '日历提醒还没写上'),
        content: Text(parts.join('\n\n'), style: const TextStyle(fontSize: 16, height: 1.45)),
        actions: [
          if (result.calendarDenied)
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                widget.onOpenCalendarSettings();
              },
              child: const Text('去授权'),
            ),
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('知道了')),
        ],
      ),
    );
  }

  Future<void> _chooseFrequency(SoonFrequency value) async {
    if (value == widget.frequency) return;
    setState(() => _calendarBusy = true);
    await widget.onFrequency(value);
    if (!mounted) return;
    setState(() => _calendarBusy = false);
  }

  Future<void> _toggleCalendar(bool value) async {
    setState(() => _calendarBusy = true);
    final result = await widget.onCalendarChanged(value);
    if (!mounted) return;
    setState(() => _calendarBusy = false);
    if (result.message == null || result.message!.isEmpty) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(result.on ? '日历提醒' : '还不能写入日历'),
        content: Text(result.message!, style: const TextStyle(fontSize: 16, height: 1.45)),
        actions: [
          if (!result.on)
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                widget.onOpenCalendarSettings();
              },
              child: const Text('去授权'),
            ),
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('知道了')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: '返回',
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back_ios_new_rounded),
            ),
            const Expanded(child: Text('提醒', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: BaoColors.ink))),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          '还没临期时，第一次提醒仍是到期前 30 天的早上 9 点。进入临期后，按下面选的方式继续提醒，直到点「已吃完」。',
          style: TextStyle(fontSize: 16, height: 1.4, color: BaoColors.inkSoft),
        ),
        const SizedBox(height: 14),
        _FrequencyCard(selected: widget.frequency, onSelected: _calendarBusy ? null : _chooseFrequency),
        const SizedBox(height: 12),
        JournalCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.notificationsOn == null
                    ? '正在检查通知…'
                    : (widget.notificationsOn! ? '通知已开启' : '通知未开启'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                widget.notificationsOn == false
                    ? '系统里还没允许本应用发通知。点「通知设置」打开本应用的通知页。'
                    : '通知开关只看系统是否允许本应用发通知。',
                style: const TextStyle(fontSize: 16, height: 1.4, color: BaoColors.inkSoft),
              ),
              const SizedBox(height: 12),
              BaoButton(
                label: '通知设置',
                icon: Icons.notifications_rounded,
                filled: widget.notificationsOn == false,
                onPressed: widget.onEnable,
              ),
              if (widget.notificationsOn == true && widget.exactAlarmOn == false) ...[
                const SizedBox(height: 8),
                const Text(
                  '精确闹钟未允许。提醒仍会发出，时间可能晚几分钟。这不是通知没开。',
                  style: TextStyle(fontSize: 16, height: 1.4, color: BaoColors.inkSoft),
                ),
              ],
              const SizedBox(height: 8),
              BaoButton(
                label: _testing ? '正在发送…' : '提醒测试',
                icon: Icons.campaign_rounded,
                filled: false,
                onPressed: _testing ? null : _runTest,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Expanded(
                    child: Text('用系统日历提醒', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  ),
                  Switch(
                    value: widget.calendarOn == true,
                    activeThumbColor: BaoColors.primary,
                    activeTrackColor: BaoColors.primarySoft,
                    onChanged: widget.calendarOn == null || _calendarBusy ? null : _toggleCalendar,
                  ),
                ],
              ),
              Text(
                widget.calendarOn == null
                    ? '正在检查日历权限…'
                    : '会在系统日历中创建本应用的到期提醒，并同时打开该条的闹钟提醒。到点由日历闹钟响，即使保鲜记没有在后台运行也能提醒。只添加、更新和删除保鲜记自己的提醒，不查看、不改动其他日程。授予日历权限后默认开启。',
                style: const TextStyle(fontSize: 16, height: 1.4, color: BaoColors.inkSoft),
              ),
              if (widget.calendarHint != null && widget.calendarHint!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(widget.calendarHint!, style: const TextStyle(fontSize: 16, height: 1.4, color: BaoColors.primaryDeep)),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          '每条食品的提醒日期在编辑那条食品时修改。这里的频率，是进入提醒日之后怎么继续响。',
          style: TextStyle(fontSize: 16, height: 1.4, color: BaoColors.inkSoft),
        ),
      ],
    );
  }
}
