import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory;

import 'package:args/args.dart';
import 'package:atode_backup/atode_backup_io.dart';
import 'package:atode_client/atode_client.dart'
    show ServerpodClientHttpException, accountDeletionPage, revokeDevice;
import 'package:atode_core/atode_core.dart';

import '../atode_api.dart';
import '../atode_service.dart';
import '../import/goodlinks/goodlinks_cli.dart';
import '../import/goodlinks/goodlinks_highlights.dart';
import '../import/goodlinks/goodlinks_mapper.dart' show goodLinksNamespace;
import '../import/goodlinks/goodlinks_import.dart';
import '../import/goodlinks/goodlinks_pager.dart';
import '../import/goodlinks/import_checkpoint.dart';
import '../import/goodlinks/import_sender.dart';
import '../import/goodlinks/import_sink.dart';
import '../mcp/serve.dart';
import '../sign_in/browser_sign_in.dart';
import '../sign_in/sign_in.dart';
import '../store/profile.dart';
import '../sync/link_sync.dart';
import '../vault/token_vault.dart';
import '../version.dart';
import 'cli_io.dart';

part 'alfred.dart';
part 'backup_restore.dart';
part 'import_goodlinks.dart';

/// The exit codes of `atode` (GH34-AC17).
abstract final class ExitCodes {
  static const success = 0;

  /// The command line is not valid, or the desktop app turned the MCP
  /// server off (GH30-AC14b).
  static const usage = 1;

  /// No token, a refused token, or a vault that cannot store one.
  static const signIn = 2;

  /// The network or the server failed.
  static const server = 3;

  /// No link, or more than one link, matches.
  static const notFound = 4;

  /// An error in Atode itself, or a local file that it cannot read.
  static const internal = 70;
}

/// The `schema` field of every JSON document (GH34-AC16).
const jsonSchema = 'atode.cli.v1';

/// The server that `atode login` uses when no `--server` is given.
const defaultServerUrl = 'https://atode.nakamadevs.com/';

/// The name of this device in the device list of the web app, from the
/// name of the computer: "atode on NAME", or "atode CLI" with no name.
/// The server takes at most 100 characters.
String deviceLabel(String hostName) {
  final name = hostName.replaceAll(RegExp(r'[\x00-\x1f\x7f]'), '').trim();
  if (name.isEmpty) return 'atode CLI';
  final label = 'atode on $name';
  return label.length <= 100 ? label : label.substring(0, 100);
}

/// How many links `list` and `search` print when no `--limit` is given.
const defaultLimit = 50;

/// A command failed in a way that the person can act on.
final class _Failure implements Exception {
  const _Failure(this.exitCode, this.code, this.message, {this.extra});

  final int exitCode;
  final String code;
  final String message;
  final Map<String, Object?>? extra;
}

_Failure _usage(String message) => _Failure(ExitCodes.usage, 'usage', message);

const _notSignedIn = _Failure(
  ExitCodes.signIn,
  'not_signed_in',
  'Not signed in. Run "atode login".',
);

/// One command: its name, its arguments for the usage text, and what it
/// does.
final class _Command {
  const _Command(this.name, this.arguments, this.summary, this.options);

  final String name;
  final String arguments;
  final String summary;
  final void Function(ArgParser parser) options;
}

void _none(ArgParser parser) {}

void _listOptions(ArgParser parser) => parser
  ..addFlag('all', negatable: false, help: 'Include archived links.')
  ..addOption(
    'limit',
    valueHelp: 'n',
    help: 'Print at most n links; 0 prints all. Default: $defaultLimit.',
  );

