import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers/authentication_providers.dart';
import '../../../core/constants/app_config.dart';
import '../data/supabase_authentication_repository.dart';
import '../domain/authentication_error_diagnostics.dart';
import '../domain/authentication_state.dart';

class AuthenticationScreen extends ConsumerStatefulWidget {
  const AuthenticationScreen({super.key, required this.mode});

  final String mode;

  @override
  ConsumerState<AuthenticationScreen> createState() => _AuthenticationScreenState();
}

class _AuthenticationScreenState extends ConsumerState<AuthenticationScreen>
    with WidgetsBindingObserver {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nameController = TextEditingController();
  bool _passwordVisible = false;
  bool _awaitingEmailConfirmationReturn = false;
  bool _leftAppForConfirmation = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_awaitingEmailConfirmationReturn) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _leftAppForConfirmation = true;
      return;
    }
    if (state != AppLifecycleState.resumed || !_leftAppForConfirmation) return;

    _awaitingEmailConfirmationReturn = false;
    _leftAppForConfirmation = false;
    if (widget.mode != 'register') return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.go('/auth/login');
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthenticationState>(authenticationStateProvider,
        (previous, next) {
      if (next.requiresEmailConfirmation) {
        _awaitingEmailConfirmationReturn = true;
      }
      if (next.status != AuthenticationStatus.authenticated ||
          previous?.status == AuthenticationStatus.authenticated) {
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/eden-ai');
        }
      });
    });
    final isRegister = widget.mode == 'register';
    final authState = ref.watch(authenticationStateProvider);
    final compactRegistration =
        isRegister && MediaQuery.sizeOf(context).width < 400;
    final compactFieldPadding = compactRegistration
        ? const EdgeInsets.symmetric(horizontal: 12, vertical: 12)
        : null;
    if (authState.requiresEmailConfirmation) {
      _awaitingEmailConfirmationReturn = true;
    }
    final authenticationConfigured = AppConfig.hasSupabaseConfig;
    return Scaffold(
      appBar: AppBar(title: Text(isRegister ? 'Create an Eden account' : 'Sign in to Eden')),
      body: ListView(
        padding: EdgeInsets.symmetric(
          horizontal: compactRegistration ? 28 : 24,
          vertical: compactRegistration ? 16 : 24,
        ),
        children: [
          Text(
            isRegister
                ? 'Unlock your Eden study experience.'
                : 'Continue your personal study.',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontSize: compactRegistration ? 18 : null,
                  fontWeight: FontWeight.w700,
                ),
          ),
          SizedBox(height: compactRegistration ? 16 : 24),
          if (!authenticationConfigured) ...[
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Account access is temporarily unavailable. Please try again later.',
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          TextField(
            controller: _emailController,
            decoration: InputDecoration(
              labelText: 'Email',
              isDense: compactRegistration,
              contentPadding: compactFieldPadding,
            ),
            keyboardType: TextInputType.emailAddress,
          ),
          SizedBox(height: compactRegistration ? 8 : 12),
          TextField(
            controller: _passwordController,
            decoration: InputDecoration(
              labelText: 'Password',
              isDense: compactRegistration,
              contentPadding: compactFieldPadding,
              suffixIcon: IconButton(
                tooltip: _passwordVisible ? 'Hide password' : 'Show password',
                icon: Icon(
                  _passwordVisible ? Icons.visibility_off : Icons.visibility,
                ),
                onPressed: () =>
                    setState(() => _passwordVisible = !_passwordVisible),
              ),
            ),
            obscureText: !_passwordVisible,
          ),
          if (isRegister) ...[
            SizedBox(height: compactRegistration ? 8 : 12),
            TextField(
              controller: _nameController,
              decoration: InputDecoration(
                labelText: 'Full name',
                isDense: compactRegistration,
                contentPadding: compactFieldPadding,
              ),
            ),
          ],
          SizedBox(height: compactRegistration ? 16 : 24),
          FilledButton(
            onPressed: !authenticationConfigured || authState.status == AuthenticationStatus.authenticating ? null : () => _submit(isRegister),
            child: authState.status == AuthenticationStatus.authenticating ? const CircularProgressIndicator() : Text(isRegister ? 'Register' : 'Sign in'),
          ),
          if (!isRegister) ...[
            const SizedBox(height: 12),
            TextButton(onPressed: () => _resetPassword(), child: const Text('Forgot password?')),
          ],
          if (authState.message != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(authState.message!, style: TextStyle(color: authState.status == AuthenticationStatus.unauthenticated ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.error))),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Future<void> _submit(bool register) async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || password.isEmpty) return;
    final controller = ref.read(authenticationStateProvider.notifier);
    if (register) {
      await controller.register(email: email, password: password, displayName: _nameController.text.trim());
    } else {
      await controller.signIn(email: email, password: password);
    }
  }

  Future<void> _resetPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter your email address first.')),
      );
      return;
    }

    final repository = ref.read(authenticationRepositoryProvider);
    if (repository is! SupabaseAuthenticationRepository) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Password reset is temporarily unavailable. Please try again later.',
          ),
        ),
      );
      return;
    }

    try {
      await repository.resetPassword(email);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'If an account exists for that email, we will send a reset link shortly.',
            ),
          ),
        );
      }
    } catch (error) {
      final diagnostics = diagnoseAuthenticationError(error);
      developer.log(
        'Could not send an account recovery email '
        '(category=${diagnostics.category.name}).',
        name: 'eden.authentication',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'We could not send a reset link. Check your connection and try again.',
            ),
          ),
        );
      }
    }
  }
}
