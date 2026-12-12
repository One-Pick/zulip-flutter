import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/exception.dart';
import '../api/route/account.dart';
import '../api/route/allin.dart';
import '../api/route/realm.dart';
import '../generated/l10n/zulip_localizations.dart';
import 'dialog.dart';
import 'input.dart';
import 'store.dart';
import 'theme.dart';

/// Signing in to allin's chat server with an auth-service access token.
///
/// allin's chat server has no password and no web sign-in of its own: the
/// person signs in to auth-service, and the app swaps the access token for the
/// chat API key of one company (or of the person's own realm).  Until the app
/// does the OIDC sign-in itself (D16.2), the token is pasted here, which is
/// enough to try the app against a development stack.
///
/// The strings are not in the ARB files on purpose: this form is a stopgap.
class AllinTokenForm extends StatefulWidget {
  const AllinTokenForm({
    super.key,
    required this.serverSettings,
    required this.setInProgress,
    required this.onSignedIn,
  });

  final GetServerSettingsResult serverSettings;

  /// Called with true while a request is out, and with false after it.
  final void Function(bool inProgress) setInProgress;

  /// Called with what the server gave, to make the account.
  final Future<void> Function({
    required String email,
    required String apiKey,
    required int userId,
  }) onSignedIn;

  @override
  State<AllinTokenForm> createState() => _AllinTokenFormState();
}

class _AllinTokenFormState extends State<AllinTokenForm> {
  final GlobalKey<FormFieldState<String>> _partyKey = GlobalKey();
  final GlobalKey<FormFieldState<String>> _tokenKey = GlobalKey();

  static final _uuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');

  String? _validateParty(String? value) {
    final party = value?.trim() ?? '';
    if (party == kAllinPersonalParty || _uuid.hasMatch(party)) return null;
    return 'A company id (a UUID), or "$kAllinPersonalParty" for your own realm';
  }

  String? _validateToken(String? value) =>
    (value ?? '').trim().isEmpty ? 'Paste the access token' : null;

  /// Whether a request is out: a second submission waits for the first.
  bool _busy = false;

  Future<void> _submit() async {
    if (_busy) return;
    final context = _partyKey.currentContext!;
    final partyValid = _partyKey.currentState!.validate();
    final tokenValid = _tokenKey.currentState!.validate();
    if (!partyValid || !tokenValid) return;
    final party = _partyKey.currentState!.value!.trim();
    final token = _tokenKey.currentState!.value!.trim();

    setState(() => _busy = true);
    widget.setInProgress(true);
    try {
      final FetchApiKeyResult result;
      try {
        final globalStore = GlobalStoreWidget.of(context);
        final connection = globalStore.apiConnection(
          realmUrl: widget.serverSettings.realmUrl,
          zulipFeatureLevel: widget.serverSettings.zulipFeatureLevel);
        try {
          result = await fetchApiKeyWithToken(connection,
            token: token, actingParty: party);
        } finally {
          connection.close();
        }
      } on ApiRequestException catch (e) {
        if (!context.mounted) return;
        final zulipLocalizations = ZulipLocalizations.of(context);
        showErrorDialog(context: context,
          title: zulipLocalizations.errorLoginFailedTitle,
          message: e is ZulipApiException
            ? zulipLocalizations.errorServerMessage(e.message)
            : e.message);
        return;
      }
      if (!context.mounted) return;
      await widget.onSignedIn(
        email: result.email, apiKey: result.apiKey, userId: result.userId);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        widget.setInProgress(false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final designVariables = DesignVariables.of(context);
    InputDecoration decoration(String label, {String? helper}) =>
      baseFilledInputDecoration(designVariables).copyWith(
        label: Text(label), helperText: helper, helperMaxLines: 3);
    return Column(children: [
      TextFormField(
        key: _partyKey,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: TextInputType.text,
        textInputAction: TextInputAction.next,
        validator: _validateParty,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        style: filledInputTextStyle(designVariables),
        decoration: decoration('Company',
          helper: 'The company id, or "$kAllinPersonalParty" for your own realm')),
      const SizedBox(height: 8),
      TextFormField(
        key: _tokenKey,
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
        textInputAction: TextInputAction.go,
        validator: _validateToken,
        onFieldSubmitted: (_) => _submit(),
        style: filledInputTextStyle(designVariables),
        decoration: decoration('Access token',
          helper: 'An allin access token (from auth-service)')),
      const SizedBox(height: 8),
      ElevatedButton(
        onPressed: _busy ? null : _submit,
        child: const Text('Sign in to allin')),
    ]);
  }
}
