import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../navigation.dart';
import '../services/household_sync.dart';
import '../services/nutstore_exception.dart';
import '../theme/bao_theme.dart';
import '../widgets/journal.dart';

class ShareScreen extends StatefulWidget {
  const ShareScreen({super.key});

  @override
  State<ShareScreen> createState() => _ShareScreenState();
}

class _ShareScreenState extends State<ShareScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  ShareStatus? _status;
  String? _message;
  bool _busy = false;
  bool _hidePassword = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final status = await FoodScope.of(context).sharing.credentials.status();
    if (!mounted) return;
    _email.text = status.email;
    setState(() => _status = status);
  }

  Future<void> _test() async {
    await _run((sharing) => sharing.testConnection(email: _email.text, appPassword: _password.text), success: '连接成功。可以开启共享了。');
  }

  Future<void> _enable() async {
    final store = FoodScope.of(context);
    await _run((sharing) async {
      await sharing.enable(email: _email.text, appPassword: _password.text);
      _password.clear();
      await store.syncQuietly();
    }, success: '共享已开启。家里其他手机填同一个邮箱和应用密码即可。');
  }

  Future<void> _syncNow() async {
    final store = FoodScope.of(context);
    await _run((_) async {
      final note = await store.syncQuietly();
      if (note != null) throw NutstoreException(note);
    }, success: '已经和坚果云对齐。');
  }

  Future<void> _disconnect() async {
    final sharing = FoodScope.of(context).sharing;
    await sharing.disconnect();
    if (!mounted) return;
    setState(() => _message = '已停止共享。这台手机上的食物还在，没有删掉。');
    await _load();
  }

  Future<void> _run(Future<void> Function(HouseholdSync sharing) action, {required String success}) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action(FoodScope.of(context).sharing);
      if (!mounted) return;
      setState(() => _message = success);
      await _load();
    } on NutstoreException catch (error) {
      if (!mounted) return;
      setState(() => _message = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _message = '没有完成。这台手机上的记录还在。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(String url) async {
    final uri = Uri.parse(url);
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      setState(() => _message = '打不开网页，请自己在浏览器打开：$url');
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    final enabled = status?.enabled ?? false;
    return Scaffold(
      backgroundColor: BaoColors.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: '返回',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back_ios_new_rounded),
                ),
                const Expanded(
                  child: Text('家庭共享', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const JournalCard(
              child: Text(
                '一家人可以共用一本食物账。用坚果云免费版就够了。别的家庭请用他们自己的坚果云账号，这样账本只留在你们自己的网盘里。保鲜记不另外注册账号。',
                style: TextStyle(fontSize: 18, height: 1.45),
              ),
            ),
            const SizedBox(height: 12),
            const Text('怎么设置', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            const _SetupStep('1', '用邮箱在坚果云注册。免费套餐就可以。'),
            TextButton(
              onPressed: () => _open('https://www.jianguoyun.com/'),
              child: const Text('打开坚果云注册', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            const _SetupStep('2', '登录后打开：账户信息 → 安全选项 → 第三方应用管理 → 添加应用密码。名称填「保鲜记」。应用密码只显示一次，请记下来。'),
            TextButton(
              onPressed: () => _open('https://help.jianguoyun.com/?p=2064'),
              child: const Text('查看坚果云官方说明', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            const _SetupStep('3', '家里每台手机都登录同一个坚果云账号：邮箱相同，应用密码也相同。不要把登录密码填进来。'),
            const SizedBox(height: 8),
            JournalCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('连接坚果云', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 6),
                  const Text(
                    '这里填的不是接口密钥，也不是坚果云登录密码，而是上面生成的应用密码。',
                    style: TextStyle(fontSize: 16, height: 1.4, color: BaoColors.inkSoft),
                  ),
                  const SizedBox(height: 12),
                  const Text('账号', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    style: const TextStyle(fontSize: 18),
                    decoration: const InputDecoration(hintText: '注册坚果云的邮箱'),
                  ),
                  const SizedBox(height: 10),
                  const Text('应用密码', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  TextField(
                    controller: _password,
                    obscureText: _hidePassword,
                    autocorrect: false,
                    style: const TextStyle(fontSize: 18),
                    decoration: InputDecoration(
                      hintText: enabled ? '要更换时再填写' : '第三方应用密码',
                      suffixIcon: IconButton(
                        tooltip: _hidePassword ? '显示' : '隐藏',
                        onPressed: () => setState(() => _hidePassword = !_hidePassword),
                        icon: Icon(_hidePassword ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text('网盘地址已经设好，不用自己找：', style: TextStyle(fontSize: 15, color: BaoColors.inkSoft)),
                  const SizedBox(height: 4),
                  const SelectableText(
                    NutstoreCredentials.webDavUrl,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: BaoColors.ink),
                  ),
                  if (enabled) ...[
                    const SizedBox(height: 8),
                    Text(
                      status?.lastSync == null ? '还没有成功同步过。' : '上次同步：${_clock(status!.lastSync!)}',
                      style: const TextStyle(fontSize: 16),
                    ),
                  ],
                  if (_message != null) ...[
                    const SizedBox(height: 8),
                    Text(_message!, style: const TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.w700)),
                  ],
                  const SizedBox(height: 12),
                  BaoButton(label: _busy ? '请稍等…' : '测试连接', icon: Icons.wifi_tethering_rounded, filled: false, onPressed: _busy ? null : _test),
                  const SizedBox(height: 8),
                  if (!enabled)
                    BaoButton(label: _busy ? '请稍等…' : '开启共享', icon: Icons.cloud_done_rounded, onPressed: _busy ? null : _enable)
                  else ...[
                    BaoButton(label: _busy ? '请稍等…' : '立即同步', icon: Icons.sync_rounded, onPressed: _busy ? null : _syncNow),
                    const SizedBox(height: 8),
                    BaoButton(label: '停止共享', icon: Icons.link_off_rounded, filled: false, onPressed: _busy ? null : _disconnect),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            const JournalCard(
              child: Text(
                '没网时照常记在这台手机上，有网再同步。同一条食物如果两台手机都改了，留下改得更多的那一版；改的次数一样，就留下时间更晚的那一版。一台手机新加的，不会被另一台整本盖掉。照片有变化才上传，其他手机同步后能看到同一张。已吃完仍保留记录和照片。删除则会从坚果云去掉这条记录和照片，其他手机下次同步也会删掉，不会把已删的再加回来。停止共享不会删除本机的食物和照片。每台手机仍按到期日自己提醒。',
                style: TextStyle(fontSize: 16, height: 1.45),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _clock(DateTime time) {
    final local = time.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.year}-$month-$day $hour:$minute';
  }
}

class _SetupStep extends StatelessWidget {
  const _SetupStep(this.index, this.text);

  final String index;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(index, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: BaoColors.primaryDeep)),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 18, height: 1.45))),
        ],
      ),
    );
  }
}
