import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

typedef ContactUrlLauncher = Future<bool> Function(
  Uri uri,
  LaunchMode mode,
);

class ContactScreen extends StatefulWidget {
  const ContactScreen({super.key, this.urlLauncher});

  final ContactUrlLauncher? urlLauncher;

  @override
  State<ContactScreen> createState() => _ContactScreenState();
}

class _ContactScreenState extends State<ContactScreen> {
  static const _displayPhoneNumber = '08148848290';
  static final _callUri = Uri(scheme: 'tel', path: '+2348148848290');
  static final _emailUri =
      Uri(scheme: 'mailto', path: 'info@awakeningchristian.org');
  static final _whatsAppUri = Uri.https('wa.me', '/2348148848290');
  static final _telegramUri = Uri.parse('https://t.me/BrightThomasACG');
  static final _facebookUri = Uri.https(
    'www.facebook.com',
    '/profile.php',
    {'id': '100064556538389'},
  );
  static final _websiteUri = Uri.parse('https://www.awakeningchristian.org');

  Future<bool> _launchUrl(Uri uri, LaunchMode mode) =>
      widget.urlLauncher?.call(uri, mode) ?? launchUrl(uri, mode: mode);

  Future<bool> _tryOpenContactLink(
    Uri uri,
    LaunchMode mode,
    String contactMethod,
  ) async {
    try {
      return await _launchUrl(uri, mode);
    } catch (error, stackTrace) {
      developer.log(
        'Could not open the $contactMethod contact link using $mode.',
        name: 'eden.settings.contact',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  Future<void> _openContactLink(Uri uri, String contactMethod) async {
    var opened = await _tryOpenContactLink(
      uri,
      LaunchMode.externalApplication,
      contactMethod,
    );
    if (!opened && uri.scheme == 'https') {
      opened = await _tryOpenContactLink(
        uri,
        LaunchMode.platformDefault,
        contactMethod,
      );
    }
    if (!opened) _showLaunchFailure(contactMethod);
  }

  void _showLaunchFailure(String contactMethod) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$contactMethod could not be opened. Please try again.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Contact')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                children: [
                  Text(
                    "We'd love to hear from you",
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Choose how you would like to reach us.',
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 16),
                  _ContactOption(
                    key: const ValueKey('contact_call'),
                    icon: Icons.phone_outlined,
                    title: 'Call',
                    subtitle: _displayPhoneNumber,
                    onTap: () => _openContactLink(_callUri, 'Call'),
                  ),
                  _ContactOption(
                    key: const ValueKey('contact_email'),
                    icon: Icons.email_outlined,
                    title: 'Email',
                    subtitle: 'info@awakeningchristian.org',
                    onTap: () => _openContactLink(_emailUri, 'Email'),
                  ),
                  _ContactOption(
                    key: const ValueKey('contact_whatsapp'),
                    icon: Icons.chat_outlined,
                    title: 'WhatsApp',
                    subtitle: _displayPhoneNumber,
                    onTap: () => _openContactLink(_whatsAppUri, 'WhatsApp'),
                  ),
                  _ContactOption(
                    key: const ValueKey('contact_telegram'),
                    icon: Icons.send_outlined,
                    title: 'Telegram',
                    subtitle: 'BrightThomasACG',
                    onTap: () => _openContactLink(_telegramUri, 'Telegram'),
                  ),
                  _ContactOption(
                    key: const ValueKey('contact_facebook'),
                    icon: Icons.public,
                    title: 'Facebook',
                    subtitle: 'Awakening Christian Gathering',
                    onTap: () => _openContactLink(_facebookUri, 'Facebook'),
                  ),
                  _ContactOption(
                    key: const ValueKey('contact_website'),
                    icon: Icons.language_rounded,
                    title: 'Website',
                    subtitle: 'awakeningchristian.org',
                    onTap: () => _openContactLink(_websiteUri, 'Website'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Text(
                'Developed by Pishon',
                style: theme.textTheme.labelSmall
                    ?.copyWith(color: colorScheme.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContactOption extends StatelessWidget {
  const _ContactOption({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.open_in_new_rounded),
        onTap: onTap,
      );
}
