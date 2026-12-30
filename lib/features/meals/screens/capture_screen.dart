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

/// Maximum number of photos that can be attached to a single meal.
const maxMealPhotos = 5;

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
  bool _saving = false;
  bool _showingContextSheet = false;
  String? _error;
  final _noteCtrl = TextEditingController();
  bool _flashOn = false;
  final List<String> _capturedPhotoPaths = [];
  DateTime? _galleryPhotoTime;

  @override
  void initState() {
    super.initState();
    if (widget.sharedPath == null) {
      _initCamera();
    } else {
      _initializing = false;
      _capturedPhotoPaths.add(widget.sharedPath!);
      _showingContextSheet = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _handleShared());
    }
  }

  Future<void> _handleShared() async {
    final path = widget.sharedPath!;
    if (!await File(path).exists()) return _failShared();
    final now = ref.read(clockProvider)();
    final photoTime = widget.eatenAt == null
        ? await galleryPhotoMealTime(path, now)
        : null;
    if (!mounted) return;
    _galleryPhotoTime = photoTime;
    await _proceedToContext();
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
        _capturing ||
        _saving) {
      return;
    }
    if (_capturedPhotoPaths.length >= maxMealPhotos) {
      _showMaxPhotosMessage();
      return;
    }
    setState(() => _capturing = true);
    try {
      final xFile = await _controller!.takePicture();
      if (!mounted) return;
      setState(() => _capturedPhotoPaths.add(xFile.path));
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
    if (_saving) return;
    final remaining = maxMealPhotos - _capturedPhotoPaths.length;
    if (remaining <= 0) {
      _showMaxPhotosMessage();
      return;
    }
    final picker = ImagePicker();
    final picked = <XFile>[];
    if (remaining == 1) {
      final xFile = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 90,
      );
      if (xFile != null) picked.add(xFile);
    } else {
      final xFiles = await picker.pickMultiImage(
        imageQuality: 90,
        limit: remaining,
      );
      picked.addAll(xFiles.take(remaining));
    }
    if (picked.isEmpty || !mounted) return;
    // A time already chosen (plan slot, past day) wins over the photo's.
    if (widget.eatenAt == null &&
        _galleryPhotoTime == null &&
        _capturedPhotoPaths.isEmpty) {
      final now = ref.read(clockProvider)();
      final photoTime = await galleryPhotoMealTime(picked.first.path, now);
      if (!mounted) return;
      _galleryPhotoTime = photoTime;
    }
    setState(() {
      _capturedPhotoPaths.addAll(picked.map((f) => f.path));
    });
  }

  void _removePhotoAt(int index) {
    if (index < 0 || index >= _capturedPhotoPaths.length) return;
    setState(() {
      _capturedPhotoPaths.removeAt(index);
      if (_capturedPhotoPaths.isEmpty) _galleryPhotoTime = null;
    });
  }

  void _showMaxPhotosMessage() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Máximo de $maxMealPhotos fotos por refeição.'),
        ),
      );
  }

  // Shared by camera captures, gallery picks, and shared images so all paths
  // ask for context the same way.
  Future<void> _proceedToContext() async {
    if (_capturedPhotoPaths.isEmpty || _saving) return;
    setState(() => _showingContextSheet = true);
    final photoTime = _galleryPhotoTime;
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
    await _saveMealFromPaths(
      List<String>.of(_capturedPhotoPaths),
      photoTime: photoTime,
    );
  }

  Future<void> _saveMealFromPaths(
    List<String> sourcePaths, {
    DateTime? photoTime,
  }) async {
    if (sourcePaths.isEmpty) return;
    setState(() => _saving = true);
    try {
      final dir = await getApplicationDocumentsDirectory();
      final ts = DateTime.now().millisecondsSinceEpoch;
      final destPaths = <String>[];
      for (var i = 0; i < sourcePaths.length; i++) {
        final src = sourcePaths[i];
        final destPath = sourcePaths.length == 1
            ? '${dir.path}/meal_$ts.jpg'
            : '${dir.path}/meal_${ts}_$i.jpg';
        try {
          await File(src).copy(destPath);
          if (src == widget.sharedPath) await File(src).delete();
        } on FileSystemException {
          if (src != widget.sharedPath) rethrow;
          return _failShared();
        }
        destPaths.add(destPath);
      }

      final mealId = await ref
          .read(mealQueueNotifierProvider.notifier)
          .createMeal(
            source: MealSource.aiPhoto,
            photoPath: destPaths.first,
            photoPaths: destPaths,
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
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _showingContextSheet = false;
        });
      }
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
            else if (_error != null && _capturedPhotoPaths.isEmpty)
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
              // While the context sheet is open (or without a live camera),
              // show the last captured/picked photo frozen so the user can see
              // what they're describing.
              Center(
                child:
                    (_showingContextSheet ||
                            _controller == null ||
                            !_controller!.value.isInitialized) &&
                        _capturedPhotoPaths.isNotEmpty
                    ? Image.file(
                        File(_capturedPhotoPaths.last),
                        fit: BoxFit.contain,
                        // The shared cache copy is deleted once saved.
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      )
                    : AspectRatio(
                        aspectRatio: 1.0 / _controller!.value.aspectRatio,
                        child: CameraPreview(_controller!),
                      ),
              ),

              // Top bar: back + photo count badge + flash toggle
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
                    if (widget.sharedPath == null &&
                        _capturedPhotoPaths.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: Text(
                          '${_capturedPhotoPaths.length}/$maxMealPhotos '
                          '${_capturedPhotoPaths.length == 1 ? 'foto' : 'fotos'}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    if (widget.sharedPath == null &&
                        _controller != null &&
                        _controller!.value.isInitialized)
                      _CircleBtn(
                        icon: _flashOn ? Icons.flash_on : Icons.flash_off,
                        size: 48,
                        onTap: _toggleFlash,
                        tooltip: _flashOn ? 'Desligar flash' : 'Ligar flash',
                      )
                    else
                      const SizedBox(width: 48),
                  ],
                ),
              ),

              // Thumbnail staging strip + hint above bottom controls
              if (widget.sharedPath == null &&
                  _capturedPhotoPaths.isNotEmpty &&
                  !_showingContextSheet)
                Positioned(
                  bottom: 124,
                  left: 16,
                  right: 16,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          _capturedPhotoPaths.length < maxMealPhotos
                              ? 'Tire outro ângulo (ex.: lateral) ou toque em ✓ para continuar'
                              : 'Limite de $maxMealPhotos fotos atingido — toque em ✓ para continuar',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 64,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _capturedPhotoPaths.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (_, index) {
                            final path = _capturedPhotoPaths[index];
                            return Stack(
                              clipBehavior: Clip.none,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    width: 60,
                                    height: 60,
                                    decoration: BoxDecoration(
                                      border: Border.all(
                                        color: Colors.white70,
                                        width: 1.5,
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Image.file(
                                      File(path),
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: -4,
                                  right: -4,
                                  child: GestureDetector(
                                    onTap: () => _removePhotoAt(index),
                                    child: Container(
                                      width: 22,
                                      height: 22,
                                      decoration: const BoxDecoration(
                                        color: Colors.black87,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.close,
                                        color: Colors.white,
                                        size: 14,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),

              // Bottom controls: gallery + capture button + confirm/proceed
              if (widget.sharedPath == null)
                Positioned(
                  bottom: 32,
                  left: 0,
                  right: 0,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Gallery button (multi-select)
                      Opacity(
                        opacity: _capturedPhotoPaths.length >= maxMealPhotos
                            ? 0.4
                            : 1,
                        child: _CircleBtn(
                          icon: Icons.photo_library_outlined,
                          size: 52,
                          onTap: _pickFromGallery,
                          tooltip: 'Galeria',
                        ),
                      ),

                      // Shutter
                      if (_controller != null &&
                          _controller!.value.isInitialized)
                        Opacity(
                          opacity: _capturedPhotoPaths.length >= maxMealPhotos
                              ? 0.4
                              : 1,
                          child: Semantics(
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
                        )
                      else
                        const SizedBox(width: 72, height: 72),

                      // Proceed button (appears once at least 1 photo is staged)
                      if (_capturedPhotoPaths.isNotEmpty)
                        Semantics(
                          button: true,
                          label: 'Avançar com fotos',
                          child: GestureDetector(
                            onTap: _saving ? null : _proceedToContext,
                            child: Tooltip(
                              message:
                                  'Avançar com ${_capturedPhotoPaths.length} foto(s)',
                              child: Container(
                                width: 56,
                                height: 56,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: primary,
                                ),
                                child: _saving
                                    ? const Padding(
                                        padding: EdgeInsets.all(16),
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.5,
                                          color: GemaColors.darkOnPrimary,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.check,
                                        color: GemaColors.darkOnPrimary,
                                        size: 28,
                                      ),
                              ),
                            ),
                          ),
                        )
                      else
                        const SizedBox(width: 56),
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