final _commands = <_Command>[
  _Command(
    'login',
    '[--token | --no-browser] [--server <url>]',
    'Sign in in the browser, or with --token paste a token from the web app.',
    (parser) => parser
      ..addFlag(
        'token',
        negatable: false,
        help:
            'Read a pasted token from standard input, and open no browser. '
            'For a computer with no browser.',
      )
      ..addFlag(
        'no-browser',
        negatable: false,
        help:
            'Print the sign-in address and open no browser. Open the '
            'address in a browser on this computer.',
      )
      ..addOption(
        'server',
        valueHelp: 'url',
        help: 'The Atode server. Default: the last one, or $defaultServerUrl',
      ),
  ),
  const _Command(
    'logout',
    '',
    'Sign this profile out, and delete its token.',
    _none,
  ),
  _Command(
    'delete-account',
    '[--no-browser]',
    'Open the page of the server that deletes your account and all its '
        'data. The page asks you to sign in and to confirm.',
    (parser) => parser.addFlag(
      'no-browser',
      negatable: false,
      help: 'Print the address of the page and open no browser.',
    ),
  ),
  const _Command(
    'whoami',
    '',
    'Show the server of this profile, and check its token.',
    _none,
  ),
  _Command(
    'save',
    '<url> [--title <text>]',
    'Save a link. It works with no network and syncs later.',
    (parser) =>
        parser.addOption('title', valueHelp: 'text', help: 'The title.'),
  ),
  _Command(
    'list',
    '[--unread] [--all] [--limit <n>]',
    'List the saved links, newest first.',
    (parser) => _listOptions(
      parser..addFlag('unread', negatable: false, help: 'Only unread links.'),
    ),
  ),
  const _Command(
    'search',
    '<words> [--all] [--limit <n>]',
    'Find links with every word in the title or the URL (local copy).',
    _listOptions,
  ),
  const _Command('open', '<ref-or-url>', 'Open a link in the browser.', _none),
  const _Command('read', '<ref-or-url>', 'Mark a link as read.', _none),
  const _Command('unread', '<ref-or-url>', 'Mark a link as not read.', _none),
  const _Command('archive', '<ref-or-url>', 'Archive a link.', _none),
  const _Command(
    'delete',
    '<ref-or-url>...',
    'Delete archived links. This cannot be undone.',
    _none,
  ),
  const _Command(
    'sync',
    '',
    'Send local changes and get the changes of other devices.',
    _none,
  ),
  const _Command(
    'import',
    'goodlinks [--dry-run] [--restart] [--yes]',
    'Copy a GoodLinks library to the account (macOS).',
    _importOptions,
  ),
  const _Command(
    'backup',
    '<folder>',
    'Write a backup of the local copy into a folder.',
    _none,
  ),
  const _Command(
    'restore',
    '<backup folder> [--dry-run] [--yes]',
    'Bring the links of a backup back into the account.',
    _restoreOptions,
  ),
  const _Command(
    'alfred',
    'search [words] | save [url] | sync',
    'The commands that the Alfred workflow calls.',
    _alfredOptions,
  ),
  const _Command(
    'mcp',
    'serve',
    'Serve the links to an AI assistant (MCP) on standard input and output.',
    _none,
  ),
];

void _shared(ArgParser parser) => parser
  ..addFlag('json', negatable: false, help: 'Write one JSON document.')
  ..addOption(
    'profile',
    abbr: 'p',
    valueHelp: 'name',
    help: 'The profile to use. Default: ATODE_PROFILE, or "default".',
  )
  ..addFlag('help', abbr: 'h', negatable: false, help: 'Show this help.');

ArgParser _parser() {
  final parser = ArgParser()
    ..addFlag('version', negatable: false, help: 'Print the version.');
  _shared(parser);
  for (final command in _commands) {
    final sub = parser.addCommand(command.name);
    _shared(sub);
    command.options(sub);
  }
  return parser;
}

String _usageText(ArgParser parser) {
  final width = _commands
      .map((command) => command.name.length)
      .reduce((a, b) => a > b ? a : b);
  return [
    'Save, find, and manage Atode links.',
    '',
    'Usage: atode <command> [arguments]',
    '',
    'Commands:',
    for (final command in _commands)
      '  ${command.name.padRight(width)}  ${command.summary}',
    '',
    'Options:',
    parser.usage,
    '',
    'A <ref> is the first column of "atode list". Exit codes: 0 success, '
        '1 usage, 2 sign-in, 3 network or server, 4 no link or more than '
        'one link.',
  ].join('\n');
}

String _commandUsage(_Command command, ArgParser parser) => [
  command.summary,
  '',
  'Usage: atode ${command.name} ${command.arguments}'.trimRight(),
  '',
  'Options:',
  parser.usage,
].join('\n');

