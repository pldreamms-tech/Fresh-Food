import 'package:material_ui/material_ui.dart';

import '../theme/bao_theme.dart';
import '../widgets/journal.dart';

class MineScreen extends StatelessWidget {
  const MineScreen({
    required this.onOpenReminders,
    required this.onOpenPlaces,
    required this.onOpenShare,
    required this.onOpenAbout,
    super.key,
  });

  final VoidCallback onOpenReminders;
  final VoidCallback onOpenPlaces;
  final VoidCallback onOpenShare;
  final VoidCallback onOpenAbout;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        const Text('我的', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
        const SizedBox(height: 12),
        _entry('提醒', '日历、提醒频率、通知和测试', Icons.notifications_rounded, onOpenReminders),
        _entry('存放地设置', '添加、改名或删除存放地', Icons.kitchen_rounded, onOpenPlaces),
        _entry('家庭共享', '用坚果云和家里其他手机同步', Icons.groups_rounded, onOpenShare),
        _entry('关于这个软件', '版本和这本手账是做什么的', Icons.info_outline_rounded, onOpenAbout),
      ],
    );
  }

  Widget _entry(String title, String detail, IconData icon, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: JournalCard(
        onTap: onTap,
        child: Row(
          children: [
            Icon(icon, color: BaoColors.primaryDeep, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 2),
                  Text(detail, style: const TextStyle(fontSize: 15, color: BaoColors.inkSoft)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: BaoColors.inkSoft),
          ],
        ),
      ),
    );
  }
}
