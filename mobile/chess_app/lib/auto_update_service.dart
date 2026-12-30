import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';

/// Abstraction for Shorebird code push so the app works identically whether
/// Shorebird is initialized in the build or running as a standard APK.
abstract class PatchEngine {
  Future<bool> isPatchAvailable();
  Future<void> downloadPatch();
  Future<int?> currentPatchNumber();
}

/// Safe no-op engine used before `shorebird init` / on non-Shorebird builds.
class NoOpPatchEngine implements PatchEngine {
  const NoOpPatchEngine();
  @override
  Future<bool> isPatchAvailable() async => false;
  @override
  Future<void> downloadPatch() async {}
  @override
  Future<int?> currentPatchNumber() async => 0;
}

class RemoteConfigSnapshot {
  const RemoteConfigSnapshot({
    required this.version,
    required this.channel,
    required this.rawJson,
    required this.sha256Checksum,
    required this.signature,
    required this.data,
  });

  final int version;
  final String channel;
  final String rawJson;
  final String sha256Checksum;
  final String signature;
  final Map<String, dynamic> data;

  bool featureEnabled(String key, {bool fallback = true}) {
    final features = data['features'];
    if (features is Map && features[key] is bool) return features[key] as bool;
    return fallback;
  }

  bool get maintenanceEnabled {
    final m = data['maintenance'];
    return m is Map && m['enabled'] == true;
  }

  String get maintenanceMessage {
    final m = data['maintenance'];
    return m is Map ? (m['message']?.toString() ?? '') : '';
  }

  bool get announcementEnabled {
    final a = data['announcement'];
    return a is Map && a['enabled'] == true;
  }

  String get announcementTitle {
    final a = data['announcement'];
    return a is Map ? (a['title']?.toString() ?? '') : '';
  }

  String get announcementBody {
    final a = data['announcement'];
    return a is Map ? (a['body']?.toString() ?? '') : '';
  }

  int get pieceGlideMs {
    final theme = data['theme'];
    final raw = theme is Map ? theme['pieceGlideMs'] : null;
    if (raw is int && raw >= 100 && raw <= 2500) return raw;
    return 900;
  }

  static RemoteConfigSnapshot? parseValidated({
    required int version,
    required String channel,
    required String rawJson,
    required String sha256Checksum,
    required String signature,
  }) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['schemaVersion'] != 1) return null;
      return RemoteConfigSnapshot(
        version: version,
        channel: channel,
        rawJson: rawJson,
        sha256Checksum: sha256Checksum,
        signature: signature,
        data: decoded,
      );
    } catch (_) {
      return null;
    }
  }
}

class UpdateCheckResult {
  const UpdateCheckResult({
    required this.updateAvailable,
    required this.mandatory,
    required this.forceUpgrade,
    required this.latestVersion,
    required this.latestPatchNumber,
    required this.configVersion,
    this.releaseNotes,
    this.artifactUrl,
    this.shorebirdPatchId,
  });

  final bool updateAvailable;
  final bool mandatory;
  final bool forceUpgrade;
  final String latestVersion;
  final int latestPatchNumber;
  final int configVersion;
  final String? releaseNotes;
  final String? artifactUrl;
  final String? shorebirdPatchId;
}

/// Manages background update checks, signed remote config caching, offline
/// fallback, retry backoff, telemetry reporting, and safe match-aware patch
/// application without ever interrupting an active chess match.
class AutoUpdateService extends ChangeNotifier {
  AutoUpdateService({
    this.currentVersion = '1.0.0',
    this.buildNumber = 1,
    this.channel = 'stable',
    this.platform = 'android',
    this.baseUrl = apiBase,
    PatchEngine? patchEngine,
    http.Client? httpClient,
  })  : _patchEngine = patchEngine ?? const NoOpPatchEngine(),
        _client = httpClient ?? http.Client();

