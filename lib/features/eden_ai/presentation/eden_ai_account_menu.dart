import 'package:flutter/material.dart';

class EdenAiAccountMenu extends StatelessWidget {
  const EdenAiAccountMenu({
    required this.email,
    required this.translation,
    required this.isIncognito,
    required this.incognitoDarkBackground,
    required this.onSelected,
    this.enabled = true,
    super.key,
  });

  final String email;
  final String? translation;
  final bool isIncognito;
  final bool incognitoDarkBackground;
  final ValueChanged<String> onSelected;
  final bool enabled;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
        enabled: enabled,
        tooltip: 'Eden AI options',
        constraints: const BoxConstraints(minWidth: 0, maxWidth: 4 * 56),
        menuPadding: const EdgeInsets.symmetric(vertical: 4),
        onSelected: onSelected,
        itemBuilder: (_) => [
          PopupMenuItem<String>(
            enabled: false,
            child: _SignedInAccountLabel(email: email),
          ),
          const PopupMenuDivider(height: 4),
          CheckedPopupMenuItem(
            value: 'incognito',
            checked: isIncognito,
            child: const Text('Incognito mode'),
          ),
          if (isIncognito) ...[
            const PopupMenuDivider(height: 4),
            CheckedPopupMenuItem(
              value: 'incognito_black',
              checked: incognitoDarkBackground,
              child: const Text('Black background'),
            ),
            CheckedPopupMenuItem(
              value: 'incognito_white',
              checked: !incognitoDarkBackground,
              child: const Text('White background'),
            ),
          ],
          const PopupMenuDivider(height: 4),
          PopupMenuItem(
            value: 'translation',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              visualDensity: VisualDensity.compact,
              minVerticalPadding: 0,
              minLeadingWidth: 24,
              horizontalTitleGap: 8,
              leading: const Icon(Icons.translate_rounded),
              title: Text(
                'Bible translation',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              subtitle: Text(translation ?? 'Not selected'),
            ),
          ),
          PopupMenuItem(
            value: 'study_context',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              visualDensity: VisualDensity.compact,
              minVerticalPadding: 0,
              minLeadingWidth: 24,
              horizontalTitleGap: 8,
              leading: Icon(Icons.lock_outline_rounded),
              title: Text(
                'Study context',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
          const PopupMenuDivider(height: 4),
          PopupMenuItem(
            value: 'log_out',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              visualDensity: VisualDensity.compact,
              minVerticalPadding: 0,
              minLeadingWidth: 24,
              horizontalTitleGap: 8,
              leading: Icon(Icons.logout_rounded),
              title: Text(
                'Log out',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        ],
      );
}

class _SignedInAccountLabel extends StatelessWidget {
  const _SignedInAccountLabel({required this.email});

  final String email;

  @override
  Widget build(BuildContext context) {
    final atIndex = email.lastIndexOf('@');
    final localPart = atIndex > 0 ? email.substring(0, atIndex) : email;
    final domain = atIndex > 0 ? email.substring(atIndex) : null;
    final style = Theme.of(context).textTheme.bodySmall;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Signed in as', style: style),
        Text(localPart, style: style),
        if (domain != null) Text(domain, style: style),
      ],
    );
  }
}
