import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  // Do Android 11 em diante, um app só enxerga o motor de voz se declarar que o
  // usa; sem isto, a prancha pode ficar muda em alguns aparelhos.
  test('o Android deixa o app encontrar o motor de voz', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final queries = RegExp('<queries>(.*?)</queries>', dotAll: true).firstMatch(manifest)![1];

    expect(queries, contains('<action android:name="android.intent.action.TTS_SERVICE"/>'));
  });
}
