// Contract test H5: the answers that chat-service gave to the conformance
// scenario, fed to the app's own API bindings and models.
//
// The recording is made by `make chat-record` in the allin repository and
// copied here as `recordings/chat_service.json`.  A call whose answer the
// app's models cannot parse fails this test, so a server change that would
// break the app is caught before it ships.

import 'dart:convert';
import 'dart:io';

import 'package:checks/checks.dart';
import 'package:test/scaffolding.dart';
import 'package:zulip/basic.dart';
import 'package:zulip/api/exception.dart';
import 'package:zulip/api/model/events.dart';
import 'package:zulip/api/model/model.dart';
import 'package:zulip/api/model/narrow.dart';
import 'package:zulip/api/model/initial_snapshot.dart';
import 'package:zulip/api/route/channels.dart';
import 'package:zulip/api/route/events.dart';
import 'package:zulip/api/route/messages.dart';
import 'package:zulip/api/route/realm.dart';
import 'package:zulip/api/route/typing.dart';
import 'package:zulip/api/route/users.dart';
import 'package:zulip/model/store.dart';

import '../api/fake_api.dart';
import '../example_data.dart' as eg;
import '../model/binding.dart';

typedef Recorded = Map<String, dynamic>;

/// What the app does with the answer to one recorded call.
typedef Use = Future<Object?> Function(FakeApiConnection connection, Recorded call);

const _anyTopic = TopicName('checks');

final Map<String, Use> _uses = {
  'server settings': (c, _) => getServerSettings(c),
  'make a channel': (c, _) =>
    subscribeToChannel(c, subscriptions: ['conformance']),
  'send to a channel': (c, _) => sendMessage(c,
    destination: const StreamDestination(1, _anyTopic), content: 'hello'),
  'send a direct message': (c, _) => sendMessage(c,
    destination: const DmDestination(userIds: [1]), content: 'a note'),
  'send after registering': (c, _) => sendMessage(c,
    destination: const StreamDestination(1, _anyTopic), content: 'hello'),
  'read the channel': (c, _) => getMessages(c,
    narrow: [ApiNarrowDm([1])], anchor: AnchorCode.newest,
    numBefore: 10, numAfter: 0, allowEmptyTopicName: true),
  'read direct messages': (c, _) => getMessages(c,
    narrow: [ApiNarrowDm([1])], anchor: AnchorCode.newest,
    numBefore: 10, numAfter: 0, allowEmptyTopicName: true),
  'one message': (c, _) => getMessage(c,
    messageId: 1, allowEmptyTopicName: true),
  'star it': (c, _) => updateMessageFlags(c, messages: [1],
    op: UpdateMessageFlagsOp.add, flag: MessageFlag.starred),
  'topics': (c, _) => getChannelTopics(c,
    channelId: 1, allowEmptyTopicName: true),
  'register as the mobile app does': (c, _) => registerQueue(c),
  'events for the mobile app': (c, _) =>
    getEvents(c, queueId: 'q', lastEventId: -1, dontBlock: true),
  'react': (c, _) => addReaction(c, messageId: 1,
    reactionType: ReactionType.unicodeEmoji,
    emojiCode: '1f642', emojiName: 'smile'),
  'edit it': (c, _) => updateMessage(c, messageId: 1, content: 'edited'),
  'delete it': (c, _) => deleteMessage(c, messageId: 1),
  'take the reaction back': (c, _) => removeReaction(c, messageId: 1,
    reactionType: ReactionType.unicodeEmoji,
    emojiCode: '1f642', emojiName: 'smile'),
  'typing': (c, _) => setTypingStatus(c, op: TypingOp.start,
    destination: const DmDestination(userIds: [1])),
  'presence': (c, _) => updatePresence(c, status: PresenceStatus.active),
  'status': (c, _) => updateStatus(c, change: const UserStatusChange(
    text: OptionSome('validating'), emoji: OptionNone())),
  'leave the channel': (c, _) =>
    unsubscribeFromChannel(c, subscriptions: ['conformance']),
};

