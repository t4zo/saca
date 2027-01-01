import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  // Pedir a câmera faz a Google Play supor que ela e o foco automático são
  // obrigatórios e esconder o app de tablets sem eles. A foto pode vir da galeria.
  test('a câmera é opcional para instalar o app', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();

    for (final feature in ['android.hardware.camera', 'android.hardware.camera.autofocus']) {
      expect(manifest, contains('<uses-feature android:name="$feature" android:required="false"/>'));
    }
  });

  // Do Android 11 em diante, um app só enxerga o motor de voz se declarar que o
  // usa; sem isto, a prancha pode ficar muda em alguns aparelhos.
  test('o Android deixa o app encontrar o motor de voz', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final queries = RegExp('<queries>(.*?)</queries>', dotAll: true).firstMatch(manifest)![1];

    expect(queries, contains('<action android:name="android.intent.action.TTS_SERVICE"/>'));
  });
}
