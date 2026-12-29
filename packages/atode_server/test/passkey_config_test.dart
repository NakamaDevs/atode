import 'dart:convert';
import 'dart:io';

import 'package:atode_server/src/handoff/client_registry.dart';
import 'package:atode_server/src/handoff/handoff.dart';
import 'package:atode_server/src/passkeys/passkey_config.dart';
import 'package:test/test.dart';

void main() {
  final origin = Uri.parse('https://atode.example');
  final badSetting = throwsA(isA<StateError>());

  PasskeyConfig read(Map<String, String> environment, {Uri? at}) =>
      readPasskeyConfig(environment, publicOrigin: at ?? origin);

  group('GH53-AC10 the relying party', () {
    test('is the host of the public origin, and its origin is allowed', () {
      final config = read(const {});
      expect(config.relyingParty.id, 'atode.example');
      expect(config.relyingParty.origins, {'https://atode.example'});
      final local = read(
        const {},
        at: Uri.parse('http://localhost:8080'),
      ).relyingParty;
      expect(local.id, 'localhost');
      expect(local.origins, {'http://localhost:8080'});
    });

    test('may be a parent domain, but no other host', () {
      final at = Uri.parse('https://app.atode.example');
      expect(
        read({passkeyRpIdVariable: 'Atode.Example'}, at: at).relyingParty.id,
        'atode.example',
      );
      for (final bad in ['other.example', 'tode.example', 'a b']) {
        expect(
          () => read({passkeyRpIdVariable: bad}, at: at),
          badSetting,
          reason: bad,
        );
      }
    });

    test('takes app and extension origins, and refuses a web origin', () {
      final android = 'android:apk-key-hash:${'A' * 43}';
      final extension = 'chrome-extension://${'a' * 32}';
      final config = read({passkeyOriginsVariable: ' $android, $extension ,'});
      expect(config.relyingParty.origins, {
        'https://atode.example',
        android,
        extension,
      });
      for (final bad in [
        'https://evil.example',
        'https://atode.example/',
        'android:apk-key-hash:short',
        'chrome-extension://${'z' * 32}',
        '*',
      ]) {
        expect(
          () => read({passkeyOriginsVariable: bad}),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains(passkeyOriginsVariable),
            ),
          ),
          reason: bad,
        );
      }
    });
  });

  group('GH53-AC10 the check at start', () {
    final real = Uri.parse('https://atode.example');
    final androidOrigin = 'android:apk-key-hash:${'A' * 43}';

    test('the public origin is a good entry when the origin is known', () {
      checkPasskeySettings({
        passkeyOriginsVariable: 'https://atode.example,$androidOrigin',
        passkeyRpIdVariable: 'atode.example',
      }, publicOrigin: real);
    });

    test('a wrong relying party ID and another web origin stop the start '
        'when the origin is known', () {
      expect(
        () => checkPasskeySettings({
          passkeyRpIdVariable: 'other.example',
        }, publicOrigin: real),
        throwsStateError,
      );
      expect(
        () => checkPasskeySettings({
          passkeyOriginsVariable: 'https://other.example',
        }, publicOrigin: real),
        throwsStateError,
      );
    });

    test('with no origin yet, a web origin waits and a bad entry of '
        'another form stops the start', () {
      checkPasskeySettings({
        passkeyOriginsVariable: 'https://atode.example,$androidOrigin',
        passkeyRpIdVariable: 'atode.example',
      }, publicOrigin: null);
      expect(
        () => checkPasskeySettings({
          passkeyOriginsVariable: 'android:apk-key-hash:short',
        }, publicOrigin: null),
        throwsStateError,
      );
      expect(
        () => checkPasskeySettings({
          iosAppIdsVariable: 'not an app id',
        }, publicOrigin: null),
        throwsStateError,
      );
    });
  });

  group('GH22-AC5 the iOS passkey origins', () {
    test('are empty with no setting, so every iOS sign-in is refused', () {
      expect(read(const {}).appOrigins['atode-ios'], isEmpty);
    });

    test('take the public origin and app origins', () {
      final config = read({
        iosPasskeyOriginsVariable:
            'https://atode.example, ios:bundle-id:com.example.atode',
      });
      expect(config.appOrigins['atode-ios'], {
        'https://atode.example',
        'ios:bundle-id:com.example.atode',
      });
      // The iOS list does not widen the web list.
      expect(
        config.relyingParty.origins,
        isNot(contains('ios:bundle-id:com.example.atode')),
      );
    });

    test('refuse an entry that is not an origin', () {
      for (final bad in ['atode', 'https://a b', 'x:', 'HTTPS:x']) {
        expect(
          () => read({iosPasskeyOriginsVariable: bad}),
          badSetting,
          reason: bad,
        );
      }
    });
  });

  group('GH22-AC4 the Android passkey origins', () {
    // The key hash is the base64url text of the 32 bytes of a fingerprint.
    final first = List.filled(32, 'AB').join(':');
    final second = List.filled(32, 'CD').join(':');
    final origins = {
      for (final byte in [0xab, 0xcd])
        'android:apk-key-hash:'
            '${base64Url.encode(List.filled(32, byte)).replaceAll('=', '')}',
    };

    test('are empty with no Android app', () {
      expect(read(const {}).appOrigins['atode-android'], isEmpty);
    });

    test('are the certificates of ATODE_ANDROID_APPS, for the Android app '
        'only', () {
      final config = read({
        androidAppsVariable: 'com.example.atode=$first+$second',
      });
      expect(config.appOrigins['atode-android'], origins);
      expect(config.appOrigins['atode-ios'], isEmpty);
      // They do not widen the web list.
      expect(config.relyingParty.origins, {'https://atode.example'});
    });

    test('an entry of ATODE_PASSKEY_ORIGINS is not an origin of the '
        'Android app', () {
      final config = read({passkeyOriginsVariable: origins.first});
      expect(config.appOrigins['atode-android'], isEmpty);
    });

    test('GH22-AC17 the value of deploy/compose.yaml names the three Play '
        'certificates, and not the upload key', () {
      final line = File('../../deploy/compose.yaml')
          .readAsLinesSync()
          .singleWhere(
            (line) => line.trim().startsWith('$androidAppsVariable:'),
          );
      final value = line.split('$androidAppsVariable:').last.trim();
      final app = read({androidAppsVariable: value.replaceAll('"', '')})
          .androidApps
          .single;
      expect(app.packageName, 'com.nakamadevs.atode');
      expect(
        [for (final print in app.fingerprints) print.substring(0, 11)],
        ['E4:68:B0:D2', '18:09:68:8F', '2C:13:2A:BE'],
      );
    });
  });

  group('GH53-AC18 the app files', () {
    test('are absent with no app', () {
      final config = read(const {});
      expect(config.appleAppSiteAssociation, isNull);
      expect(config.assetLinks, isNull);
    });

    test('name the iOS apps', () {
      final config = read({
        iosAppIdsVariable: 'ABCDE12345.com.example.atode, ABCDE12345.dev.x',
      });
      final file = jsonDecode(config.appleAppSiteAssociation!) as Map;
      expect(file['webcredentials'], {
        'apps': ['ABCDE12345.com.example.atode', 'ABCDE12345.dev.x'],
      });
      expect(file['applinks'], {
        'details': [
          {
            'appIDs': ['ABCDE12345.com.example.atode', 'ABCDE12345.dev.x'],
            'components': [
              {'/': '/app/oauth/ios'},
            ],
          },
        ],
      });
      expect(() => read({iosAppIdsVariable: 'com.example.atode'}), badSetting);
    });

    test('name the Android apps with fingerprints in colon form', () {
      final first = 'ab' * 32;
      final second = List.filled(32, 'CD').join(':');
      final config = read({
        androidAppsVariable: 'com.example.atode=$first+$second',
      });
      final links = jsonDecode(config.assetLinks!) as List;
      final target = (links.single as Map)['target'] as Map;
      expect(target['package_name'], 'com.example.atode');
      expect(target['sha256_cert_fingerprints'], [
        List.filled(32, 'AB').join(':'),
        second,
      ]);
      expect((links.single as Map)['relation'], [
        'delegate_permission/common.handle_all_urls',
        'delegate_permission/common.get_login_creds',
      ]);
      for (final bad in ['com.example.atode', 'atode=$first', 'a.b=1234']) {
        expect(() => read({androidAppsVariable: bad}), badSetting, reason: bad);
      }
    });
  });

  group('GH53-AC19 the client registry', () {
    final id = 'abcdefghijklmnop' * 2;
    final registry = ClientRegistry(extensionIds: [id]);
    final extension = registry.kind('atode-chrome-extension')!;
    final cli = registry.kind('atode-cli')!;

    test('reads the extension IDs, and refuses a bad one', () {
      expect(
        ClientRegistry.fromEnvironment({extensionIdsVariable: ' $id ,'})
            .extensionIds,
        {id},
      );
      expect(ClientRegistry.fromEnvironment(const {}).extensionIds, isEmpty);
      expect(
        () => ClientRegistry.fromEnvironment({extensionIdsVariable: 'abc'}),
        badSetting,
      );
    });

    test('GH-84: the value of deploy/compose.yaml allows the GitHub ZIP '
        'and the Store item, and no other ID', () {
      const github = 'hcmmleoimidfhekojfiemiehkocohfod';
      const store = 'demonegdocanclehldpdkjjfacaddibe';
      final both = ClientRegistry.fromEnvironment({
        extensionIdsVariable: '$github,$store',
      });
      expect(both.extensionIds, {github, store});
      final kind = both.kind('atode-chrome-extension')!;
      for (final allowed in [github, store]) {
        expect(
          both.allows(kind, 'https://$allowed.chromiumapp.org/oauth'),
          isTrue,
          reason: allowed,
        );
      }
      expect(
        both.allows(kind, 'https://${'a' * 32}.chromiumapp.org/oauth'),
        isFalse,
      );
    });

    test('knows the seven client kinds only', () {
      for (final known in [
        'atode-chrome-extension',
        'atode-cli',
        'atode-alfred',
        'atode-desktop',
        'atode-mcp-local',
        'atode-ios',
        'atode-android',
      ]) {
        expect(registry.kind(known), isNotNull, reason: known);
      }
      expect(registry.kind('atode-web'), isNull);
      expect(registry.kind(null), isNull);
    });

    test('allows the exact extension redirect of a listed ID', () {
      expect(
        registry.allows(extension, 'https://$id.chromiumapp.org/oauth'),
        isTrue,
      );
      for (final bad in [
        'https://${'b' * 32}.chromiumapp.org/oauth',
        'http://$id.chromiumapp.org/oauth',
        'https://$id.chromiumapp.org/oauth/',
        'https://$id.chromiumapp.org/oauth?x=1',
        'https://$id.chromiumapp.org/oauth#x',
        'https://$id.chromiumapp.org/',
        'https://$id.chromiumapp.org.evil.example/oauth',
        'https://user@$id.chromiumapp.org/oauth',
        'https://$id.chromiumapp.org/oauth\nx',
        'http://127.0.0.1:5000/callback',
      ]) {
        expect(registry.allows(extension, bad), isFalse, reason: bad);
      }
    });

    test('allows the loopback literals with any port, and nothing else', () {
      for (final good in [
        'http://127.0.0.1:1/callback',
        'http://127.0.0.1:65535/callback',
        'http://[::1]:49152/callback',
      ]) {
        expect(registry.allows(cli, good), isTrue, reason: good);
      }
      for (final bad in [
        'http://localhost:49152/callback',
        'https://127.0.0.1:49152/callback',
        'http://127.0.0.1/callback',
        'http://127.0.0.1:0/callback',
        'http://127.0.0.1:65536/callback',
        'http://127.0.0.1:049152/callback',
        'http://127.0.0.1:49152/callback/',
        'http://127.0.0.1:49152/callback?x=1',
        'http://127.0.0.1:49152/',
        'http://127.0.0.2:49152/callback',
        'http://127.0.0.1.evil.example:49152/callback',
        'http://user@127.0.0.1:49152/callback',
        'http://0x7f.0.0.1:49152/callback',
        'https://$id.chromiumapp.org/oauth',
      ]) {
        expect(registry.allows(cli, bad), isFalse, reason: bad);
      }
    });
  });

  group('GH22-AC8 the redirect of the iOS app', () {
    final registry = ClientRegistry();
    final ios = registry.kind('atode-ios')!;
    const host = 'atode.example';

    test('is the app kind, named iPhone app', () {
      expect(ios.redirect, RedirectKind.app);
      expect(ios.name, 'iPhone app');
    });

    test('allows only https://<public host>/app/oauth/ios', () {
      expect(
        registry.allows(ios, 'https://$host/app/oauth/ios', appHost: host),
        isTrue,
      );
      for (final bad in [
        'atode://app/oauth/ios',
        'com.nakamadevs.atode:/app/oauth/ios',
        'http://$host/app/oauth/ios',
        'https://other.example/app/oauth/ios',
        'https://$host.evil.example/app/oauth/ios',
        'https://$host:8443/app/oauth/ios',
        'https://$host/app/oauth/ios?x=1',
        'https://$host/app/oauth/ios#x',
        'https://user@$host/app/oauth/ios',
        'https://$host/app/oauth/ios/',
        'https://$host/app/oauth/android',
        'https://$host/app/oauth/IOS',
        'https://$host/app/oauth/ios\nx',
        'http://127.0.0.1:49152/callback',
      ]) {
        expect(registry.allows(ios, bad, appHost: host), isFalse, reason: bad);
      }
    });

    test('allows nothing when the server has no public host', () {
      expect(registry.allows(ios, 'https://$host/app/oauth/ios'), isFalse);
    });

    test('the other kinds take no app redirect', () {
      final cli = registry.kind('atode-cli')!;
      expect(
        registry.allows(cli, 'https://$host/app/oauth/ios', appHost: host),
        isFalse,
      );
    });

    test('the authorize query takes it, with iPhone app as the label', () {
      final request = readAuthorize(registry, {
        'client_id': 'atode-ios',
        'redirect_uri': 'https://$host/app/oauth/ios',
        'response_type': 'code',
        'state': 'state',
        'code_challenge': 'A' * 43,
        'code_challenge_method': 'S256',
      }, appHost: host);
      expect(request.kind.id, 'atode-ios');
      expect(request.label, 'iPhone app');
      expect(registry.describe(ios, request.redirectUri), 'this iPhone');
    });
  });

  group('GH22-AC8 the redirect of the Android app', () {
    final registry = ClientRegistry();
    final android = registry.kind('atode-android')!;
    const host = 'atode.example';

    test('is the app kind, named Android app', () {
      expect(android.redirect, RedirectKind.app);
      expect(android.name, 'Android app');
    });

    test('allows only https://<public host>/app/oauth/android', () {
      const good = 'https://$host/app/oauth/android';
      expect(registry.allows(android, good, appHost: host), isTrue);
      expect(registry.allows(android, good), isFalse);
      for (final bad in [
        'atode://app/oauth/android',
        'com.nakamadevs.atode:/app/oauth/android',
        'http://$host/app/oauth/android',
        'https://other.example/app/oauth/android',
        'https://$host.evil.example/app/oauth/android',
        'https://$host:8443/app/oauth/android',
        '$good?x=1',
        '$good#x',
        'https://user@$host/app/oauth/android',
        '$good/',
        'https://$host/app/oauth/ios',
        'https://$host/app/oauth/Android',
        '$good\nx',
        'http://127.0.0.1:49152/callback',
      ]) {
        expect(
          registry.allows(android, bad, appHost: host),
          isFalse,
          reason: bad,
        );
      }
    });

    test('the authorize query takes it, with Android app as the label', () {
      final request = readAuthorize(registry, {
        'client_id': 'atode-android',
        'redirect_uri': 'https://$host/app/oauth/android',
        'response_type': 'code',
        'state': 'state',
        'code_challenge': 'A' * 43,
        'code_challenge_method': 'S256',
      }, appHost: host);
      expect(request.label, 'Android app');
      expect(
        registry.describe(android, request.redirectUri),
        'this Android device',
      );
    });
  });

  group('GH53-AC20 the authorize query', () {
    final id = 'abcdefghijklmnop' * 2;
    final registry = ClientRegistry(extensionIds: [id]);
    final good = {
      'client_id': 'atode-cli',
      'redirect_uri': 'http://127.0.0.1:49152/callback',
      'response_type': 'code',
      'state': 'state',
      'code_challenge': 'A' * 43,
      'code_challenge_method': 'S256',
    };

    Matcher refused(String error, {required bool redirect}) => throwsA(
      isA<AuthorizeRefused>()
          .having((e) => e.error, 'error', error)
          .having((e) => e.redirect, 'redirect', redirect),
    );

    test('passes, with the kind name as the default label', () {
      final request = readAuthorize(registry, good);
      expect(request.kind.id, 'atode-cli');
      expect(request.label, 'Command line');
      expect(request.installationId, isNull);
      expect(
        readAuthorize(registry, {...good, 'label': '  Laptop '}).label,
        'Laptop',
      );
    });

    test('never redirects for an unknown client or redirect', () {
      for (final change in [
        {'client_id': 'other'},
        {'redirect_uri': 'https://evil.example/callback'},
        {'redirect_uri': 'https://$id.chromiumapp.org/oauth'},
      ]) {
        expect(
          () => readAuthorize(registry, {...good, ...change}),
          refused('invalid_request', redirect: false),
          reason: '$change',
        );
      }
      expect(
        () => readAuthorize(registry, {...good}..remove('redirect_uri')),
        refused('invalid_request', redirect: false),
      );
    });

    test('sends the other errors to the client', () {
      expect(
        () => readAuthorize(registry, {...good, 'response_type': 'token'}),
        refused('unsupported_response_type', redirect: true),
      );
      for (final change in [
        {'code_challenge_method': 'plain'},
        {'code_challenge': 'short'},
        {'code_challenge': '${'A' * 42}='},
        {'state': ''},
        {'state': 'a\nb'},
        {'state': 'x' * 513},
        {'label': 'x' * 101},
        {'label': 'a\u0007b'},
        {'installation_id': 'short'},
        {'installation_id': 'bad id!!'},
      ]) {
        expect(
          () => readAuthorize(registry, {...good, ...change}),
          refused('invalid_request', redirect: true),
          reason: '$change',
        );
      }
      for (final missing in [
        'state',
        'code_challenge',
        'code_challenge_method',
      ]) {
        expect(
          () => readAuthorize(registry, {...good}..remove(missing)),
          refused('invalid_request', redirect: true),
          reason: missing,
        );
      }
    });

    test('the client redirect keeps the redirect URI and adds the issuer', () {
      final uri = clientRedirect(
        'http://[::1]:49152/callback',
        state: 'a b&c',
        issuer: Uri.parse('https://atode.example/x'),
        parameters: {'code': 'c'},
      );
      expect(uri.host, '::1');
      expect(uri.port, 49152);
      expect(uri.path, '/callback');
      expect(uri.queryParameters, {
        'code': 'c',
        'state': 'a b&c',
        'iss': 'https://atode.example',
      });
    });
  });
}
