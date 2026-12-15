import 'dart:convert';
import 'dart:io';

import 'package:eden_bible/core/constants/app_config.dart';

const requiredDefinitions = <String>[
  'SUPABASE_URL',
  'SUPABASE_ANON_KEY',
  'EDEN_GATEWAY_URL',
];

const releaseSigningDefinitions = <String, String>{
  'storeFile': 'EDEN_RELEASE_STORE_FILE',
  'storePassword': 'EDEN_RELEASE_STORE_PASSWORD',
  'keyAlias': 'EDEN_RELEASE_KEY_ALIAS',
  'keyPassword': 'EDEN_RELEASE_KEY_PASSWORD',
};

Future<void> main(List<String> arguments) async {
  final validateOnly =
      arguments.length == 1 && arguments.single == '--validate-only';
  if (arguments.isNotEmpty && !validateOnly) {
    stderr.writeln('Supported option: --validate-only');
    exitCode = 64;
    return;
  }

  final projectRoot = Directory.current;
  if (!File(
    '${projectRoot.path}${Platform.pathSeparator}pubspec.yaml',
  ).existsSync()) {
    stderr.writeln('Run this command from the Eden repository root.');
    exitCode = 2;
    return;
  }

  final configFile = File(
    '${projectRoot.path}${Platform.pathSeparator}config'
    '${Platform.pathSeparator}eden.local.json',
  );
  if (!configFile.existsSync()) {
    stderr.writeln(
      'Release configuration is missing: config/eden.local.json. '
      'Copy config/eden.local.json.example and supply the required '
      'client definitions.',
    );
    exitCode = 2;
    return;
  }

  final Object? decoded;
  try {
    decoded = jsonDecode(await configFile.readAsString());
  } on FormatException {
    stderr.writeln(
      'Release configuration is not valid JSON. Values were not displayed.',
    );
    exitCode = 2;
    return;
  }

  if (decoded is! Map<String, dynamic>) {
    stderr.writeln(
      'Release configuration must be a JSON object. Values were not displayed.',
    );
    exitCode = 2;
    return;
  }

  final unexpectedDefinitions =
      decoded.keys.where((key) => !requiredDefinitions.contains(key)).toList();
  if (unexpectedDefinitions.isNotEmpty) {
    stderr.writeln(
      'Unsupported client definitions: ${unexpectedDefinitions.join(', ')}. '
      'Keep privileged secrets in the backend.',
    );
    exitCode = 2;
    return;
  }

  final missingDefinitions = <String>[];
  for (final definition in requiredDefinitions) {
    final value = decoded[definition];
    if (value is! String ||
        value.trim().isEmpty ||
        value.trim().startsWith('<') ||
        value.trim().startsWith('REPLACE_')) {
      missingDefinitions.add(definition);
    }
  }

  if (missingDefinitions.isNotEmpty) {
    stderr.writeln(
      'Release configuration is missing or still has placeholders for: '
      '${missingDefinitions.join(', ')}',
    );
    exitCode = 2;
    return;
  }

  final gatewayUrl = decoded['EDEN_GATEWAY_URL'] as String;
  if (!AppConfig.isValidEdenGatewayUrl(gatewayUrl, requireHttps: true)) {
    stderr.writeln(
      'EDEN_GATEWAY_URL must be an absolute HTTPS URL with a hostname and '
      'without credentials, query parameters, or a fragment.',
    );
    exitCode = 2;
    return;
  }

  final androidDirectory = Directory(
    '${projectRoot.path}${Platform.pathSeparator}android',
  );
  final signingPropertiesFile = File(
    '${androidDirectory.path}${Platform.pathSeparator}key.properties',
  );
  final signingProperties = _readSigningProperties(signingPropertiesFile);
  final signingValues = <String, String>{};
  for (final entry in releaseSigningDefinitions.entries) {
    final environmentValue = Platform.environment[entry.value]?.trim();
    final localValue = signingProperties[entry.key]?.trim();
    final value =
        environmentValue?.isNotEmpty == true ? environmentValue : localValue;
    if (value != null && value.isNotEmpty) {
      signingValues[entry.key] = value;
    }
  }

  final missingSigningVariables = releaseSigningDefinitions.entries
      .where((entry) => !signingValues.containsKey(entry.key))
      .map((entry) => entry.value)
      .toList();
  if (missingSigningVariables.isNotEmpty) {
    stderr.writeln(
      'Production release signing is not configured. Set '
      '${missingSigningVariables.join(', ')} as environment variables or '
      'configure android/key.properties.',
    );
    exitCode = 2;
    return;
  }

  final storePath = signingValues['storeFile']!;
  final storeFile = File(storePath);
  final resolvedStoreFile = storeFile.isAbsolute
      ? storeFile
      : File(
          '${androidDirectory.path}${Platform.pathSeparator}$storePath',
        );
  if (!resolvedStoreFile.existsSync()) {
    stderr.writeln(
      'The production release keystore was not found. Check the configured '
      'storeFile path; expected an existing file under android/ or an '
      'absolute path.',
    );
    exitCode = 2;
    return;
  }

  if (validateOnly) {
    stdout.writeln(
      'Required client definitions, HTTPS gateway URL, and release signing '
      'configuration are present; values withheld.',
    );
    return;
  }

  final process = await Process.start(
    'flutter',
    <String>[
      'build',
      'apk',
      '--release',
      '--dart-define-from-file=${configFile.absolute.path}',
    ],
    workingDirectory: projectRoot.path,
    runInShell: Platform.isWindows,
  );
  final stdoutDone = stdout.addStream(process.stdout);
  final stderrDone = stderr.addStream(process.stderr);
  final processExitCode = await process.exitCode;
  await Future.wait(<Future<void>>[stdoutDone, stderrDone]);
  exitCode = processExitCode;
}

Map<String, String> _readSigningProperties(File file) {
  if (!file.existsSync()) return <String, String>{};

  final properties = <String, String>{};
  for (final sourceLine in file.readAsLinesSync()) {
    final line = sourceLine.trim();
    if (line.isEmpty || line.startsWith('#') || line.startsWith('!')) {
      continue;
    }
    final separator = line.indexOf('=');
    if (separator <= 0) continue;
    properties[line.substring(0, separator).trim()] =
        line.substring(separator + 1).trim();
  }
  return properties;
}
