import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/share/share_intake.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/current_day_provider.dart';
import '../logic/meal_time.dart';
import '../models/meal.dart';
import '../providers/meal_provider.dart';

class CaptureScreen extends ConsumerStatefulWidget {
  const CaptureScreen({
    super.key,
    this.planRef,
    this.planSlotId,
    this.judgePlan = false,
    this.eatenAt,
    this.returnTo,
    this.sharedPath,
  });

  final String? planRef;
  final String? planSlotId;

  /// The meal is [planSlotId] and the photo tells the portions; otherwise it
  /// was something else eaten in its place.
  final bool judgePlan;
  final DateTime? eatenAt;
  final String? returnTo;

  /// Cache copy of an image shared from another app. The camera stays off.
  final String? sharedPath;

  @override
  ConsumerState<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends ConsumerState<CaptureScreen> {
  CameraController? _controller;
  bool _initializing = true;
  bool _capturing = false;
  String? _error;
  final _noteCtrl = TextEditingController();
  bool _flashOn = false;
  String? _capturedPhotoPath;

  @override
  void initState() {
    super.initState();
    if (widget.sharedPath == null) {
      _initCamera();
    } else {
      _initializing = false;
      _capturedPhotoPath = widget.sharedPath;
      WidgetsBinding.instance.addPostFrameCallback((_) => _handleShared());
    }
  }

  Future<void> _handleShared() async {
    final path = widget.sharedPath!;
    if (!await File(path).exists()) return _failShared();
    if (mounted) await _handleGalleryPhoto(path);
  }

  void _failShared() {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text(sharedImageErrorMessage)));
    context.pop();
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() {
          _error = 'Câmera não disponível neste aparelho.';
          _initializing = false;
        });
        return;
      }
      _controller = CameraController(
        cameras.first,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await _controller!.initialize();
      if (mounted) setState(() => _initializing = false);
    } catch (e) {
      debugPrint('Camera init failed: $e');
      if (mounted) {
        setState(() {
          _error =
              'Não foi possível abrir a câmera. Confira a permissão de câmera '
              'nas configurações do Android.';
          _initializing = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _capture() async {
    if (_controller == null ||
        !_controller!.value.isInitialized ||
        _capturing) {
      return;
    }
    setState(() => _capturing = true);
    try {
      final xFile = await _controller!.takePicture();
      await _handleCapturedPhoto(xFile.path);
    } catch (e) {
      debugPrint('Capture failed: $e');
      if (mounted) {
        setState(() => _error = 'Não foi possível tirar a foto.');
      }
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  Future<void> _toggleFlash() async {
    if (_controller == null || !_controller!.value.isInitialized) return;
    final next = !_flashOn;
    try {
      await _controller!.setFlashMode(next ? FlashMode.torch : FlashMode.off);
      if (mounted) setState(() => _flashOn = next);
    } catch (e) {
      debugPrint('Flash failed: $e');
      if (mounted) {
        setState(() => _error = 'Não foi possível ajustar o flash.');
      }
    }
  }

  Future<void> _pickFromGallery() async {
    final picker = ImagePicker();
    final xFile = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
    );
    if (xFile == null || !mounted) return;
    await _handleGalleryPhoto(xFile.path);
  }

  Future<void> _handleGalleryPhoto(String path) async {
    // A time already chosen (plan slot, past day) wins over the photo's.
    final now = ref.read(clockProvider)();
    final photoTime = widget.eatenAt == null
        ? await galleryPhotoMealTime(path, now)
        : null;
    if (!mounted) return;
    await _handleCapturedPhoto(path, photoTime: photoTime);
  }

  // Shared by both the camera shutter and the gallery pick, so the two
  // paths always ask for context the same way.
  Future<void> _handleCapturedPhoto(
    String sourcePath, {
    DateTime? photoTime,
  }) async {
    // Freeze the last-captured/picked photo in place of the live camera
    // preview so the user can see what they're describing.
    setState(() => _capturedPhotoPath = sourcePath);
    final note = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MealContextSheet(
        existingNote: _noteCtrl.text,
        photoTime: photoTime == null
            ? null
            : photoTimeLabel(photoTime, ref.read(clockProvider)()),
      ),
    );
    if (!mounted) return;
    if (note != null && note.isNotEmpty) _noteCtrl.text = note;
    await _saveMealFromPath(sourcePath, photoTime: photoTime);
  }

  Future<void> _saveMealFromPath(
    String sourcePath, {
    DateTime? photoTime,
  }) async {
    final dir = await getApplicationDocumentsDirectory();
    final destPath =
        '${dir.path}/meal_${DateTime.now().millisecondsSinceEpoch}.jpg';
    try {
      await File(sourcePath).copy(destPath);
      if (sourcePath == widget.sharedPath) await File(sourcePath).delete();
    } on FileSystemException {
      if (sourcePath != widget.sharedPath) rethrow;
      return _failShared();
    }

    final mealId = await ref
        .read(mealQueueNotifierProvider.notifier)
        .createMeal(
          source: MealSource.aiPhoto,
          photoPath: destPath,
          userNote: _noteCtrl.text,
          capturedAt: widget.eatenAt ?? photoTime,
          planRef: widget.planRef,
          planSlotId: widget.planSlotId,
          planFollowed: widget.planSlotId == null || widget.judgePlan
              ? null
              : false,
        );

    if (mounted) {
      final uri = Uri(
        path: '/confirm',
        queryParameters: {
          'mealId': '$mealId',
          if (widget.returnTo != null) 'returnTo': widget.returnTo!,
        },
      );
      context.pushReplacement(uri.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    const primary = GemaColors.darkPrimary;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            if (_initializing)
              const Center(
                child: CircularProgressIndicator(color: Colors.white),
              )
            else if (_error != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _error!,
                        style: const TextStyle(color: Colors.white),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      if (widget.sharedPath == null) ...[
                        ElevatedButton.icon(
                          onPressed: _pickFromGallery,
                          icon: const Icon(Icons.photo_library_outlined),
                          label: const Text('Escolher da galeria'),
                        ),
                        const SizedBox(height: 8),
                      ],
                      TextButton(
                        onPressed: () => context.pop(),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Voltar'),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              // Camera preview — invert sensor ratio for portrait orientation.
              // Once a photo has been captured/picked, show it frozen in
              // place of the live feed so the user can see what they're
              // describing in the context sheet.
              Center(
                child: _capturedPhotoPath != null
                    ? Image.file(
                        File(_capturedPhotoPath!),
                        fit: BoxFit.contain,
                        // The shared cache copy is deleted once saved.
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      )
                    : AspectRatio(
                        aspectRatio: 1.0 / _controller!.value.aspectRatio,
                        child: CameraPreview(_controller!),
                      ),
              ),

              // Top bar: back + flash toggle
              Positioned(
                top: 16,
                left: 16,
                right: 16,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      tooltip: 'Voltar',
                      onPressed: () => context.pop(),
                    ),
                    if (widget.sharedPath == null)
                      _CircleBtn(
                        icon: _flashOn ? Icons.flash_on : Icons.flash_off,
                        size: 48,
                        onTap: _toggleFlash,
                        tooltip: _flashOn ? 'Desligar flash' : 'Ligar flash',
                      ),
                  ],
                ),
              ),

              // Bottom controls: gallery + capture button
              if (widget.sharedPath == null)
                Positioned(
                  bottom: 32,
                  left: 0,
                  right: 0,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Gallery button
                      _CircleBtn(
                        icon: Icons.photo_library_outlined,
                        size: 52,
                        onTap: _pickFromGallery,
                        tooltip: 'Galeria',
                      ),

                      // Shutter
                      Semantics(
                        button: true,
                        label: 'Tirar foto',
                        child: GestureDetector(
                          onTap: _capture,
                          child: Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white,
                              border: Border.all(color: primary, width: 4),
                            ),
                            child: _capturing
                                ? const Padding(
                                    padding: EdgeInsets.all(20),
                                    child: CircularProgressIndicator(
                                      strokeWidth: 3,
                                    ),
                                  )
                                : const Icon(
                                    Icons.camera_alt,
                                    size: 32,
                                    color: Colors.black,
                                  ),
                          ),
                        ),
                      ),

                      // Placeholder to balance layout
                      const SizedBox(width: 52),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CircleBtn extends StatelessWidget {
  const _CircleBtn({
    required this.icon,
    required this.size,
    required this.onTap,
    required this.tooltip,
  });
  final IconData icon;
  final double size;
  final VoidCallback onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Tooltip(
        message: tooltip,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.black.withValues(alpha: 0.5),
            border: Border.all(color: Colors.white54, width: 1.5),
          ),
          child: Icon(icon, color: Colors.white, size: size * 0.45),
        ),
      ),
    );
  }
}

class MealContextSheet extends StatefulWidget {
  const MealContextSheet({
    super.key,
    required this.existingNote,
    this.photoTime,
  });
  final String existingNote;

  /// Where the meal time came from, when a gallery photo set it.
  final String? photoTime;

  @override
  State<MealContextSheet> createState() => _MealContextSheetState();
}

class _MealContextSheetState extends State<MealContextSheet> {
  late final TextEditingController _ctrl;
  final _stt = SpeechToText();
  bool _sttAvailable = false;
  bool _listening = false;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.existingNote);
    _stt.initialize().then((ok) {
      if (mounted) setState(() => _sttAvailable = ok);
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _stt.stop();
    super.dispose();
  }

  Future<void> _toggleListening() async {
    if (!_sttAvailable) return;
    if (_listening) {
      await _stt.stop();
      setState(() => _listening = false);
    } else {
      setState(() => _listening = true);
      await _stt.listen(
        onResult: (r) {
          _ctrl.text = r.recognizedWords;
          _ctrl.selection = TextSelection.collapsed(offset: _ctrl.text.length);
          if (r.finalResult) setState(() => _listening = false);
        },
        listenOptions: SpeechListenOptions(
          listenFor: const Duration(minutes: 2),
          pauseFor: const Duration(seconds: 30),
          localeId: 'pt_BR',
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      decoration: const BoxDecoration(
        color: GemaColors.darkSurface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: GemaColors.darkOutline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Adicionar contexto',
              style: GemaTextStyles.title.copyWith(color: GemaColors.darkText),
            ),
            const SizedBox(height: 4),
            Text(
              'Descreva a refeição para melhorar a estimativa (opcional)',
              style: GemaTextStyles.body.copyWith(
                color: GemaColors.darkTextSub,
              ),
            ),
            if (widget.photoTime != null) ...[
              const SizedBox(height: 8),
              Text(
                widget.photoTime!,
                style: GemaTextStyles.dataMono.copyWith(
                  color: GemaColors.darkText,
                  fontSize: 13,
                ),
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              // No autofocus: skipping is one tap and the photo stays visible.
              controller: _ctrl,
              maxLines: 3,
              style: GemaTextStyles.body.copyWith(color: GemaColors.darkText),
              decoration: InputDecoration(
                hintText: 'Ex.: frango grelhado com arroz, porção média',
                hintStyle: GemaTextStyles.body.copyWith(
                  color: GemaColors.darkTextDis,
                ),
                filled: true,
                fillColor: GemaColors.darkSurfaceVar,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                suffixIcon: _sttAvailable
                    ? IconButton(
                        icon: Icon(
                          _listening ? Icons.mic : Icons.mic_none,
                          color: _listening
                              ? GemaColors.darkError
                              : GemaColors.darkTextSub,
                        ),
                        tooltip: _listening ? 'Parar de ouvir' : 'Falar',
                        onPressed: _toggleListening,
                      )
                    : null,
              ),
            ),
            if (_listening) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.mic, color: GemaColors.darkError, size: 14),
                  const SizedBox(width: 6),
                  Text(
                    'Ouvindo… toque no mic para parar',
                    style: GemaTextStyles.label.copyWith(
                      color: GemaColors.darkTextSub,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: GemaColors.darkText,
                      side: const BorderSide(color: GemaColors.darkOutline),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: const Text('Pular'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(_ctrl.text),
                    style: FilledButton.styleFrom(
                      backgroundColor: GemaColors.darkPrimary,
                      foregroundColor: GemaColors.darkOnPrimary,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: const Text('Adicionar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
