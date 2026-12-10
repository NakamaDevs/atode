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

import 'package:serverpod/serverpod.dart' as _i1;

import '../accounts/account_endpoint.dart' as _i2;
import '../accounts/device_endpoint.dart' as _i3;
import '../links/link_endpoint.dart' as _i4;

import 'package:atode_server/src/generated/links/link_data.dart' as _i5;
import 'package:atode_server/src/generated/links/link_state_data.dart' as _i6;

class Endpoints extends _i1.EndpointDispatch {
  @override
  void initializeEndpoints(_i1.Server server) {
    var endpoints = <String, _i1.Endpoint>{
      'account': _i2.AccountEndpoint()..initialize(server, 'account', null),
      'device': _i3.DeviceEndpoint()..initialize(server, 'device', null),
      'link': _i4.LinkEndpoint()..initialize(server, 'link', null),
    };
    connectors['account'] = _i1.EndpointConnector(
      name: 'account',
      endpoint: endpoints['account']!,
      methodConnectors: {
        'me': _i1.MethodConnector(
          name: 'me',
          params: {},
          call: (_i1.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _i2.AccountEndpoint).me(session),
        ),
        'listPasskeys': _i1.MethodConnector(
          name: 'listPasskeys',
          params: {},
          call: (_i1.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _i2.AccountEndpoint).listPasskeys(
                session,
              ),
        ),
        'renamePasskey': _i1.MethodConnector(
          name: 'renamePasskey',
          params: {
            'passkeyId': _i1.ParameterDescription(
              name: 'passkeyId',
              type: _i1.getType<_i1.UuidValue>(),
              nullable: false,
            ),
            'label': _i1.ParameterDescription(
              name: 'label',
              type: _i1.getType<String>(),
              nullable: false,
            ),
          },
          call: (_i1.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _i2.AccountEndpoint).renamePasskey(
                session,
                params['passkeyId'],
                params['label'],
              ),
        ),
        'deletePasskey': _i1.MethodConnector(
          name: 'deletePasskey',
          params: {
            'passkeyId': _i1.ParameterDescription(
              name: 'passkeyId',
              type: _i1.getType<_i1.UuidValue>(),
              nullable: false,
            ),
          },
          call: (_i1.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _i2.AccountEndpoint).deletePasskey(
                session,
                params['passkeyId'],
              ),
        ),
        'newRecoveryCode': _i1.MethodConnector(
          name: 'newRecoveryCode',
          params: {},
          call: (_i1.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _i2.AccountEndpoint).newRecoveryCode(
                session,
              ),
        ),
        'recentLinks': _i1.MethodConnector(
          name: 'recentLinks',
          params: {
            'limit': _i1.ParameterDescription(
              name: 'limit',
              type: _i1.getType<int>(),
              nullable: false,
            ),
          },
          call: (_i1.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _i2.AccountEndpoint).recentLinks(
                session,
                params['limit'],
              ),
        ),
        'listClients': _i1.MethodConnector(
          name: 'listClients',
          params: {},
          call: (_i1.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _i2.AccountEndpoint).listClients(
                session,
              ),
        ),
        'createClient': _i1.MethodConnector(
          name: 'createClient',
          params: {
            'label': _i1.ParameterDescription(
              name: 'label',
              type: _i1.getType<String>(),
              nullable: false,
            ),
          },
          call: (_i1.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _i2.AccountEndpoint).createClient(
                session,
                params['label'],
              ),
        ),
        'rotateToken': _i1.MethodConnector(
          name: 'rotateToken',
          params: {
            'clientId': _i1.ParameterDescription(
              name: 'clientId',
              type: _i1.getType<_i1.UuidValue>(),
              nullable: false,
            ),
          },
          call: (_i1.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _i2.AccountEndpoint).rotateToken(
                session,
                params['clientId'],
              ),
        ),
        'revokeClient': _i1.MethodConnector(
          name: 'revokeClient',
          params: {
            'clientId': _i1.ParameterDescription(
              name: 'clientId',
              type: _i1.getType<_i1.UuidValue>(),
              nullable: false,
            ),
          },
          call: (_i1.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _i2.AccountEndpoint).revokeClient(
                session,
                params['clientId'],
              ),
        ),
        'signOut': _i1.MethodConnector(
          name: 'signOut',
          params: {},
          call: (_i1.Session session, Map<String, dynamic> params) async =>
              (endpoints['account'] as _i2.AccountEndpoint).signOut(session),
        ),
      },
    );
    connectors['device'] = _i1.EndpointConnector(
      name: 'device',
      endpoint: endpoints['device']!,
      methodConnectors: {
        'start': _i1.MethodConnector(
          name: 'start',
          params: {
            'token': _i1.ParameterDescription(
              name: 'token',
              type: _i1.getType<String>(),
              nullable: false,
            ),
          },
          call: (_i1.Session session, Map<String, dynamic> params) async =>
              (endpoints['device'] as _i3.DeviceEndpoint).start(
                session,
                params['token'],
              ),
        ),
        'refresh': _i1.MethodConnector(
          name: 'refresh',
          params: {
            'token': _i1.ParameterDescription(
              name: 'token',
              type: _i1.getType<String>(),
              nullable: false,
            ),
          },
          call: (_i1.Session session, Map<String, dynamic> params) async =>
              (endpoints['device'] as _i3.DeviceEndpoint).refresh(
                session,
                params['token'],
              ),
        ),
      },
    );
    connectors['link'] = _i1.EndpointConnector(
      name: 'link',
      endpoint: endpoints['link']!,
      methodConnectors: {
        'save': _i1.MethodConnector(
          name: 'save',
          params: {
            'links': _i1.ParameterDescription(
              name: 'links',
              type: _i1.getType<List<_i5.LinkData>>(),
              nullable: false,
            ),
          },
          call: (_i1.Session session, Map<String, dynamic> params) async =>
              (endpoints['link'] as _i4.LinkEndpoint).save(
                session,
                params['links'],
              ),
        ),
        'list': _i1.MethodConnector(
          name: 'list',
          params: {
            'cursor': _i1.ParameterDescription(
              name: 'cursor',
              type: _i1.getType<String?>(),
              nullable: true,
            ),
            'limit': _i1.ParameterDescription(
              name: 'limit',
              type: _i1.getType<int>(),
              nullable: false,
            ),
          },
          call: (_i1.Session session, Map<String, dynamic> params) async =>
              (endpoints['link'] as _i4.LinkEndpoint).list(
                session,
                params['cursor'],
                params['limit'],
              ),
        ),
        'update': _i1.MethodConnector(
          name: 'update',
          params: {
            'states': _i1.ParameterDescription(
              name: 'states',
              type: _i1.getType<List<_i6.LinkStateData>>(),
              nullable: false,
            ),
          },
          call: (_i1.Session session, Map<String, dynamic> params) async =>
              (endpoints['link'] as _i4.LinkEndpoint).update(
                session,
                params['states'],
              ),
        ),
        'changes': _i1.MethodConnector(
          name: 'changes',
          params: {
            'cursor': _i1.ParameterDescription(
              name: 'cursor',
              type: _i1.getType<String?>(),
              nullable: true,
            ),
            'limit': _i1.ParameterDescription(
              name: 'limit',
              type: _i1.getType<int>(),
              nullable: false,
            ),
          },
          call: (_i1.Session session, Map<String, dynamic> params) async =>
              (endpoints['link'] as _i4.LinkEndpoint).changes(
                session,
                params['cursor'],
                params['limit'],
              ),
        ),
      },
    );
  }
}
