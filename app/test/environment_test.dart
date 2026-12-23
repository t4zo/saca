import 'package:flutter_test/flutter_test.dart';
import 'package:saca/config/environment.dart';

void main() {
  test('desenvolvimento aceita http e https', () {
    expect(() => Environment.validateApiUrl('http://192.168.0.10:5000/api', isDevelopment: true), returnsNormally);
    expect(() => Environment.validateApiUrl('https://api.exemplo.com', isDevelopment: true), returnsNormally);
  });

  test('fora do desenvolvimento só aceita https', () {
    expect(() => Environment.validateApiUrl('https://api.exemplo.com', isDevelopment: false), returnsNormally);
    expect(() => Environment.validateApiUrl('http://api.exemplo.com', isDevelopment: false), throwsStateError);
  });

  test('API_URL vazia ou sem esquema é rejeitada', () {
    expect(() => Environment.validateApiUrl('', isDevelopment: true), throwsStateError);
    expect(() => Environment.validateApiUrl('api.exemplo.com', isDevelopment: true), throwsStateError);
  });
}