/// Runs one `atode` command line and returns its exit code (GH34-AC17).
///
/// [services] gives the [AtodeService] of a profile name. The binary gives
/// the one on the real folder and vault; a test gives fakes.
///
/// With `--json`, the result is one JSON document on [CliIo.out], and an
/// error is one JSON document on [CliIo.err] (GH34-AC16). No output ever
/// holds a token.
Future<int> runAtode(
  List<String> arguments, {
  required CliIo io,
  required AtodeService Function(String profile) services,
}) async {
  final parser = _parser();
  var json = arguments.contains('--json');

  int fail(_Failure failure) {
    if (json) {
      io.err.writeln(
        _json({
          'schema': jsonSchema,
          'code': failure.code,
          'message': failure.message,
          ...?failure.extra,
        }),
      );
    } else {
      io.err.writeln(failure.message);
    }
    return failure.exitCode;
  }

  final ArgResults top;
  try {
    top = parser.parse(arguments);
  } on FormatException catch (error) {
    // The message names an option, never a value: a pasted token after
    // --token must not come back in the output.
    final message = error is ArgParserException && error.commands.isNotEmpty
        ? 'atode ${error.commands.join(' ')}: ${_safeParseMessage(error)}'
        : 'atode: ${_safeParseMessage(error)}';
    return fail(_usage('$message\nRun "atode --help" for the commands.'));
  }
  final sub = top.command;
  json = top.flag('json') || (sub?.flag('json') ?? false);

  try {
    if (top.flag('version')) {
      _emit(io, json, 'atode $atodeVersion', {'version': atodeVersion});
      return ExitCodes.success;
    }
    if (sub == null) {
      if (top.flag('help') && top.rest.isEmpty) {
        io.out.writeln(_usageText(parser));
        return ExitCodes.success;
      }
      throw _usage(
        top.rest.isEmpty
            ? _usageText(parser)
            // The word is not repeated: it could be a pasted token.
            : 'atode: that is not a command.\n'
                  'Run "atode --help" for the commands.',
      );
    }
    final command = _commands.firstWhere((c) => c.name == sub.name);
    if (sub.flag('help') || top.flag('help')) {
      io.out.writeln(_commandUsage(command, parser.commands[command.name]!));
      return ExitCodes.success;
    }
    // The MCP server has its own profile, also when ATODE_PROFILE names
    // the profile of the terminal (GH29-AC7).
    final profile =
        sub.option('profile') ??
        top.option('profile') ??
        (command.name == 'mcp'
            ? mcpProfile
            : io.environment['ATODE_PROFILE'] ?? Profile.defaultName);
    try {
      Profile.checkName(profile);
    } on FormatException catch (error) {
      throw _usage(error.message);
    }
    final AtodeService service;
    try {
      service = services(profile);
    } on FormatException catch (error) {
      throw _usage('atode: ${error.message}');
    } on StateError catch (error) {
      throw _Failure(ExitCodes.internal, 'no_folder', error.message);
    }
    final run = _Run(io, json, profile, service, sub);
    return await run.command();
  } on _Failure catch (failure) {
    return fail(failure);
  } on NotSignedInException {
    return fail(_notSignedIn);
  } on TokenRefusedException {
    return fail(
      const _Failure(
        ExitCodes.signIn,
        'token_refused',
        'The server refused the token. Run "atode login".',
      ),
    );
  } on ServerException catch (error) {
    return fail(
      _Failure(
        ExitCodes.server,
        'server_failed',
        'The command failed: ${error.message}.',
      ),
    );
  } on SignInException catch (error) {
    return fail(
      _Failure(
        error.network ? ExitCodes.server : ExitCodes.signIn,
        error.network ? 'server_failed' : 'sign_in_failed',
        error.message,
      ),
    );
  } on VaultException catch (error) {
    return fail(_Failure(ExitCodes.signIn, 'vault_failed', error.message));
  } on NoSuchLinkException {
    return fail(
      _Failure(
        ExitCodes.notFound,
        'not_found',
        'No link matches that ref or URL.',
      ),
    );
  } on LinkNotArchivedException catch (error) {
    final ref = linkRef(error.link);
    return fail(
      _Failure(
        ExitCodes.usage,
        'not_archived',
        '$ref is not archived. Archive it first: atode archive $ref',
      ),
    );
  } on LinkNotUniqueException catch (error) {
    return fail(
      _Failure(
        ExitCodes.notFound,
        'not_unique',
        [
          '${error.matches.length} links match "${_clean(error.query)}":',
          for (final link in error.matches) _line(link),
        ].join('\n'),
        extra: {'matches': error.matches.map(_view).toList()},
      ),
    );
  } on Object catch (error) {
    // The text of an unknown error could hold anything, so only its type
    // goes out.
    return fail(
      _Failure(
        ExitCodes.internal,
        'internal',
        'atode failed (${error.runtimeType}). If a file in the profile '
            'folder is damaged, move it away and run "atode sync".',
      ),
    );
  }
}

