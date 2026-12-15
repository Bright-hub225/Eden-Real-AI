import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers/eden_backend_warmup_provider.dart';

class EdenBackendWarmupHost extends ConsumerStatefulWidget {
  const EdenBackendWarmupHost({
    required this.child,
    super.key,
  });

  final Widget child;

  @override
  ConsumerState<EdenBackendWarmupHost> createState() =>
      _EdenBackendWarmupHostState();
}

class _EdenBackendWarmupHostState extends ConsumerState<EdenBackendWarmupHost> {
  @override
  void initState() {
    super.initState();
    unawaited(ref.read(edenBackendWarmupServiceProvider).initialize());
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
