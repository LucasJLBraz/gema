import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Something another app shared with GEMA.
sealed class SharedContent {
  const SharedContent();
}

/// An image already copied into the app cache by the native side.
class SharedImage extends SharedContent {
  const SharedImage(this.path);
  final String path;
}

class SharedText extends SharedContent {
  const SharedText(this.text);
  final String text;
}

class SharedImageError extends SharedContent {
  const SharedImageError();
}

const sharedTextMaxLength = 500;
const sharedImageErrorMessage = 'Não foi possível abrir a imagem.';

SharedContent? parseSharedPayload(Object? raw) {
  if (raw is! Map) return null;
  switch (raw['type']) {
    case 'image':
      final path = raw['path'];
      return path is String && path.isNotEmpty ? SharedImage(path) : null;
    case 'imageError':
      return const SharedImageError();
    case 'text':
      final text = raw['text'];
      if (text is! String || text.trim().isEmpty) return null;
      // By runes, so an emoji is never cut in half.
      return SharedText(
        String.fromCharCodes(text.trim().runes.take(sharedTextMaxLength)),
      );
    default:
      return null;
  }
}

/// Holds shared content until the app can show it. The native side keeps each
/// item until `take`, so nothing arrives twice.
class ShareIntake extends ChangeNotifier {
  static final instance = ShareIntake();
  static const _channel = MethodChannel('gema/share');

  final _pending = <SharedContent>[];

  bool get hasPending => _pending.isNotEmpty;

  SharedContent? consume() => hasPending ? _pending.removeAt(0) : null;

  Future<void> init() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'available') await pull();
    });
    return pull();
  }

  Future<void> pull() async {
    try {
      final items = await _channel.invokeListMethod<Object?>('take');
      final parsed = (items ?? const [])
          .map(parseSharedPayload)
          .whereType<SharedContent>()
          .toList();
      if (parsed.isEmpty) return;
      _pending.addAll(parsed);
      notifyListeners();
    } on MissingPluginException {
      // No native side (tests, other platforms).
    } on PlatformException catch (e) {
      debugPrint('Share intake failed: $e');
    }
  }
}

final shareIntakeProvider = Provider((_) => ShareIntake.instance);
