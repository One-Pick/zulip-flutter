import 'package:http/http.dart' as http;

import '../core.dart';
import 'account.dart';

/// The name `chat-service` gives its one external authentication method in
/// `server_settings`; the login page shows the token form for it instead of a
/// web-auth button.
const String kAllinAuthMethod = 'allin';

/// The value of `X-Acting-Party` for a person's own (personal) realm.
const String kAllinPersonalParty = 'self';

/// `POST /api/v1/jwt/fetch_api_key` of allin's chat server.
///
/// Swaps an auth-service access token for the chat API key of a company's
/// realm ([actingParty] is the company's id), or of the person's own realm
/// ([actingParty] is [kAllinPersonalParty]).
///
/// The token is a secret: it is sent in the body, and never logged.
Future<FetchApiKeyResult> fetchApiKeyWithToken(ApiConnection connection, {
  required String token,
  required String actingParty,
}) {
  final url = connection.realmUrl.replace(path: '/api/v1/jwt/fetch_api_key');
  final request = http.Request('POST', url)
    ..headers['X-Acting-Party'] = actingParty
    ..bodyFields = {'token': token};
  return connection.send('fetchApiKeyWithToken', _parse, request,
    useAuth: false);
}

FetchApiKeyResult _parse(Map<String, dynamic> json) => FetchApiKeyResult(
  apiKey: json['api_key'] as String,
  email: json['email'] as String,
  userId: (json['user_id'] as num).toInt(),
);
