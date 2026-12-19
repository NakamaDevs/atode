/* AUTOMATICALLY GENERATED CODE DO NOT MODIFY */
/*   To generate run: "serverpod generate"    */

// ignore_for_file: implementation_imports
// ignore_for_file: library_private_types_in_public_api
// ignore_for_file: non_constant_identifier_names
// ignore_for_file: public_member_api_docs
// ignore_for_file: type_literal_in_constant_pattern
// ignore_for_file: use_super_parameters
// ignore_for_file: invalid_use_of_internal_member

// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:atode_server/src/generated/articles/article_update.dart'
    as _ijsvi1da;
import 'package:atode_server/src/generated/backups/backup_report_data.dart'
    as _ilpsiu64;
import 'package:atode_server/src/generated/links/attributes_update.dart'
    as _ixnofejf;
import 'package:atode_server/src/generated/links/link_data.dart' as _ikshofeo;
import 'package:atode_server/src/generated/links/link_query.dart' as _ir825n2k;
import 'package:atode_server/src/generated/links/link_state_data.dart'
    as _ind7eirx;
import 'package:serverpod/serverpod.dart' as _is;

import '../accounts/account_endpoint.dart' as _izzfgwyn;
import '../accounts/device_endpoint.dart' as _ir51a7e0;
import '../articles/article_endpoint.dart' as _i1lizuos;
import '../backups/backup_endpoint.dart' as _i96fuewi;
import '../links/link_endpoint.dart' as _iu7d81qv;

class Endpoints extends _is.EndpointDispatch {
  @override
  void initializeEndpoints(_is.Server server) {
    initializeOwnEndpoints(server);
  }

