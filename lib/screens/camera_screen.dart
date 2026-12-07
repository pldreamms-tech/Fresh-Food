import 'dart:io';

import 'package:camera/camera.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../services/ocr_service.dart';
import '../services/photo_store.dart';
import '../theme/bao_theme.dart';
import '../widgets/doodles.dart';
import '../widgets/journal.dart';
import 'food_form_screen.dart';

enum _Phase { opening, needPermission, noCamera, preview, recognizing, success, failure }

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key, this.ocr});

  final OcrService? ocr;

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  final _name = TextEditingController();
  final _picker = ImagePicker();
  CameraController? _controller;
  _Phase _phase = _Phase.opening;
  String? _imagePath;
  String? _error;
  bool _flash = false;
  bool _busy = false;

  OcrService get _ocr => widget.ocr ?? OcrService();

  @override
  void initState() {
    super.initState();
    _openCamera();
  }

  @override
  void dispose() {
    _controller?.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _openCamera() async {
    setState(() => _phase = _Phase.opening);
    final status = await Permission.camera.request();
    if (!mounted) return;
    if (!status.isGranted) {
      setState(() => _phase = _Phase.needPermission);
      return;
    }
    try {
      final cameras = await availableCameras();
      if (!mounted) return;
      if (cameras.isEmpty) {
        setState(() => _phase = _Phase.noCamera);
        return;
      }
      final back = cameras.cast<CameraDescription?>().firstWhere(
        (camera) => camera!.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      )!;
      final controller = CameraController(
        back,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _phase = _Phase.preview;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _phase = _Phase.noCamera);
    }
  }

  Future<void> _toggleFlash() async {
    final controller = _controller;
    if (controller == null) return;
    final next = !_flash;
    try {
      await controller.setFlashMode(next ? FlashMode.torch : FlashMode.off);
      if (mounted) setState(() => _flash = next);
    } catch (_) {}
  }

  Future<void> _shoot() async {
    final controller = _controller;
    if (controller == null || _busy || !controller.value.isInitialized) return;
    setState(() => _busy = true);
    try {
      final shot = await controller.takePicture();
      if (_flash) {
        try {
          await controller.setFlashMode(FlashMode.off);
        } catch (_) {}
        _flash = false;
      }
      await _recognize(shot.path);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _phase = _Phase.failure;
        _error = '没有拍下来，可以再试一次，或从相册选一张。';
      });
    }
  }

  Future<void> _pickGallery() async {
    if (_busy) return;
    final file = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85, maxWidth: 2000);
    if (file == null || !mounted) return;
    await _recognize(file.path);
  }

  Future<void> _recognize(String sourcePath) async {
    setState(() {
      _busy = true;
      _phase = _Phase.recognizing;
      _error = null;
    });
    try {
      final stored = await PhotoStore.persist(sourcePath);
      final old = _imagePath;
      _imagePath = stored;
      if (old != null && old != stored) {
        await PhotoStore.deleteIfOwned(old);
      }
      final name = await _ocr.recognizeName(stored);
      if (!mounted) return;
      if (name == null || name.trim().isEmpty) {
        _name.text = '';
        setState(() {
          _phase = _Phase.failure;
          _busy = false;
        });
      } else {
        _name.text = name;
        setState(() {
          _phase = _Phase.success;
          _busy = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.failure;
        _busy = false;
        _error = null;
      });
    }
  }

  void _manual() {
    _name.text = '';
    setState(() => _phase = _Phase.failure);
  }

  Future<void> _continue() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '请先填写食品名称');
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FoodFormRoute(
          initialName: name,
          initialImagePath: _imagePath,
          popToHomeOnSave: true,
        ),
      ),
    );
  }

  void _skipToForm() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const FoodFormRoute(popToHomeOnSave: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BaoColors.background,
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
                    icon: const Icon(Icons.arrow_back_ios_new_rounded, color: BaoColors.ink),
                  ),
                  const Expanded(
                    child: Text(
                      '拍照识别',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                children: [
                  _finder(),
                  const SizedBox(height: 14),
                  if (_phase == _Phase.recognizing) _recognizingCard(),
                  if (_phase == _Phase.success) _successCard(),
                  if (_phase == _Phase.failure) _failureCard(),
                  if (_phase == _Phase.needPermission) _permissionCard(),
                  if (_phase == _Phase.noCamera) _noCameraCard(),
                  if (_phase == _Phase.preview)
                    const Text(
                      '把包装上的名字放进框里，光线亮一点更好认。',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, height: 1.4, color: BaoColors.inkSoft),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: _bottom(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _finder() {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Container(
            height: 280,
            width: double.infinity,
            color: const Color(0xFFEAD9C6),
            child: _finderBody(),
          ),
        ),
        const Positioned(top: 10, right: 18, child: _TapeLabel(text: '厨房小记')),
      ],
    );
  }

  Widget _finderBody() {
    final path = _imagePath;
    if ((_phase == _Phase.recognizing || _phase == _Phase.success || _phase == _Phase.failure) && path != null) {
      return Image.file(File(path), fit: BoxFit.cover, width: double.infinity, height: 280);
    }
    final controller = _controller;
    if (_phase == _Phase.preview && controller != null && controller.value.isInitialized) {
      final preview = controller.value.previewSize;
      if (preview == null) return CameraPreview(controller);
      return FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: preview.height,
          height: preview.width,
          child: CameraPreview(controller),
        ),
      );
    }
    if (_phase == _Phase.opening) {
      return const Center(child: Text('正在打开相机…', style: TextStyle(fontSize: 16)));
    }
    return const Center(child: Icon(Icons.photo_camera_rounded, size: 48, color: BaoColors.inkSoft));
  }

  Widget _recognizingCard() {
    return const JournalCard(
      child: Row(
        children: [
          SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: BaoColors.primary)),
          SizedBox(width: 12),
          Expanded(child: Text('正在识别中…', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
        ],
      ),
    );
  }

  Widget _successCard() {
    return JournalCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('识别结果', style: TextStyle(fontSize: 15, color: BaoColors.inkSoft)),
          TextField(
            controller: _name,
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: BaoColors.ink),
            decoration: const InputDecoration(
              border: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.zero,
            ),
          ),
          const Row(
            children: [
              Icon(Icons.check_circle_rounded, color: BaoColors.sage, size: 18),
              SizedBox(width: 6),
              Expanded(child: Text('保鲜记已识别，可放心使用', style: TextStyle(fontSize: 14, color: BaoColors.sage))),
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _manual,
              child: const Text('认错了，手动输入', style: TextStyle(fontSize: 16, color: BaoColors.primaryDeep)),
            ),
          ),
          if (_error != null) Text(_error!, style: const TextStyle(color: BaoColors.danger, fontSize: 15)),
        ],
      ),
    );
  }

  Widget _failureCard() {
    return JournalCard(
      color: const Color(0xFFFFF3EA),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: BaoColors.primaryDeep),
              SizedBox(width: 8),
              Expanded(
                child: Text('识别失败，请手动输入', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _error ?? '拍到的图片无法识别，请手动填写食材名称',
            style: const TextStyle(fontSize: 15, height: 1.4, color: BaoColors.inkSoft),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _name,
            autofocus: true,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            decoration: InputDecoration(
              hintText: '例如：纯牛奶',
              hintStyle: const TextStyle(color: BaoColors.inkSoft, fontWeight: FontWeight.w500),
              filled: true,
              fillColor: BaoColors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: BaoColors.line)),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: BaoColors.line),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _permissionCard() {
    return const JournalCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('需要相机才能拍照', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          SizedBox(height: 6),
          Text('也可以从相册选一张包装照片，或者直接手动填写名字。', style: TextStyle(fontSize: 16, height: 1.4)),
        ],
      ),
    );
  }

  Widget _noCameraCard() {
    return const JournalCard(
      child: Text('这台手机暂时打不开相机。可以从相册选图，或手动填写。', style: TextStyle(fontSize: 16, height: 1.4)),
    );
  }

  Widget _bottom() {
    if (_phase == _Phase.success || _phase == _Phase.failure) {
      return BaoButton(label: '确认并继续', icon: Icons.arrow_forward_rounded, onPressed: _busy ? null : _continue);
    }
    if (_phase == _Phase.recognizing || _phase == _Phase.opening) {
      return const SizedBox(height: 56);
    }
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _roundTool(Icons.photo_library_rounded, '相册', _pickGallery),
            _shutter(),
            _roundTool(_flash ? Icons.flash_on_rounded : Icons.flash_off_rounded, '闪光灯', _phase == _Phase.preview ? _toggleFlash : null),
          ],
        ),
        TextButton(onPressed: _skipToForm, child: const Text('跳过，手动填写', style: TextStyle(fontSize: 16, color: BaoColors.primaryDeep))),
        if (_phase == _Phase.needPermission)
          BaoButton(label: '允许使用相机', icon: Icons.photo_camera_rounded, onPressed: _openCamera),
      ],
    );
  }

  Widget _shutter() {
    final enabled = _phase == _Phase.preview && !_busy;
    return GestureDetector(
      onTap: enabled ? _shoot : null,
      child: Container(
        width: 74,
        height: 74,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: enabled ? BaoColors.primary : BaoColors.primarySoft,
          border: Border.all(color: Colors.white, width: 4),
        ),
        child: const Icon(Icons.photo_camera_rounded, color: Colors.white, size: 32),
      ),
    );
  }

  Widget _roundTool(IconData icon, String tip, VoidCallback? onTap) {
    return IconButton.filledTonal(
      tooltip: tip,
      onPressed: onTap,
      style: IconButton.styleFrom(
        backgroundColor: BaoColors.white,
        foregroundColor: BaoColors.primaryDeep,
        minimumSize: const Size(52, 52),
      ),
      icon: Icon(icon),
    );
  }
}

class _TapeLabel extends StatelessWidget {
  const _TapeLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: 0.06,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: const Color(0xFFF6E3C4), borderRadius: BorderRadius.circular(4)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text, style: const TextStyle(color: BaoColors.primaryDeep, fontWeight: FontWeight.w800)),
            const SizedBox(width: 4),
            const HeartDoodle(size: 12),
          ],
        ),
      ),
    );
  }
}
