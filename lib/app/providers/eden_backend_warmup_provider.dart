import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/eden_backend_warmup_service.dart';

final edenBackendWarmupServiceProvider =
    Provider<EdenBackendWarmupService>((ref) {
  final service = EdenBackendWarmupService();
  ref.onDispose(() {
    unawaited(service.dispose());
  });
  return service;
});
