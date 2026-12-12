import 'package:checks/checks.dart';
import 'package:http/http.dart' as http;
import 'package:test/scaffolding.dart';
import 'package:zulip/api/exception.dart';
import 'package:zulip/api/route/allin.dart';

import '../../stdlib_checks.dart';
import '../fake_api.dart';

void main() {
  const company = '0b0e5b3a-6d2f-4b0e-9d58-0a6b4e5e0c11';

  group('fetchApiKeyWithToken', () {
    test('sends the token in the body and names the party in a header', () {
      return FakeApiConnection.with_((connection) async {
        connection.prepare(json: {
          'result': 'success', 'msg': '',
          'api_key': 'key', 'email': 'ann@example.com', 'user_id': 12});
        final result = await fetchApiKeyWithToken(connection,
          token: 'the-token', actingParty: company);
        check(result.apiKey).equals('key');
        check(result.email).equals('ann@example.com');
        check(result.userId).equals(12);
        final request = connection.lastRequest as http.Request;
        check(request)
          ..method.equals('POST')
          ..url.path.equals('/api/v1/jwt/fetch_api_key')
          ..bodyFields.deepEquals({'token': 'the-token'});
        check(request.headers['X-Acting-Party']).equals(company);
        // There is no key yet, so there is nothing to authorize with.
        check(request.headers.containsKey('Authorization')).isFalse();
      });
    });

    test('a refusal is an API exception', () {
      return FakeApiConnection.with_((connection) async {
        connection.prepare(httpStatus: 401, json: {
          'result': 'error', 'msg': 'Your username or password is incorrect',
          'code': 'AUTHENTICATION_FAILED'});
        await check(fetchApiKeyWithToken(connection,
          token: 't', actingParty: kAllinPersonalParty))
          .throws<ZulipApiException>();
      });
    });
  });
}