/// Calls of the scenario that the app never makes.  Listed so that a new
/// call in the recording is a decision, not an oversight.
const _notUsedByTheApp = {
  'own profile', 'all users', 'one user', 'channels', 'channel id',
  'subscriptions', 'its history', 'mark a topic read', 'mark a channel read',
  'mark all read', 'events', 'delete the queue',
  'register',  // with a list of event types, which the app never sends
  'delete the mobile app\'s queue',
  // Administering bots is for the web app; the mobile app has no screen for it.
  'make a bot', 'bots I own', 'a bot\'s key', 'a new key for the bot',
  'stop the bot', 'start the bot again',
};

void main() {
  TestZulipBinding.ensureInitialized();
  tearDown(testBinding.reset);

  final file = File('test/contract/recordings/chat_service.json');
  final recording = jsonDecode(file.readAsStringSync()) as Recorded;
  final level = recording['zulip_feature_level'] as int;
  final calls = (recording['calls'] as List).cast<Recorded>();

  test('the recording is not empty and names a feature level', () {
    check(calls).length.isGreaterThan(20);
    check(level).isGreaterThan(0);
  });

  for (final call in calls) {
    final name = call['name'] as String;
    if (_notUsedByTheApp.contains(name)) continue;
    if (name == "an error has Zulip's shape") continue;
    test('the app reads the answer to "$name"', () async {
      final use = _uses[name];
      check(use, because: 'the recording has a call the contract test does '
        'not know: add it to _uses or _notUsedByTheApp').isNotNull();
      await FakeApiConnection.with_(zulipFeatureLevel: level, (connection) async {
        connection.prepare(
          httpStatus: call['status'] as int,
          json: call['body'] as Map<String, dynamic>);
        await use!(connection, call);
      });
    });
  }

  test("an error has the shape the app turns into ZulipApiException", () async {
    final call = calls.firstWhere((c) => c['name'] == "an error has Zulip's shape");
    await FakeApiConnection.with_(zulipFeatureLevel: level, (connection) async {
      connection.prepare(
        httpStatus: call['status'] as int,
        json: call['body'] as Map<String, dynamic>);
      await check(getChannelTopics(connection,
        channelId: 1, allowEmptyTopicName: true))
        .throws<ZulipApiException>();
    });
  });

  test('the app builds its store from the registration and takes the events '
      'that followed', () async {
    Recorded callNamed(String name) => calls.firstWhere((c) => c['name'] == name);
    final body = callNamed('register as the mobile app does')['body']
      as Map<String, dynamic>;
    // The app learns who it is from the sign-in, not from the registration.
    final selfUserId = (callNamed('own profile')['body'] as Map)['user_id'] as int;
    final snapshot = InitialSnapshot.fromJson(body);
    final events = GetEventsResult.fromJson(
      callNamed('events for the mobile app')['body'] as Map<String, dynamic>);
    check(events.events).isNotEmpty();

    final self = snapshot.realmUsers
      .firstWhere((user) => user.userId == selfUserId);
    final account = eg.account(user: self, zulipFeatureLevel: level,
      zulipVersion: snapshot.zulipVersion,
      zulipMergeBase: snapshot.zulipMergeBase,
      realmName: snapshot.realmName, realmIcon: snapshot.realmIconUrl);
    final globalStore = eg.globalStore(accounts: [account]);
    final store = PerAccountStore.fromInitialSnapshot(
      globalStore: globalStore, accountId: account.id,
      initialSnapshot: snapshot);
    for (final event in events.events) {
      await store.handleEvent(event);
    }
    check(store.selfUserId).equals(selfUserId);
    if (level >= 334) {
      check(snapshot.realmEmptyTopicDisplayName).isNotNull();
    }
    check(store.processTopicLikeServer(_anyTopic)).equals(_anyTopic);
    store.dispose();
  });
}
