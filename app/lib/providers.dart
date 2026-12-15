import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:saca/services/session.storage.dart';
import 'package:saca/services/tts.service.dart';
import 'package:saca/view-models/category.viewmodel.dart';

import 'repositories/category.repository.dart';
import 'repositories/image.repository.dart';
import 'repositories/user.repository.dart';
import 'notifiers/category.notifier.dart';
import 'notifiers/session.notifier.dart';
import 'notifiers/user.notifier.dart';

final userProvider = StateNotifierProvider<UserStateNotifier, UserState>((ref) => UserStateNotifier(UserRepository()));

final sessionProvider = StateNotifierProvider<SessionStore, SessionState>((ref) => SessionStore(ref.read(userProvider.notifier), UserRepository(), ref.read(sessionStorageProvider)));

final sessionStorageProvider = Provider((ref) => SessionStorage());

final categoryProvider = StateNotifierProvider<CategoryStateNotifier, CategoryState>(
  (ref) => CategoryStateNotifier(
    ref.read(userProvider.notifier),
    CategoryRepository(),
    ImageRepository(),
    List<CategoryViewModel>.empty(),
  ),
);

final ttsProvider = Provider((ref) => TtsService());
