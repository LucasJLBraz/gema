import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gema/core/share/share_intake.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('gema/share');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('parses payloads and rejects anything else', () {
    expect(
      parseSharedPayload({'type': 'image', 'path': '/c/a.jpg'}),
      isA<SharedImage>().having((s) => s.path, 'path', '/c/a.jpg'),
    );
    expect(parseSharedPayload({'type': 'imageError'}), isA<SharedImageError>());
    final text =
        parseSharedPayload({'type': 'text', 'text': '  ${'🍎' * 600} '})
            as SharedText;
    expect(text.text.runes.length, 500);
    for (final bad in [
      null,
      'x',
      {'type': 'text', 'text': '   '},
      {'type': 'text', 'text': 3},
      {'type': 'image'},
      {'type': 'video', 'path': '/a'},
    ]) {
      expect(parseSharedPayload(bad), isNull, reason: '$bad');
    }
  });

  test('takes what waited natively and what arrives later, once', () async {
    final native = <Map<String, String>>[
      {'type': 'text', 'text': 'um'},
    ];
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'take');
      final items = [...native];
      native.clear();
      return items;
    });
    final intake = ShareIntake();
    var notified = 0;
    intake.addListener(() => notified++);
    await intake.init();

    native.add({'type': 'text', 'text': 'dois'});
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('available')),
      (_) {},
    );
    await intake.pull();

    expect(notified, 2);
    expect((intake.consume()! as SharedText).text, 'um');
    expect((intake.consume()! as SharedText).text, 'dois');
    expect(intake.consume(), isNull);
  });

  test('no native side is not an error', () async {
    final intake = ShareIntake();
    await intake.init();
    expect(intake.hasPending, isFalse);
  });
}
