# What this fork changes

This is allin's fork of `zulip-flutter`. New code goes in new files; every change inside upstream's own files is
listed here, with the reason. Upstream is `upstream/main`; merge it monthly and run the tests (`flutter test`).

## Changes inside upstream files

| File | Change | Why |
| --- | --- | --- |
| `lib/widgets/login.dart` | When `server_settings` lists an external method named `allin`, the login page shows `AllinTokenForm` instead of a web-auth button for it | allin's chat server has no web sign-in and no passwords (D15 C0.3); the token form is the stopgap until the OIDC sign-in of D16.2 |

## New files

| File | What |
| --- | --- |
| `lib/api/route/allin.dart` | `fetchApiKeyWithToken`: `POST /api/v1/jwt/fetch_api_key` with an auth-service access token and `X-Acting-Party` |
| `lib/widgets/allin_login.dart` | `AllinTokenForm`: company id (or `self`) and access token |
| `test/api/route/allin_test.dart`, `test/widgets/login_test.dart` (group "allin token sign-in") | tests of the above |
| `test/contract/` | the app's own parsers against answers recorded from `chat-service` (H5); re-record with `make chat-record` in `allin` |

## Trying the app against a development stack

1. In `allin`: `make dev-up-all`, so that `chat.localhost` answers. Sign in to auth-service as a person who may use
   chat in a company and take an access token (the one `tools/chat-conformance/demo.sh` takes as `TOKEN`).
2. Run the app (`flutter run`), choose "add an account", enter the chat server's URL.
3. On the login page, enter the company's id (or `self` for the personal realm) and the access token.

An Android emulator reaches the host as `10.0.2.2`; on a phone use the host's address or a tunnel. The dev stack
answers on plain `http`, which the app may refuse on iOS or Android without a cleartext exception: that is untried.