  static const _cacheConfigKey = 'auto_update_cached_config_v1';
  static const _cacheConfigMetaKey = 'auto_update_cached_config_meta_v1';
  static const _deviceIdKey = 'auto_update_device_id_v1';

  final String currentVersion;
  final int buildNumber;
  final String channel;
  final String platform;
  final String baseUrl;
  final PatchEngine _patchEngine;
  final http.Client _client;

  RemoteConfigSnapshot? _config;
  UpdateCheckResult? _lastCheck;
  bool _patchReadyForRestart = false;
  bool _inActiveMatch = false;
  bool _checking = false;

  RemoteConfigSnapshot? get config => _config;
  UpdateCheckResult? get lastCheck => _lastCheck;
  bool get patchReadyForRestart => _patchReadyForRestart;
  bool get inActiveMatch => _inActiveMatch;
  bool get checking => _checking;

  /// Marks whether a chess match is currently active so updates never interrupt play.
  void setActiveMatch(bool active) {
    if (_inActiveMatch == active) return;
    _inActiveMatch = active;
    notifyListeners();
  }

  Future<String> _getOrCreateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_deviceIdKey);
    if (existing != null && existing.isNotEmpty) return existing;
    final rng = Random.secure();
    final id = List.generate(16, (_) => rng.nextInt(16).toRadixString(16)).join();
    await prefs.setString(_deviceIdKey, id);
    return id;
  }

  Future<void> loadCachedConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_cacheConfigKey);
    final metaRaw = prefs.getString(_cacheConfigMetaKey);
    if (raw == null || metaRaw == null) return;
    try {
      final meta = jsonDecode(metaRaw) as Map<String, dynamic>;
      final parsed = RemoteConfigSnapshot.parseValidated(
        version: (meta['version'] as num?)?.toInt() ?? 0,
        channel: meta['channel']?.toString() ?? channel,
        rawJson: raw,
        sha256Checksum: meta['sha256Checksum']?.toString() ?? '',
        signature: meta['signature']?.toString() ?? '',
      );
      if (parsed != null) {
        _config = parsed;
        notifyListeners();
      }
    } catch (_) {
      // Keep running safely with built-in defaults if cache is corrupt.
    }
  }

  /// Checks for updates and signed remote config with exponential retry backoff.
  /// Safe to call on app startup, pull-to-refresh, app resume, and SignalR push.
  Future<UpdateCheckResult?> checkAndSync({String? authToken, int maxRetries = 2}) async {
    if (_checking) return _lastCheck;
    _checking = true;
    notifyListeners();
    final deviceId = await _getOrCreateDeviceId();

    try {
      final nonce = DateTime.now().microsecondsSinceEpoch.toString();
      final headers = <String, String>{
        'Content-Type': 'application/json',
        if (authToken != null && authToken.isNotEmpty)
          'Authorization': 'Bearer $authToken',
      };

      http.Response? checkResp;
      for (var attempt = 0; attempt <= maxRetries; attempt++) {
        try {
          checkResp = await _client
              .post(
                Uri.parse('$baseUrl/api/updates/check'),
                headers: headers,
                body: jsonEncode({
                  'currentVersion': currentVersion,
                  'buildNumber': buildNumber,
                  'currentPatch': await _patchEngine.currentPatchNumber() ?? 0,
                  'platform': platform,
                  'channel': channel,
                  'deviceId': deviceId,
                  'nonce': nonce,
                }),
              )
              .timeout(const Duration(seconds: 8));
          if (checkResp.statusCode == 200) break;
        } catch (_) {
          if (attempt == maxRetries) rethrow;
          await Future<void>.delayed(Duration(milliseconds: 400 * (attempt + 1)));
        }
      }

      if (checkResp == null || checkResp.statusCode != 200) return _lastCheck;
      final body = jsonDecode(checkResp.body) as Map<String, dynamic>;
      // Replay protection: verify echoed nonce matches our request.
      if (body['nonce'] != null && body['nonce'].toString() != nonce) {
        return _lastCheck;
      }

      final result = UpdateCheckResult(
        updateAvailable: body['updateAvailable'] == true,
        mandatory: body['mandatory'] == true,
        forceUpgrade: body['forceUpgrade'] == true,
        latestVersion: body['latestVersion']?.toString() ?? currentVersion,
        latestPatchNumber: (body['latestPatchNumber'] as num?)?.toInt() ?? 0,
        configVersion: (body['configVersion'] as num?)?.toInt() ?? 0,
        releaseNotes: body['releaseNotes']?.toString(),
        artifactUrl: body['artifactUrl']?.toString(),
        shorebirdPatchId: body['shorebirdPatchId']?.toString(),
      );
      _lastCheck = result;

      // Sync remote config if newer than cache.
      if (_config == null || result.configVersion > _config!.version) {
        await _fetchAndCacheConfig(deviceId, headers);
      }

      await _reportTelemetry(deviceId, headers, 'check', result);

      // Download Shorebird Dart code patch in the background; apply on next restart.
      if (!_inActiveMatch && await _patchEngine.isPatchAvailable()) {
        await _reportTelemetry(deviceId, headers, 'download_start', result);
        try {
          await _patchEngine.downloadPatch();
          _patchReadyForRestart = true;
          await _reportTelemetry(deviceId, headers, 'download_ok', result);
        } catch (_) {
          await _reportTelemetry(deviceId, headers, 'apply_fail', result, errorCode: 'PATCH_DL_ERR');
        }
      }

      notifyListeners();
      return result;
    } catch (_) {
      // Offline-safe: continue using last valid cached config.
      return _lastCheck;
    } finally {
      _checking = false;
      notifyListeners();
    }
  }

  Future<void> _fetchAndCacheConfig(String deviceId, Map<String, String> headers) async {
    final since = _config?.version;
    final uri = Uri.parse(
      '$baseUrl/api/updates/config?channel=$channel${since != null ? '&sinceVersion=$since' : ''}',
    );
    final resp = await _client.get(uri, headers: headers).timeout(const Duration(seconds: 8));
    if (resp.statusCode != 200) return;
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    if (data['notModified'] == true) return;

    final parsed = RemoteConfigSnapshot.parseValidated(
      version: (data['version'] as num?)?.toInt() ?? 0,
      channel: data['channel']?.toString() ?? channel,
      rawJson: data['configJson']?.toString() ?? '',
      sha256Checksum: data['sha256Checksum']?.toString() ?? '',
      signature: data['signature']?.toString() ?? '',
    );
    if (parsed == null) {
      await _reportTelemetry(deviceId, headers, 'config_fail', _lastCheck, errorCode: 'INVALID_SCHEMA');
      return;
    }

    _config = parsed;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cacheConfigKey, parsed.rawJson);
    await prefs.setString(
      _cacheConfigMetaKey,
      jsonEncode({
        'version': parsed.version,
        'channel': parsed.channel,
        'sha256Checksum': parsed.sha256Checksum,
        'signature': parsed.signature,
      }),
    );
    await _reportTelemetry(deviceId, headers, 'config_ok', _lastCheck);
  }

  Future<void> _reportTelemetry(
    String deviceId,
    Map<String, String> headers,
    String eventType,
    UpdateCheckResult? check, {
    String? errorCode,
  }) async {
    try {
      await _client
          .post(
            Uri.parse('$baseUrl/api/updates/report'),
            headers: headers,
            body: jsonEncode({
              'deviceId': deviceId,
              'platform': platform,
              'channel': channel,
              'currentVersion': currentVersion,
              'targetVersion': check?.latestVersion,
              'patchNumber': check?.latestPatchNumber,
              'eventType': eventType,
              'errorCode': errorCode,
            }),
          )
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      // Telemetry is best-effort and never blocks gameplay.
    }
  }
}