/// The message of a parse error without the value that the person typed.
String _safeParseMessage(FormatException error) {
  final option = RegExp(r'"(--?[a-z-]+)"').firstMatch(error.message)?.group(1);
  return option == null
      ? 'the command line is not valid.'
      : 'the option $option is not valid here, or its value is missing.';
}

void _emit(CliIo io, bool json, String text, Map<String, Object?> document) {
  if (json) {
    io.out.writeln(_json({'schema': jsonSchema, ...document}));
  } else if (text.isNotEmpty) {
    io.out.writeln(text);
  }
}

/// [text] with each control character as a space, so a title from a web
/// page cannot move the cursor or change colors in the terminal.
String _clean(String text) => text.replaceAll(_unsafeForTerminal, ' ').trim();

/// The C0 and C1 control characters, the line separators, and the
/// characters that change the direction of text, which can make the URL
/// after a title look like another URL.
final _unsafeForTerminal = RegExp(
  '[\\x00-\\x1f\\x7f-\\x9f\\u2028\\u2029\\u202a-\\u202e\\u2066-\\u2069]',
);

/// [document] as JSON on one line. `jsonEncode` escapes the C0 control
/// characters; this also escapes the others, so a title cannot send them to
/// a terminal. A JSON parser reads the same text back.
String _json(Map<String, Object?> document) =>
    jsonEncode(document).replaceAllMapped(
      RegExp('[\\x7f-\\x9f\\u2028\\u2029\\u202a-\\u202e\\u2066-\\u2069]'),
      (match) =>
          '\\u${match[0]!.codeUnitAt(0).toRadixString(16).padLeft(4, '0')}',
    );

String _title(Link link) {
  final title = _clean(link.title);
  return title.isEmpty ? '(no title)' : title;
}

/// One link as a line of `list`: ref, title, and URL (GH34-AC13).
String _line(Link link) =>
    '${linkRef(link)}  ${_title(link)}  ${_clean(link.url)}';

/// One link in a JSON document.
Map<String, Object?> _view(Link link) => {
  'ref': linkRef(link),
  'url': link.url,
  'normalizedUrl': link.normalizedUrl,
  'title': link.title,
  'savedAt': link.savedAt.toIso8601String(),
  'readAt': link.readAt?.toIso8601String(),
  'archivedAt': link.archivedAt?.toIso8601String(),
  'favorite': link.favorite,
  'tags': link.tags,
  'source': link.source.name,
  // Unchanged, by namespace (GH41-AC17).
  'customAttributes': link.customAttributes,
};

/// A time of day in the time zone of the person: `HH:MM:SS`.
String _timeOfDay(DateTime time) {
  final local = time.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
}

/// One parsed command with what it needs.
final class _Run {
  _Run(this.io, this.json, this.profile, this.service, this.args);

  final CliIo io;
  final bool json;
  final String profile;
  final AtodeService service;
  final ArgResults args;

  String get name => args.name!;

  void emit(String text, Map<String, Object?> document) =>
      _emit(io, json, text, {'command': name, ...document});

