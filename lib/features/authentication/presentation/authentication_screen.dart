import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers/authentication_providers.dart';
import '../../../core/constants/app_config.dart';
import '../data/supabase_authentication_repository.dart';
import '../domain/authentication_state.dart';

class AuthenticationScreen extends ConsumerStatefulWidget {
  const AuthenticationScreen({super.key, required this.mode});

  final String mode;

  @override
  ConsumerState<AuthenticationScreen> createState() => _AuthenticationScreenState();
}

class _AuthenticationScreenState extends ConsumerState<AuthenticationScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nameController = TextEditingController();
  bool _passwordVisible = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthenticationState>(authenticationStateProvider,
        (previous, next) {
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
    final authenticationConfigured = AppConfig.hasSupabaseConfig;
    return Scaffold(
      appBar: AppBar(title: Text(isRegister ? 'Create an Eden account' : 'Sign in to Eden')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(isRegister ? 'Unlock your Eden study experience.' : 'Continue your personal study.', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 24),
          if (!authenticationConfigured) ...[
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('Online authentication is unavailable because this build was started without Supabase configuration. Launch the app with SUPABASE_URL and SUPABASE_ANON_KEY dart-defines to register or sign in.'),
              ),
            ),
            const SizedBox(height: 16),
          ],
          TextField(controller: _emailController, decoration: const InputDecoration(labelText: 'Email'), keyboardType: TextInputType.emailAddress),
          const SizedBox(height: 12),
          TextField(
            controller: _passwordController,
            decoration: InputDecoration(
              labelText: 'Password',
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
            const SizedBox(height: 12),
            TextField(controller: _nameController, decoration: const InputDecoration(labelText: 'Full name')),
          ],
          const SizedBox(height: 24),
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
          Text(authenticationConfigured ? 'Supabase authentication is configured for this build.' : 'Supabase authentication is not configured for this build.', textAlign: TextAlign.center),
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
    final repository = ref.read(authenticationRepositoryProvider);
    if (repository is SupabaseAuthenticationRepository && _emailController.text.trim().isNotEmpty) {
      await repository.resetPassword(_emailController.text.trim());
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password reset email requested.')));
    }
  }
}
