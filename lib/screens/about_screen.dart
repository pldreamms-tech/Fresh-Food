import 'package:material_ui/material_ui.dart';

import '../theme/bao_theme.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BaoColors.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Row(
              children: [
                IconButton(tooltip: '返回', onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.arrow_back_ios_new_rounded)),
                const Expanded(child: Text('关于这个软件', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900))),
              ],
            ),
            const SizedBox(height: 8),
            const Text('保鲜记', style: logoStyle),
            const SizedBox(height: 8),
            const Text(
              '用来记下家里食物的保质期，并在提醒日的上午 9 点由系统日历闹钟提醒。不开启共享时，记录和照片只在本机。',
              style: TextStyle(fontSize: 18, height: 1.45),
            ),
            const SizedBox(height: 16),
            const Text('版本 1.7.0', style: TextStyle(fontSize: 18, color: BaoColors.inkSoft)),
          ],
        ),
      ),
    );
  }
}