  Future<int> command() => switch (name) {
    'login' => login(),
    'logout' => logout(),
    'whoami' => whoami(),
    'delete-account' => deleteAccount(),
    'save' => save(),
    'list' => list(),
    'search' => search(),
    'open' => open(),
    'read' => change('Marked read', service.markRead),
    'unread' => change('Marked unread', service.markUnread),
    'archive' => change('Archived', service.archive),
    'delete' => delete(),
    'sync' => sync(),
    'import' => importGoodLinks(),
    'backup' => backup(),
    'restore' => restore(),
    'mcp' => mcp(),
    'alfred' => alfred(),
    _ => throw StateError('No code for the command $name.'),
  };

  /// The one argument of a command that takes one.
  String one(String what) {
    if (args.rest.length != 1) {
      throw _usage('atode $name takes one argument: $what.');
    }
    return args.rest.single;
  }

  void none() {
    if (args.rest.isNotEmpty) throw _usage('atode $name takes no arguments.');
  }

  /// The `--limit` value, where 0 prints all.
  int limit() {
    final text = args.option('limit');
    if (text == null) return defaultLimit;
    final value = int.tryParse(text);
    if (value == null || value < 0) {
      throw _usage('atode $name: --limit takes a number, 0 or more.');
    }
    return value == 0 ? AtodeService.everyLink : value;
  }

  Future<int> login() async {
    // The token never comes as an argument, so it cannot show in `ps` or
    // in the shell history (GH34-AC5).
    if (args.rest.isNotEmpty) {
      throw _usage(
        'atode login takes no arguments. Paste the token on standard '
        'input, not on the command line.',
      );
    }
    final wanted =
        args.option('server') ??
        await service.settings.serverUrl() ??
        defaultServerUrl;
    final String serverUrl;
    try {
      serverUrl = checkServerUrl(wanted);
    } on FormatException catch (error) {
      throw _usage('atode login: ${error.message}');
    }
    final fromEnvironment = service.tokenFromEnvironment;
    final noBrowser = args.flag('no-browser');
    if (noBrowser && (args.flag('token') || fromEnvironment)) {
      throw _usage('atode login: --no-browser is for the browser sign-in.');
    }
    if (noBrowser && json) {
      // The address goes to standard error, which --json keeps for the
      // error document.
      throw _usage('atode login: --no-browser does not work with --json.');
    }
    if (!fromEnvironment && !args.flag('token')) {
      // The browser sign-in (GH34-AC3): nothing to paste.
      await service.signIn(
        BrowserSignIn(
          listen: io.listenLoopback,
          openUrl: noBrowser ? null : io.openUrl,
          post: io.postForm,
          label: deviceLabel(io.hostName),
          installationId: await service.settings.installationId(io.random),
          // With --json, standard error holds only the error document.
          note: json ? null : io.err.writeln,
        ),
        serverUrl,
      );
      final vault = service.vault.description;
      emit('Signed in on $serverUrl. The sign-in is in $vault.', {
        'serverUrl': serverUrl,
        'profile': profile,
        'vault': vault,
      });
      return ExitCodes.success;
    }
    await service.signIn(
      PastedTokenSignIn(
        readToken: fromEnvironment
            ? () => service.vault.read(profile)
            : () => io.readSecret(
                'Make a client in the web app at $serverUrl and paste its '
                'token here: ',
              ),
        open: service.open,
        trade: !fromEnvironment,
      ),
      serverUrl,
    );
    final vault = service.vault.description;
    emit(
      fromEnvironment
          ? 'Signed in on $serverUrl. The token comes from $vault; no '
                'token is stored.'
          : 'Signed in on $serverUrl. The token is in $vault.',
      {'serverUrl': serverUrl, 'profile': profile, 'vault': vault},
    );
    return ExitCodes.success;
  }

  Future<int> logout() async {
    none();
    // A device session ends on the server too (GH53-AC28).
    final session = await service.deviceSession();
    final revoked =
        session != null &&
        await revokeDevice(session.serverUrl, session.token, io.postForm);
    final deleted = await service.signOut();
    emit(
      !deleted
          ? 'No token is stored for profile "$profile".'
          : revoked
          ? 'Signed out: the server ended the sign-in of profile '
                '"$profile", and it is deleted from '
                '${service.vault.description}. The local copy stays.'
          : 'Signed out: the token of profile "$profile" is deleted from '
                '${service.vault.description}. The local copy stays. The '
                'token still works until you revoke its client in the web '
                'app.',
      {'profile': profile, 'deleted': deleted, 'revoked': revoked},
    );
    return ExitCodes.success;
  }