  @override
  void initializeOwnEndpoints(_is.Server server) {
    var endpoints = <String, _is.Endpoint>{
      'account': _izzfgwyn.AccountEndpoint()
        ..initialize(server, 'account', null),
      'device': _ir51a7e0.DeviceEndpoint()..initialize(server, 'device', null),
      'article': _i1lizuos.ArticleEndpoint()
        ..initialize(server, 'article', null),
      'backup': _i96fuewi.BackupEndpoint()..initialize(server, 'backup', null),
      'link': _iu7d81qv.LinkEndpoint()..initialize(server, 'link', null),
    };
    connectors['account'] = _is.EndpointConnector(
      name: 'account',
      endpoint: endpoints['account']!,
      methodConnectors: {
        'me': _is.MethodConnector(
          name: 'me',
          params: {},
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _izzfgwyn.AccountEndpoint).me(session),
        ),
        'listPasskeys': _is.MethodConnector(
          name: 'listPasskeys',
          params: {},
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _izzfgwyn.AccountEndpoint).listPasskeys(
                session,
              ),
        ),
        'renamePasskey': _is.MethodConnector(
          name: 'renamePasskey',
          params: {
            'passkeyId': _is.ParameterDescription(
              name: 'passkeyId',
              type: _is.getType<_is.UuidValue>(),
              nullable: false,
            ),
            'label': _is.ParameterDescription(
              name: 'label',
              type: _is.getType<String>(),
              nullable: false,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _izzfgwyn.AccountEndpoint).renamePasskey(
                session,
                params['passkeyId'],
                params['label'],
              ),
        ),
        'deletePasskey': _is.MethodConnector(
          name: 'deletePasskey',
          params: {
            'passkeyId': _is.ParameterDescription(
              name: 'passkeyId',
              type: _is.getType<_is.UuidValue>(),
              nullable: false,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _izzfgwyn.AccountEndpoint).deletePasskey(
                session,
                params['passkeyId'],
              ),
        ),
        'newRecoveryCode': _is.MethodConnector(
          name: 'newRecoveryCode',
          params: {},
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _izzfgwyn.AccountEndpoint)
                  .newRecoveryCode(session),
        ),
        'recentLinks': _is.MethodConnector(
          name: 'recentLinks',
          params: {
            'limit': _is.ParameterDescription(
              name: 'limit',
              type: _is.getType<int>(),
              nullable: false,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _izzfgwyn.AccountEndpoint).recentLinks(
                session,
                params['limit'],
              ),
        ),
        'archivedLinks': _is.MethodConnector(
          name: 'archivedLinks',
          params: {
            'offset': _is.ParameterDescription(
              name: 'offset',
              type: _is.getType<int>(),
              nullable: false,
            ),
            'limit': _is.ParameterDescription(
              name: 'limit',
              type: _is.getType<int>(),
              nullable: false,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _izzfgwyn.AccountEndpoint).archivedLinks(
                session,
                params['offset'],
                params['limit'],
              ),
        ),
        'archivedPage': _is.MethodConnector(
          name: 'archivedPage',
          params: {
            'cursor': _is.ParameterDescription(
              name: 'cursor',
              type: _is.getType<String?>(),
              nullable: true,
            ),
            'limit': _is.ParameterDescription(
              name: 'limit',
              type: _is.getType<int>(),
              nullable: false,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _izzfgwyn.AccountEndpoint).archivedPage(
                session,
                params['cursor'],
                params['limit'],
              ),
        ),
        'findLinks': _is.MethodConnector(
          name: 'findLinks',
          params: {
            'query': _is.ParameterDescription(
              name: 'query',
              type: _is.getType<_ir825n2k.LinkQuery>(),
              nullable: false,
            ),
            'limit': _is.ParameterDescription(
              name: 'limit',
              type: _is.getType<int>(),
              nullable: false,
            ),
            'cursor': _is.ParameterDescription(
              name: 'cursor',
              type: _is.getType<String?>(),
              nullable: true,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _izzfgwyn.AccountEndpoint).findLinks(
                session,
                params['query'],
                params['limit'],
                cursor: params['cursor'],
              ),
        ),
        'deleteArchivedLinks': _is.MethodConnector(
          name: 'deleteArchivedLinks',
          params: {
            'normalizedUrls': _is.ParameterDescription(
              name: 'normalizedUrls',
              type: _is.getType<List<String>>(),
              nullable: false,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _izzfgwyn.AccountEndpoint)
                  .deleteArchivedLinks(session, params['normalizedUrls']),
        ),
        'listSessions': _is.MethodConnector(
          name: 'listSessions',
          params: {
            'limit': _is.ParameterDescription(
              name: 'limit',
              type: _is.getType<int>(),
              nullable: false,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _izzfgwyn.AccountEndpoint).listSessions(
                session,
                params['limit'],
              ),
        ),
        'renameSession': _is.MethodConnector(
          name: 'renameSession',
          params: {
            'tag': _is.ParameterDescription(
              name: 'tag',
              type: _is.getType<String>(),
              nullable: false,
            ),
            'name': _is.ParameterDescription(
              name: 'name',
              type: _is.getType<String>(),
              nullable: false,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _izzfgwyn.AccountEndpoint).renameSession(
                session,
                params['tag'],
                params['name'],
              ),
        ),
        'removeSession': _is.MethodConnector(
          name: 'removeSession',
          params: {
            'tag': _is.ParameterDescription(
              name: 'tag',
              type: _is.getType<String>(),
              nullable: false,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _izzfgwyn.AccountEndpoint).removeSession(
                session,
                params['tag'],
              ),
        ),
        'listClients': _is.MethodConnector(
          name: 'listClients',
          params: {},
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _izzfgwyn.AccountEndpoint).listClients(
                session,
              ),
        ),
        'listBackupReports': _is.MethodConnector(
          name: 'listBackupReports',
          params: {},
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _izzfgwyn.AccountEndpoint)
                  .listBackupReports(session),
        ),
        'createClient': _is.MethodConnector(
          name: 'createClient',
          params: {
            'label': _is.ParameterDescription(
              name: 'label',
              type: _is.getType<String>(),
              nullable: false,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _izzfgwyn.AccountEndpoint).createClient(
                session,
                params['label'],
              ),
        ),
        'rotateToken': _is.MethodConnector(
          name: 'rotateToken',
          params: {
            'clientId': _is.ParameterDescription(
              name: 'clientId',
              type: _is.getType<_is.UuidValue>(),
              nullable: false,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _izzfgwyn.AccountEndpoint).rotateToken(
                session,
                params['clientId'],
              ),
        ),
        'revokeClient': _is.MethodConnector(
          name: 'revokeClient',
          params: {
            'clientId': _is.ParameterDescription(
              name: 'clientId',
              type: _is.getType<_is.UuidValue>(),
              nullable: false,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _izzfgwyn.AccountEndpoint).revokeClient(
                session,
                params['clientId'],
              ),
        ),
        'startExport': _is.MethodConnector(
          name: 'startExport',
          params: {},
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _izzfgwyn.AccountEndpoint).startExport(
                session,
              ),
        ),
        'exportStatus': _is.MethodConnector(
          name: 'exportStatus',
          params: {},
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _izzfgwyn.AccountEndpoint).exportStatus(
                session,
              ),
        ),
        'signOut': _is.MethodConnector(
          name: 'signOut',
          params: {},
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _izzfgwyn.AccountEndpoint).signOut(
                session,
              ),
        ),
        'deleteAccount': _is.MethodConnector(
          name: 'deleteAccount',
          params: {
            'confirmation': _is.ParameterDescription(
              name: 'confirmation',
              type: _is.getType<String>(),
              nullable: false,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _izzfgwyn.AccountEndpoint).deleteAccount(
                session,
                params['confirmation'],
              ),
        ),
      },
    );
    connectors['device'] = _is.EndpointConnector(
      name: 'device',
      endpoint: endpoints['device']!,
      methodConnectors: {
        'start': _is.MethodConnector(
          name: 'start',
          params: {
            'token': _is.ParameterDescription(
              name: 'token',
              type: _is.getType<String>(),
              nullable: false,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['device'] as _ir51a7e0.DeviceEndpoint).start(
                session,
                params['token'],
              ),
        ),
        'refresh': _is.MethodConnector(
          name: 'refresh',
          params: {
            'token': _is.ParameterDescription(
              name: 'token',
              type: _is.getType<String>(),
              nullable: false,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['device'] as _ir51a7e0.DeviceEndpoint).refresh(
                session,
                params['token'],
              ),
        ),
      },
    );
    connectors['article'] = _is.EndpointConnector(
      name: 'article',
      endpoint: endpoints['article']!,
      methodConnectors: {
        'read': _is.MethodConnector(
          name: 'read',
          params: {
            'normalizedUrl': _is.ParameterDescription(
              name: 'normalizedUrl',
              type: _is.getType<String>(),
              nullable: false,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['article'] as _i1lizuos.ArticleEndpoint).read(
                session,
                params['normalizedUrl'],
              ),
        ),
        'readMany': _is.MethodConnector(
          name: 'readMany',
          params: {
            'normalizedUrls': _is.ParameterDescription(
              name: 'normalizedUrls',
              type: _is.getType<List<String>>(),
              nullable: false,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['article'] as _i1lizuos.ArticleEndpoint).readMany(
                session,
                params['normalizedUrls'],
              ),
        ),
        'digests': _is.MethodConnector(
          name: 'digests',
          params: {
            'after': _is.ParameterDescription(
              name: 'after',
              type: _is.getType<String>(),
              nullable: false,
            ),
            'limit': _is.ParameterDescription(
              name: 'limit',
              type: _is.getType<int>(),
              nullable: false,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['article'] as _i1lizuos.ArticleEndpoint).digests(
                session,
                params['after'],
                params['limit'],
              ),
        ),
        'put': _is.MethodConnector(
          name: 'put',
          params: {
            'updates': _is.ParameterDescription(
              name: 'updates',
              type: _is.getType<List<_ijsvi1da.ArticleUpdate>>(),
              nullable: false,
            ),
            'onlyIfMissing': _is.ParameterDescription(
              name: 'onlyIfMissing',
              type: _is.getType<bool>(),
              nullable: false,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['article'] as _i1lizuos.ArticleEndpoint).put(
                session,
                params['updates'],
                params['onlyIfMissing'],
              ),
        ),
      },
    );
    connectors['backup'] = _is.EndpointConnector(
      name: 'backup',
      endpoint: endpoints['backup']!,
      methodConnectors: {
        'report': _is.MethodConnector(
          name: 'report',
          params: {
            'report': _is.ParameterDescription(
              name: 'report',
              type: _is.getType<_ilpsiu64.BackupReportData>(),
              nullable: false,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['backup'] as _i96fuewi.BackupEndpoint).report(
                session,
                params['report'],
              ),
        ),
      },
    );
    connectors['link'] = _is.EndpointConnector(
      name: 'link',
      endpoint: endpoints['link']!,
      methodConnectors: {
        'save': _is.MethodConnector(
          name: 'save',
          params: {
            'links': _is.ParameterDescription(
              name: 'links',
              type: _is.getType<List<_ikshofeo.LinkData>>(),
              nullable: false,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['link'] as _iu7d81qv.LinkEndpoint).save(
                session,
                params['links'],
              ),
        ),
        'putAttributes': _is.MethodConnector(
          name: 'putAttributes',
          params: {
            'updates': _is.ParameterDescription(
              name: 'updates',
              type: _is.getType<List<_ixnofejf.AttributesUpdate>>(),
              nullable: false,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['link'] as _iu7d81qv.LinkEndpoint).putAttributes(
                session,
                params['updates'],
              ),
        ),
        'list': _is.MethodConnector(
          name: 'list',
          params: {
            'cursor': _is.ParameterDescription(
              name: 'cursor',
              type: _is.getType<String?>(),
              nullable: true,
            ),
            'limit': _is.ParameterDescription(
              name: 'limit',
              type: _is.getType<int>(),
              nullable: false,
            ),
            'build': _is.ParameterDescription(
              name: 'build',
              type: _is.getType<String?>(),
              nullable: true,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['link'] as _iu7d81qv.LinkEndpoint).list(
                session,
                params['cursor'],
                params['limit'],
                build: params['build'],
              ),
        ),
        'recent': _is.MethodConnector(
          name: 'recent',
          params: {
            'limit': _is.ParameterDescription(
              name: 'limit',
              type: _is.getType<int>(),
              nullable: false,
            ),
            'cursor': _is.ParameterDescription(
              name: 'cursor',
              type: _is.getType<String?>(),
              nullable: true,
            ),
            'build': _is.ParameterDescription(
              name: 'build',
              type: _is.getType<String?>(),
              nullable: true,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['link'] as _iu7d81qv.LinkEndpoint).recent(
                session,
                params['limit'],
                cursor: params['cursor'],
                build: params['build'],
              ),
        ),
        'search': _is.MethodConnector(
          name: 'search',
          params: {
            'query': _is.ParameterDescription(
              name: 'query',
              type: _is.getType<String>(),
              nullable: false,
            ),
            'limit': _is.ParameterDescription(
              name: 'limit',
              type: _is.getType<int>(),
              nullable: false,
            ),
            'cursor': _is.ParameterDescription(
              name: 'cursor',
              type: _is.getType<String?>(),
              nullable: true,
            ),
            'build': _is.ParameterDescription(
              name: 'build',
              type: _is.getType<String?>(),
              nullable: true,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['link'] as _iu7d81qv.LinkEndpoint).search(
                session,
                params['query'],
                params['limit'],
                cursor: params['cursor'],
                build: params['build'],
              ),
        ),
        'find': _is.MethodConnector(
          name: 'find',
          params: {
            'query': _is.ParameterDescription(
              name: 'query',
              type: _is.getType<_ir825n2k.LinkQuery>(),
              nullable: false,
            ),
            'limit': _is.ParameterDescription(
              name: 'limit',
              type: _is.getType<int>(),
              nullable: false,
            ),
            'cursor': _is.ParameterDescription(
              name: 'cursor',
              type: _is.getType<String?>(),
              nullable: true,
            ),
            'build': _is.ParameterDescription(
              name: 'build',
              type: _is.getType<String?>(),
              nullable: true,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['link'] as _iu7d81qv.LinkEndpoint).find(
                session,
                params['query'],
                params['limit'],
                cursor: params['cursor'],
                build: params['build'],
              ),
        ),
        'update': _is.MethodConnector(
          name: 'update',
          params: {
            'states': _is.ParameterDescription(
              name: 'states',
              type: _is.getType<List<_ind7eirx.LinkStateData>>(),
              nullable: false,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['link'] as _iu7d81qv.LinkEndpoint).update(
                session,
                params['states'],
              ),
        ),
        'changes': _is.MethodConnector(
          name: 'changes',
          params: {
            'cursor': _is.ParameterDescription(
              name: 'cursor',
              type: _is.getType<String?>(),
              nullable: true,
            ),
            'limit': _is.ParameterDescription(
              name: 'limit',
              type: _is.getType<int>(),
              nullable: false,
            ),
            'build': _is.ParameterDescription(
              name: 'build',
              type: _is.getType<String?>(),
              nullable: true,
            ),
            'omit': _is.ParameterDescription(
              name: 'omit',
              type: _is.getType<List<String>?>(),
              nullable: true,
            ),
          },
          call: (_is.Session session, Map<String, dynamic> params) async =>
              (endpoints['link'] as _iu7d81qv.LinkEndpoint).changes(
                session,
                params['cursor'],
                params['limit'],
                build: params['build'],
                omit: params['omit'],
              ),
        ),
      },
    );
  }
}
