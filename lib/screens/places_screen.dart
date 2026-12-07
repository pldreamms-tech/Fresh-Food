import 'package:material_ui/material_ui.dart';

import '../navigation.dart';
import '../theme/bao_theme.dart';
import '../widgets/journal.dart';

class PlacesScreen extends StatelessWidget {
  const PlacesScreen({super.key});

  Future<String?> _ask(BuildContext context, String title, String hint, {String initial = ''}) {
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('确定')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = FoodScope.of(context);
    final places = store.places;
    return Scaffold(
      backgroundColor: BaoColors.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Row(
              children: [
                IconButton(tooltip: '返回', onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.arrow_back_ios_new_rounded)),
                const Expanded(child: Text('存放地设置', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900))),
              ],
            ),
            const Text('自己添加家里的存放地。记食品时从这里选。已开启共享时，这份名单会和其他手机对齐。', style: TextStyle(fontSize: 16, height: 1.4, color: BaoColors.inkSoft)),
            const SizedBox(height: 12),
            BaoButton(
              label: '新增存放地',
              icon: Icons.add_rounded,
              onPressed: () async {
                final name = await _ask(context, '新增存放地', '例如：冰箱');
                if (name == null || name.isEmpty) return;
                await store.addPlace(name);
              },
            ),
            const SizedBox(height: 12),
            if (places.isEmpty)
              const JournalCard(child: Text('还没有存放地。', style: TextStyle(fontSize: 18)))
            else
              for (final place in places) ...[
                JournalCard(
                  child: Row(
                    children: [
                      Expanded(child: Text(place, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
                      IconButton(
                        tooltip: '改名',
                        onPressed: () async {
                          final name = await _ask(context, '改名', '新的名称', initial: place);
                          if (name == null || name.isEmpty || name == place) return;
                          await store.renamePlace(place, name);
                        },
                        icon: const Icon(Icons.edit_rounded, color: BaoColors.primaryDeep),
                      ),
                      IconButton(
                        tooltip: '删除',
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (dialogContext) => AlertDialog(
                              title: const Text('删除这个存放地？'),
                              content: Text('「$place」会从名单里去掉。已经记在食品上的地点文字还留着。'),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('再想想')),
                                TextButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('删除')),
                              ],
                            ),
                          );
                          if (ok == true) await store.deletePlace(place);
                        },
                        icon: const Icon(Icons.delete_outline_rounded, color: BaoColors.danger),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
          ],
        ),
      ),
    );
  }
}