  /// Opens the deletion page of the server of this profile. The CLI
  /// deletes nothing itself: the page asks for the web sign-in and the
  /// typed account name, so a token alone cannot delete the account.
  Future<int> deleteAccount() async {
    none();
    final serverUrl = await service.settings.serverUrl();
    final signedIn =
        service.tokenFromEnvironment ||
        await service.credentials.read() != null;
    if (serverUrl == null || !signedIn) throw _notSignedIn;
    final page = '${accountDeletionPage(serverUrl)}';
    final noBrowser = args.flag('no-browser');
    if (!noBrowser) await io.openUrl(page);
    emit(
      '${noBrowser ? 'Open' : 'Opened'} $page. Sign in there. Download a '
      'backup first, then type the account name to confirm. The '
      'local copy on this computer stays.',
      {'url': page, 'opened': !noBrowser},
    );
    return ExitCodes.success;
  }

  Future<int> whoami() async {
    none();
    final serverUrl = await service.checkSignIn();
    final vault = service.vault.description;
    emit(
      'Signed in on $serverUrl (profile "$profile", token in $vault). The '
      'server accepts the token.',
      {'serverUrl': serverUrl, 'profile': profile, 'vault': vault},
    );
    return ExitCodes.success;
  }

  Future<int> save() async {
    final url = one('the URL');
    // Only the URL check is a usage error. A local file that cannot be
    // read also throws FormatException, and that is not one.
    try {
      normalizeUrl(url);
    } on FormatException catch (error) {
      throw _usage('atode save: ${error.message}');
    }
    final result = await service.save(url, title: args.option('title') ?? '');
    final ref = linkRef(result.link);
    if (!result.created) {
      emit('Already saved as $ref.', {
        'created': false,
        'link': _view(result.link),
        'sync': null,
      });
      return ExitCodes.success;
    }
    final outcome = await _syncAfterWrite();
    emit(
      switch (outcome?.status) {
        SyncStatus.synced => 'Saved $ref and synced.',
        null => 'Saved $ref; will sync after "atode login".',
        _ => 'Saved $ref; will sync later (${_reason(outcome!)}).',
      },
      {'created': true, 'link': _view(result.link), 'sync': _syncView(outcome)},
    );
    return ExitCodes.success;
  }

  Future<int> list() async {
    none();
    final links = await service.list(
      unread: args.flag('unread'),
      includeArchived: args.flag('all'),
      limit: limit(),
    );
    emit(links.map(_line).join('\n'), {'links': links.map(_view).toList()});
    return ExitCodes.success;
  }

  Future<int> search() async {
    final query = args.rest.join(' ').trim();
    if (query.isEmpty) {
      throw _usage('atode search takes one or more words.');
    }
    final links = await service.search(
      query,
      includeArchived: args.flag('all'),
      limit: limit(),
    );
    emit(links.map(_line).join('\n'), {
      'query': query,
      'links': links.map(_view).toList(),
    });
    return ExitCodes.success;
  }

  Future<int> open() async {
    final link = await service.find(one('a ref or a URL'));
    try {
      await io.openUrl(link.url);
    } on Object {
      throw _Failure(
        ExitCodes.internal,
        'open_failed',
        'Could not open the browser. The URL is ${_clean(link.url)}',
      );
    }
    emit('Opened ${_clean(link.url)}', {'link': _view(link)});
    return ExitCodes.success;
  }

  Future<int> change(
    String done,
    Future<Link> Function(String refOrUrl) change,
  ) async {
    final link = await change(one('a ref or a URL'));
    final outcome = await _syncAfterWrite();
    final note = switch (outcome?.status) {
      SyncStatus.synced => 'Synced.',
      null => 'Will sync after "atode login".',
      _ => 'Will sync later (${_reason(outcome!)}).',
    };
    emit('$done: ${linkRef(link)}  ${_title(link)}. $note', {
      'link': _view(link),
      'sync': _syncView(outcome),
    });
    return ExitCodes.success;
  }

