import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Displays one or multiple meal photos as a rounded card or swipeable carousel,
/// with an optional fullscreen pinch-to-zoom gallery viewer on tap.
class MealPhotoGallery extends StatefulWidget {
  const MealPhotoGallery({
    super.key,
    required this.photoPaths,
    required this.isDark,
    this.height,
    this.fit = BoxFit.cover,
    this.enableFullscreen = true,
  });

  final List<String> photoPaths;
  final bool isDark;
  final double? height;
  final BoxFit fit;
  final bool enableFullscreen;

  @override
  State<MealPhotoGallery> createState() => _MealPhotoGalleryState();
}

class _MealPhotoGalleryState extends State<MealPhotoGallery> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  List<String> get _existingPaths => widget.photoPaths
      .where((p) => p.isNotEmpty && File(p).existsSync())
      .toList();

  void _openFullscreen(
    BuildContext context,
    List<String> paths,
    int initialIndex,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _FullscreenGalleryPage(
          photoPaths: paths,
          initialIndex: initialIndex,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final paths = _existingPaths;
    if (paths.isEmpty) return const SizedBox.shrink();

    final primary = widget.isDark
        ? GemaColors.darkPrimary
        : GemaColors.lightPrimary;
    final outlineVar = widget.isDark
        ? GemaColors.darkOutlineVar
        : GemaColors.lightOutlineVar;

    if (paths.length == 1) {
      final image = ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.file(
          File(paths.first),
          width: double.infinity,
          height: widget.height,
          fit: widget.fit,
          frameBuilder: (_, child, frame, _) => frame == null
              ? SizedBox(
                  height: widget.height ?? 120,
                  child: const Center(child: CircularProgressIndicator()),
                )
              : child,
        ),
      );
      if (!widget.enableFullscreen) return image;
      return GestureDetector(
        onTap: () => _openFullscreen(context, paths, 0),
        child: image,
      );
    }

    final safePage = _currentPage.clamp(0, paths.length - 1);
    final carouselHeight = widget.height ?? 220.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                width: double.infinity,
                height: carouselHeight,
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: paths.length,
                  onPageChanged: (idx) => setState(() => _currentPage = idx),
                  itemBuilder: (ctx, idx) {
                    final imgWidget = Image.file(
                      File(paths[idx]),
                      width: double.infinity,
                      height: carouselHeight,
                      fit: widget.fit,
                    );
                    if (!widget.enableFullscreen) return imgWidget;
                    return GestureDetector(
                      onTap: () => _openFullscreen(context, paths, idx),
                      child: imgWidget,
                    );
                  },
                ),
              ),
            ),
            Positioned(
              top: 10,
              right: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${safePage + 1}/${paths.length}',
                  style: GemaTextStyles.micro.copyWith(
                    color: Colors.white,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(paths.length, (i) {
            final active = i == safePage;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: active ? 16 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: active ? primary : outlineVar,
                borderRadius: BorderRadius.circular(3),
              ),
            );
          }),
        ),
      ],
    );
  }
}

class _FullscreenGalleryPage extends StatefulWidget {
  const _FullscreenGalleryPage({
    required this.photoPaths,
    required this.initialIndex,
  });

  final List<String> photoPaths;
  final int initialIndex;

  @override
  State<_FullscreenGalleryPage> createState() => _FullscreenGalleryPageState();
}

class _FullscreenGalleryPageState extends State<_FullscreenGalleryPage> {
  late final PageController _ctrl;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _ctrl = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.photoPaths.length;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: total > 1 ? Text('${_index + 1} / $total') : null,
      ),
      body: PageView.builder(
        controller: _ctrl,
        itemCount: total,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (_, i) => Center(
          child: InteractiveViewer(
            child: Image.file(File(widget.photoPaths[i])),
          ),
        ),
      ),
    );
  }
}
