import 'dart:convert';

import 'package:chess_app/auto_update_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakePatchEngine implements PatchEngine {
  bool available = true;
  bool downloaded = false;

  @override
  Future<int?> currentPatchNumber() async => 0;

  @override
  Future<bool> isPatchAvailable() async => available;

  @override
  Future<void> downloadPatch() async {
    downloaded = true;
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('AutoUpdateService caches valid remote config and respects active match guard', () async {
    final patchEngine = _FakePatchEngine();
    final mockClient = MockClient((req) async {
      if (req.url.path.endsWith('/api/updates/check')) {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'updateAvailable': true,
            'mandatory': false,
            'forceUpgrade': false,
            'latestVersion': '1.0.1',
            'latestPatchNumber': 1,
            'configVersion': 2,
            'nonce': body['nonce'],
            'releaseNotes': 'Patch 1',
          }),
          200,
        );
      }
      if (req.url.path.endsWith('/api/updates/config')) {
        return http.Response(
          jsonEncode({
            'version': 2,
            'channel': 'stable',
            'configJson': jsonEncode({
              'schemaVersion': 1,
              'maintenance': {'enabled': false, 'message': ''},
              'announcement': {'enabled': true, 'title': 'Hi', 'body': 'Welcome'},
              'features': {'stockfishCoach': false},
              'theme': {'pieceGlideMs': 900},
            }),
            'sha256Checksum': 'a' * 64,
            'signature': 'b' * 64,
            'notModified': false,
          }),
          200,
        );
      }
      return http.Response(jsonEncode({'recorded': true}), 200);
    });

    final service = AutoUpdateService(
      baseUrl: 'https://example.test',
      patchEngine: patchEngine,
      httpClient: mockClient,
    );

    // While in an active match, patch download must be deferred.
    service.setActiveMatch(true);
    final first = await service.checkAndSync();
    expect(first?.updateAvailable, isTrue);
    expect(patchEngine.downloaded, isFalse);
    expect(service.patchReadyForRestart, isFalse);
    expect(service.config?.version, 2);
    expect(service.config?.featureEnabled('stockfishCoach'), isFalse);
    expect(service.config?.announcementTitle, 'Hi');

    // Outside active match, background patch download runs and queues for next restart.
    service.setActiveMatch(false);
    await service.checkAndSync();
    expect(patchEngine.downloaded, isTrue);
    expect(service.patchReadyForRestart, isTrue);

    // Offline startup restores cached config cleanly.
    final offlineService = AutoUpdateService(
      baseUrl: 'https://offline.test',
      httpClient: MockClient((_) async => throw Exception('offline')),
    );
    await offlineService.loadCachedConfig();
    expect(offlineService.config?.version, 2);
    expect(offlineService.config?.announcementBody, 'Welcome');
  });

  test('RemoteConfigSnapshot rejects invalid schemaVersion', () {
    final invalid = RemoteConfigSnapshot.parseValidated(
      version: 1,
      channel: 'stable',
      rawJson: '{"schemaVersion":99}',
      sha256Checksum: '',
      signature: '',
    );
    expect(invalid, isNull);
  });
}