  Future<int> delete() async {
    if (args.rest.isEmpty) {
      throw _usage('atode delete takes one or more refs or URLs.');
    }
    final deleted = await service.deleteArchived(args.rest);
    final outcome = await _syncAfterWrite();
    final note = switch (outcome?.status) {
      SyncStatus.synced => 'Synced.',
      null => 'Will sync after "atode login".',
      _ => 'Will sync later (${_reason(outcome!)}).',
    };
    final count = deleted.length == 1
        ? '1 archived link'
        : '${deleted.length} archived links';
    emit(
      [
        for (final link in deleted)
          'Deleted: ${linkRef(link)}  ${_title(link)}.',
        'Deleted $count. $note',
      ].join('\n'),
      {
        'deleted': [for (final link in deleted) _view(link)],
        'sync': _syncView(outcome),
      },
    );
    return ExitCodes.success;
  }

  Future<int> sync() async {
    none();
    final outcome = await service.sync();
    if (outcome == null) throw _notSignedIn;
    switch (outcome.status) {
      case SyncStatus.synced:
        emit('Synced: ${outcome.sent} sent, ${outcome.received} received.', {
          'sync': _syncView(outcome),
        });
        return ExitCodes.success;
      case SyncStatus.waits:
        throw _Failure(
          ExitCodes.server,
          'sync_waits',
          'Sync waits: too many requests. Next try at '
              '${_timeOfDay(outcome.retryAt!)}.',
          extra: {'sync': _syncView(outcome)},
        );
      case SyncStatus.refused:
        throw _Failure(
          ExitCodes.signIn,
          'token_refused',
          'Sync failed: ${outcome.error}. Run "atode login".',
          extra: {'sync': _syncView(outcome)},
        );
      case SyncStatus.failed:
        throw _Failure(
          ExitCodes.server,
          'sync_failed',
          'Sync failed: ${outcome.error}.',
          extra: {'sync': _syncView(outcome)},
        );
    }
  }

  Future<int> mcp() async {
    if (args.rest.length != 1 || args.rest.single != 'serve') {
      throw _usage('atode mcp takes one argument: serve.');
    }
    // The desktop app's switch (GH30-AC14b). It is checked before the
    // protocol opens, so a client sees the server end at once.
    if (!await service.settings.mcpEnabled()) {
      throw const _Failure(
        ExitCodes.usage,
        'mcp_off',
        'The Atode desktop app turned the MCP server off. Turn it on in the '
            'settings of the app.',
      );
    }
    final input = io.input;
    final output = io.output;
    if (input == null || output == null) {
      throw const _Failure(
        ExitCodes.internal,
        'no_streams',
        'atode mcp serve needs standard input and standard output.',
      );
    }
    await serveMcp(
      service: service,
      input: input,
      output: output,
      err: io.err,
      clock: io.clock,
    );
    return ExitCodes.success;
  }

  /// Syncs after a local write, with one try: a person waits for this
  /// command, so a `429` does not hold it. The write is stored and queued
  /// already, so no error of the sync fails the command.
  Future<SyncOutcome?> _syncAfterWrite() async {
    try {
      return await service.sync(tries: 1);
    } on VaultException {
      return const SyncOutcome.failed('the token store did not answer');
    } on Object {
      return const SyncOutcome.failed('the sync failed');
    }
  }

  /// Why a sync did not finish, for the end of a "will sync later" line.
  String _reason(SyncOutcome outcome) => outcome.status == SyncStatus.waits
      ? 'too many requests; next try at ${_timeOfDay(outcome.retryAt!)}'
      : outcome.error ?? 'the sync failed';

  Map<String, Object?>? _syncView(SyncOutcome? outcome) => outcome == null
      ? null
      : {
          'status': outcome.status.name,
          'sent': outcome.sent,
          'received': outcome.received,
          'retryAt': outcome.retryAt?.toIso8601String(),
          'error': outcome.error,
        };
}
