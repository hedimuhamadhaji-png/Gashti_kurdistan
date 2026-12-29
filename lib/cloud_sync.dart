import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';

/// Online + offline account sync (Supabase, free tier).
///
/// Choice of client: plain Supabase Auth + PostgREST over the `http`
/// package instead of `supabase_flutter`. The app only needs email/
/// password auth and one JSON row per user; the full SDK would add
/// realtime/storage plugins and native surface for nothing. `http`
/// was already a transitive dependency, so this stays light.
///
/// Configuration defaults to the live Kurd Journey Supabase project
/// so the app works out of the box, and can be overridden at build
/// time:
///   `--dart-define=SUPABASE_URL=https://PROJECT.supabase.co`
///   `--dart-define=SUPABASE_ANON_KEY=ANON_KEY`
/// The publishable key below is public by design — it only identifies
/// the project; row-level security in the database is what protects
/// each player's data. The secret/service-role key must NEVER be put
/// in the app. When unconfigured the app behaves exactly as the
/// offline-only build: no network calls, no fake sign-in buttons.
class SupabaseConfig {
  const SupabaseConfig({required this.url, required this.anonKey});

  factory SupabaseConfig.fromEnvironment() => const SupabaseConfig(
    url: String.fromEnvironment(
      'SUPABASE_URL',
      defaultValue: 'https://olpinhssvoyugrpazsrh.supabase.co',
    ),
    anonKey: String.fromEnvironment(
      'SUPABASE_ANON_KEY',
      defaultValue: 'sb_publishable_4kQEHPtZZbCgDf6MXXglow_DMUVilug',
    ),
  );

  final String url;
  final String anonKey;

  bool get isConfigured {
    final uri = Uri.tryParse(url.trim());
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        anonKey.trim().length >= 20;
  }

  String get base => url.trim().replaceAll(RegExp(r'/+$'), '');
}

/// A signed-in session. Tokens are stored in SharedPreferences
/// (app-private storage on Android/iOS). That is weaker than the
/// platform keystore; see docs/online-sync-and-play-data-safety.md.
class CloudSession {
  const CloudSession({
    required this.userId,
    required this.email,
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
  });

  final String userId;
  final String email;
  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;

  bool get isExpired =>
      DateTime.now().isAfter(expiresAt.subtract(const Duration(minutes: 1)));

  Map<String, dynamic> toJson() => {
    'userId': userId,
    'email': email,
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'expiresAt': expiresAt.toIso8601String(),
  };

  factory CloudSession.fromJson(Map<String, dynamic> j) => CloudSession(
    userId: j['userId'] as String,
    email: (j['email'] as String?) ?? '',
    accessToken: j['accessToken'] as String,
    refreshToken: (j['refreshToken'] as String?) ?? '',
    expiresAt:
        DateTime.tryParse((j['expiresAt'] as String?) ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
  );
}

enum CloudErrorKind {
  unconfigured,
  network,
  badCredentials,
  emailTaken,
  weakPassword,
  needsEmailConfirmation,
  rateLimited,
  unknown,
}

class CloudException implements Exception {
  const CloudException(this.kind, [this.message = '']);
  final CloudErrorKind kind;
  final String message;
  @override
  String toString() => 'CloudException($kind, $message)';
}

/// Client-side login anti-attack guard (item 7). After 5 failed
/// sign-in attempts the app refuses further attempts for a cooldown
/// (5 min, then 15/30/60 min for each further failure), persisted in
/// SharedPreferences so restarting the app does not reset it. This
/// slows guessing on this device; Supabase Auth also rate-limits on
/// the server, which is the real protection against distributed
/// attacks. A successful sign-in resets the counter.
class LoginGuard {
  LoginGuard({this.failures = 0, this.lockedUntil});
  int failures;
  DateTime? lockedUntil;
  static const maxFailures = 5;
  Duration remaining(DateTime now) {
    final until = lockedUntil;
    if (until == null || !now.isBefore(until)) return Duration.zero;
    return until.difference(now);
  }

  bool isLocked(DateTime now) => remaining(now) > Duration.zero;
  void recordFailure(DateTime now) {
    failures++;
    if (failures >= maxFailures) {
      final over = failures - maxFailures;
      final minutes =
          over == 0
              ? 5
              : over == 1
              ? 15
              : over == 2
              ? 30
              : 60;
      lockedUntil = now.add(Duration(minutes: minutes));
    }
  }

  void reset() {
    failures = 0;
    lockedUntil = null;
  }
}

/// One enrolled MFA factor (Supabase Auth TOTP).
class MfaFactor {
  const MfaFactor({required this.id, required this.verified, this.secret});
  final String id;
  final bool verified;
  final String? secret;
}

/// Backend the controller talks to. The real one is
/// [SupabaseRestBackend]; tests use a fake — no network in tests.
abstract class CloudBackend {
  bool get isConfigured;

  /// Returns a session, or throws [CloudException] with
  /// [CloudErrorKind.needsEmailConfirmation] when the project
  /// requires confirming the email before first sign-in.
  Future<CloudSession> signUp(String email, String password);
  Future<CloudSession> signIn(String email, String password);
  Future<CloudSession> refresh(CloudSession session);
  Future<void> signOut(CloudSession session);

  /// The user's saved progress JSON, or null if none saved yet.
  Future<Map<String, dynamic>?> fetchProgress(CloudSession session);
  Future<void> pushProgress(CloudSession session, Map<String, dynamic> data);

  /// Deletes the online account and its progress row (server RPC).
  Future<void> deleteAccount(CloudSession session);

  /// Calls a PostgREST RPC (e.g. the owner-admin functions) with the
  /// signed-in user's token. Returns the decoded JSON value
  /// (bool / list / map / null). Server-side checks decide what the
  /// caller may actually do; this is only transport.
  Future<dynamic> rpc(
    CloudSession session,
    String name, [
    Map<String, dynamic> params = const {},
  ]);

  // MFA (TOTP) — default: unsupported (test fakes); real backend overrides.
  Future<List<MfaFactor>> listMfaFactors(CloudSession session) async => [];
  Future<MfaFactor> enrollTotp(CloudSession session) =>
      throw const CloudException(CloudErrorKind.unknown);
  Future<CloudSession> verifyTotp(
    CloudSession session,
    String factorId,
    String code,
  ) => throw const CloudException(CloudErrorKind.unknown);
  Future<void> unenrollTotp(CloudSession session, String factorId) =>
      throw const CloudException(CloudErrorKind.unknown);
}

/// Supabase Auth (GoTrue) + PostgREST over plain HTTPS.
class SupabaseRestBackend implements CloudBackend {
  SupabaseRestBackend(this.config, {http.Client? client})
    : _client = client ?? http.Client();

  final SupabaseConfig config;
  final http.Client _client;

  @override
  bool get isConfigured => config.isConfigured;

  Map<String, String> _headers([String? accessToken]) => {
    'apikey': config.anonKey.trim(),
    'Authorization': 'Bearer ${accessToken ?? config.anonKey.trim()}',
    'Content-Type': 'application/json',
  };

  void _requireConfigured() {
    if (!isConfigured) {
      throw const CloudException(CloudErrorKind.unconfigured);
    }
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    String? accessToken,
    Map<String, String>? extraHeaders,
  }) async {
    _requireConfigured();
    final http.Response res;
    try {
      res = await _client
          .post(
            Uri.parse('${config.base}$path'),
            headers: {..._headers(accessToken), ...?extraHeaders},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      throw CloudException(CloudErrorKind.network, '$e');
    }
    return _decode(res);
  }

  Map<String, dynamic> _decode(http.Response res) {
    Map<String, dynamic> json = {};
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map) json = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    if (res.statusCode >= 200 && res.statusCode < 300) return json;
    final msg =
        '${json['msg'] ?? json['message'] ?? json['error_description'] ?? json['error'] ?? ''}'
            .toLowerCase();
    if (msg.contains('already registered') ||
        msg.contains('already exists') ||
        msg.contains('user already')) {
      throw const CloudException(CloudErrorKind.emailTaken);
    }
    if (msg.contains('password') &&
        (msg.contains('at least') || msg.contains('weak'))) {
      throw const CloudException(CloudErrorKind.weakPassword);
    }
    if (res.statusCode == 400 || res.statusCode == 401) {
      throw CloudException(CloudErrorKind.badCredentials, msg);
    }
    throw CloudException(CloudErrorKind.unknown, 'HTTP ${res.statusCode} $msg');
  }

  CloudSession _sessionFrom(Map<String, dynamic> json, String email) {
    final user = json['user'];
    final access = json['access_token'] as String?;
    if (access == null || user is! Map || user['id'] == null) {
      // Sign-up succeeded but no session: email confirmation is on.
      throw const CloudException(CloudErrorKind.needsEmailConfirmation);
    }
    final expiresIn = (json['expires_in'] as num?)?.toInt() ?? 3600;
    return CloudSession(
      userId: user['id'] as String,
      email: (user['email'] as String?) ?? email,
      accessToken: access,
      refreshToken: (json['refresh_token'] as String?) ?? '',
      expiresAt: DateTime.now().add(Duration(seconds: expiresIn)),
    );
  }

  @override
  Future<CloudSession> signUp(String email, String password) async {
    final json = await _post('/auth/v1/signup', {
      'email': email.trim().toLowerCase(),
      'password': password,
    });
    return _sessionFrom(json, email);
  }

  @override
  Future<CloudSession> signIn(String email, String password) async {
    final json = await _post('/auth/v1/token?grant_type=password', {
      'email': email.trim().toLowerCase(),
      'password': password,
    });
    return _sessionFrom(json, email);
  }

  @override
  Future<CloudSession> refresh(CloudSession session) async {
    final json = await _post('/auth/v1/token?grant_type=refresh_token', {
      'refresh_token': session.refreshToken,
    });
    return _sessionFrom(json, session.email);
  }

  @override
  Future<void> signOut(CloudSession session) async {
    try {
      await _post('/auth/v1/logout', {}, accessToken: session.accessToken);
    } catch (_) {
      // Local sign-out must succeed even when offline.
    }
  }

  @override
  Future<Map<String, dynamic>?> fetchProgress(CloudSession session) async {
    _requireConfigured();
    final http.Response res;
    try {
      res = await _client
          .get(
            Uri.parse(
              '${config.base}/rest/v1/progress'
              '?user_id=eq.${session.userId}&select=data',
            ),
            headers: _headers(session.accessToken),
          )
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      throw CloudException(CloudErrorKind.network, '$e');
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      _decode(res); // throws the mapped error
    }
    final rows = jsonDecode(res.body);
    if (rows is List && rows.isNotEmpty) {
      final data = (rows.first as Map)['data'];
      if (data is Map) return Map<String, dynamic>.from(data);
    }
    return null;
  }

  @override
  Future<void> pushProgress(
    CloudSession session,
    Map<String, dynamic> data,
  ) async {
    await _post(
      '/rest/v1/progress',
      {'user_id': session.userId, 'data': data},
      accessToken: session.accessToken,
      extraHeaders: const {
        'Prefer': 'resolution=merge-duplicates,return=minimal',
      },
    );
  }

  @override
  Future<void> deleteAccount(CloudSession session) async {
    await _post(
      '/rest/v1/rpc/delete_own_account',
      {},
      accessToken: session.accessToken,
    );
  }

  Future<dynamic> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    String? accessToken,
  }) async {
    _requireConfigured();
    final uri = Uri.parse('${config.base}$path');
    final headers = _headers(accessToken);
    final http.Response res;
    try {
      res = await (method == 'GET'
              ? _client.get(uri, headers: headers)
              : method == 'DELETE'
              ? _client.delete(uri, headers: headers)
              : _client.post(
                uri,
                headers: headers,
                body: jsonEncode(body ?? {}),
              ))
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      throw CloudException(CloudErrorKind.network, '$e');
    }
    if (res.statusCode < 200 || res.statusCode >= 300) _decode(res);
    if (res.body.trim().isEmpty) return null;
    return jsonDecode(res.body);
  }

  @override
  Future<List<MfaFactor>> listMfaFactors(CloudSession session) async {
    final json = await _send(
      'GET',
      '/auth/v1/factors',
      accessToken: session.accessToken,
    );
    final all = (json is Map ? json['all'] : null) as List? ?? const [];
    return [
      for (final f in all)
        if (f is Map && f['factor_type'] == 'totp')
          MfaFactor(id: '${f['id']}', verified: f['status'] == 'verified'),
    ];
  }

  @override
  Future<MfaFactor> enrollTotp(CloudSession session) async {
    final json =
        await _send(
              'POST',
              '/auth/v1/factors',
              body: {'factor_type': 'totp', 'friendly_name': 'Kurd Journey'},
              accessToken: session.accessToken,
            )
            as Map;
    final totp = json['totp'] as Map?;
    return MfaFactor(
      id: '${json['id']}',
      verified: false,
      secret: totp?['secret'] as String?,
    );
  }

  @override
  Future<CloudSession> verifyTotp(
    CloudSession session,
    String factorId,
    String code,
  ) async {
    final challenge =
        await _send(
              'POST',
              '/auth/v1/factors/$factorId/challenge',
              accessToken: session.accessToken,
            )
            as Map;
    final json =
        await _send(
              'POST',
              '/auth/v1/factors/$factorId/verify',
              body: {'challenge_id': challenge['id'], 'code': code.trim()},
              accessToken: session.accessToken,
            )
            as Map<String, dynamic>;
    return _sessionFrom(json, session.email);
  }

  @override
  Future<void> unenrollTotp(CloudSession session, String factorId) async {
    await _send(
      'DELETE',
      '/auth/v1/factors/$factorId',
      accessToken: session.accessToken,
    );
  }

  @override
  Future<dynamic> rpc(
    CloudSession session,
    String name, [
    Map<String, dynamic> params = const {},
  ]) async {
    _requireConfigured();
    final http.Response res;
    try {
      res = await _client
          .post(
            Uri.parse('${config.base}/rest/v1/rpc/$name'),
            headers: _headers(session.accessToken),
            body: jsonEncode(params),
          )
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      throw CloudException(CloudErrorKind.network, '$e');
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      _decode(res); // throws the mapped error
    }
    if (res.body.trim().isEmpty) return null;
    return jsonDecode(res.body);
  }
}

// ---------------------------------------------------------------- merge

int _intOf(Map<String, dynamic> m, String k) => (m[k] as num?)?.toInt() ?? 0;

Set<dynamic> _setOf(Map<String, dynamic> m, String k) =>
    ((m[k] as List?) ?? const []).toSet();

Map<String, int> _intMapOf(Map<String, dynamic> m, String k) {
  final raw = m[k];
  if (raw is! Map) return {};
  return raw.map((key, v) => MapEntry('$key', (v as num?)?.toInt() ?? 0));
}

/// Merge local and server progress so neither side loses anything.
///
/// Rules (documented for HeDi in docs/online-sync-and-play-data-safety.md):
/// - counters/bests (coins, hints, quizBest, albumQuizBest, wordScore):
///   the larger value wins. Coins spent on one device can therefore
///   reappear after sync — accepted, because losing earned coins is
///   worse for the player and coins have no real-world value.
/// - sets (completedLevels, checkinDays, graceDays, goalRewardDays,
///   historyRead): union.
/// - per-key maps (stageUnlocked, stageDone, activityLog, missedItems):
///   larger value per key.
/// - word game position: whichever (wordLevel, wordPos) is further.
/// - profile name/city: this device's value wins when set (it is the
///   most recent deliberate edit); otherwise the server value fills in.
/// - dailyGoal: larger value.
Map<String, dynamic> mergeProgress(
  Map<String, dynamic> local,
  Map<String, dynamic>? remote,
) {
  if (remote == null) return Map<String, dynamic>.from(local);
  final out = <String, dynamic>{...remote, ...local};

  for (final k in [
    'coins',
    'hints',
    'quizBest',
    'albumQuizBest',
    'wordScore',
    'dailyGoal',
  ]) {
    out[k] = max(_intOf(local, k), _intOf(remote, k));
  }
  for (final k in [
    'completedLevels',
    'checkinDays',
    'graceDays',
    'goalRewardDays',
    'historyRead',
  ]) {
    final union = {..._setOf(local, k), ..._setOf(remote, k)}.toList();
    union.sort((a, b) => '$a'.compareTo('$b'));
    out[k] = union;
  }
  for (final k in [
    'stageUnlocked',
    'stageDone',
    'activityLog',
    'missedItems',
  ]) {
    final merged = _intMapOf(remote, k);
    _intMapOf(local, k).forEach((key, v) {
      merged[key] = max(merged[key] ?? 0, v);
    });
    out[k] = merged;
  }
  final localWord = (_intOf(local, 'wordLevel'), _intOf(local, 'wordPos'));
  final remoteWord = (_intOf(remote, 'wordLevel'), _intOf(remote, 'wordPos'));
  final wordWinner =
      (localWord.$1 > remoteWord.$1 ||
              (localWord.$1 == remoteWord.$1 && localWord.$2 >= remoteWord.$2))
          ? local
          : remote;
  out['wordLevel'] = _intOf(wordWinner, 'wordLevel');
  out['wordPos'] = _intOf(wordWinner, 'wordPos');
  out['wordIndex'] = _intOf(wordWinner, 'wordPos');
  for (final k in ['playerName', 'playerCity']) {
    final l = (local[k] as String?)?.trim() ?? '';
    out[k] = l.isNotEmpty ? local[k] : (remote[k] ?? '');
  }
  out['version'] = 1;
  return out;
}

// ------------------------------------------------------------ controller

enum CloudSyncStatus { idle, syncing, synced, offline, error }

/// Local-first sync controller.
///
/// Progress always saves on-device first (AppStore). When signed in,
/// changes mark the account dirty (persisted, so it survives the app
/// closing) and a debounced push runs; on sign-in and on manual sync
/// the server copy is pulled, merged (never losing local progress),
/// applied locally and pushed back. Failures keep the dirty flag and
/// retry with backoff; offline play is never blocked.
class CloudSyncController extends ChangeNotifier {
  CloudSyncController({
    CloudBackend? backend,
    Map<String, dynamic> Function()? readLocal,
    void Function(Map<String, dynamic>)? applyLocal,
  }) : backend =
           backend ?? SupabaseRestBackend(SupabaseConfig.fromEnvironment()),
       _readLocal = readLocal ?? (() => AppStore.instance.exportSyncData()),
       _applyLocal =
           applyLocal ?? ((data) => AppStore.instance.applySyncData(data));

  static final CloudSyncController instance = CloudSyncController();

  final CloudBackend backend;
  final Map<String, dynamic> Function() _readLocal;
  final void Function(Map<String, dynamic>) _applyLocal;

  CloudSession? session;
  CloudSyncStatus status = CloudSyncStatus.idle;
  DateTime? lastSyncedAt;
  bool _dirty = false;
  bool get hasPendingChanges => _dirty;
  bool get isConfigured => backend.isConfigured;
  bool get isSignedIn => session != null;

  Timer? _debounce;
  Timer? _retry;
  int _retrySeconds = 15;
  bool _syncing = false;

  final LoginGuard loginGuard = LoginGuard();
  String? pendingMfaFactorId;
  bool mfaEnabled = false;
  bool get mfaPending => pendingMfaFactorId != null;

  static const _sessionKey = 'cloudSession';
  static const _guardFailsKey = 'cloudLoginFails';
  static const _guardUntilKey = 'cloudLoginLockedUntil';
  static const _dirtyKey = 'cloudSyncDirty';
  static const _lastSyncKey = 'cloudLastSyncedAt';

  Future<void> init() async {
    if (!isConfigured) return;
    final p = await SharedPreferences.getInstance();
    _dirty = p.getBool(_dirtyKey) ?? false;
    loginGuard.failures = p.getInt(_guardFailsKey) ?? 0;
    final until = p.getString(_guardUntilKey);
    loginGuard.lockedUntil = until == null ? null : DateTime.tryParse(until);
    final last = p.getString(_lastSyncKey);
    lastSyncedAt = last == null ? null : DateTime.tryParse(last);
    final raw = p.getString(_sessionKey);
    if (raw != null) {
      try {
        session = CloudSession.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      } catch (_) {
        session = null;
      }
    }
    notifyListeners();
    if (session != null) unawaited(syncNow());
  }

  Future<void> _persistSession() async {
    final p = await SharedPreferences.getInstance();
    if (session == null) {
      await p.remove(_sessionKey);
    } else {
      await p.setString(_sessionKey, jsonEncode(session!.toJson()));
    }
  }

  Future<void> _setDirty(bool value) async {
    _dirty = value;
    final p = await SharedPreferences.getInstance();
    await p.setBool(_dirtyKey, value);
    notifyListeners();
  }

  /// Called on every local progress/profile change (wired in main).
  /// Signed-out/unconfigured: a no-op, exactly the offline build.
  void markDirty() {
    if (!isConfigured || session == null) return;
    unawaited(_setDirty(true));
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 3), () => unawaited(syncNow()));
  }

  Future<CloudSession> _freshSession() async {
    final s = session!;
    if (!s.isExpired) return s;
    final refreshed = await backend.refresh(s);
    session = refreshed;
    await _persistSession();
    return refreshed;
  }

  /// Pull → merge → apply locally → push merged. Returns true on
  /// success. On failure the dirty flag stays set and a retry is
  /// scheduled; local progress is untouched.
  Future<bool> syncNow() async {
    if (!isConfigured || session == null || _syncing) return false;
    _syncing = true;
    status = CloudSyncStatus.syncing;
    notifyListeners();
    try {
      final s = await _freshSession();
      final remote = await backend.fetchProgress(s);
      final merged = mergeProgress(_readLocal(), remote);
      _applyLocal(merged);
      await backend.pushProgress(s, merged);
      await _setDirty(false);
      _retrySeconds = 15;
      _retry?.cancel();
      lastSyncedAt = DateTime.now();
      final p = await SharedPreferences.getInstance();
      await p.setString(_lastSyncKey, lastSyncedAt!.toIso8601String());
      status = CloudSyncStatus.synced;
      return true;
    } on CloudException catch (e) {
      status =
          e.kind == CloudErrorKind.network
              ? CloudSyncStatus.offline
              : CloudSyncStatus.error;
      _scheduleRetry();
      return false;
    } catch (_) {
      status = CloudSyncStatus.error;
      _scheduleRetry();
      return false;
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

  void _scheduleRetry() {
    _retry?.cancel();
    _retry = Timer(Duration(seconds: _retrySeconds), () {
      if (_dirty && session != null) unawaited(syncNow());
    });
    _retrySeconds = min(_retrySeconds * 2, 300);
  }

  Future<void> _persistGuard() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_guardFailsKey, loginGuard.failures);
    final until = loginGuard.lockedUntil;
    if (until == null) {
      await p.remove(_guardUntilKey);
    } else {
      await p.setString(_guardUntilKey, until.toIso8601String());
    }
  }

  void _checkGuard() {
    final left = loginGuard.remaining(DateTime.now());
    if (left > Duration.zero) {
      throw CloudException(CloudErrorKind.rateLimited, '${left.inSeconds + 1}');
    }
  }

  Future<void> _auth(Future<CloudSession> Function() attempt) async {
    _checkGuard();
    try {
      session = await attempt();
    } on CloudException catch (e) {
      if (e.kind == CloudErrorKind.badCredentials) {
        loginGuard.recordFailure(DateTime.now());
        await _persistGuard();
        notifyListeners();
        _checkGuard(); // throws rateLimited once the limit is hit
      }
      rethrow;
    }
    loginGuard.reset();
    await _persistGuard();
    await _persistSession();
    notifyListeners();
    await _refreshMfaState(checkPending: true);
    if (!mfaPending) await syncNow();
  }

  Future<void> signUp(String email, String password) =>
      _auth(() => backend.signUp(email, password));

  Future<void> signIn(String email, String password) =>
      _auth(() => backend.signIn(email, password));

  Future<void> _refreshMfaState({bool checkPending = false}) async {
    if (session == null) return;
    try {
      final factors = await backend.listMfaFactors(session!);
      final verified = factors.where((f) => f.verified).toList();
      mfaEnabled = verified.isNotEmpty;
      if (checkPending && verified.isNotEmpty) {
        pendingMfaFactorId = verified.first.id;
      }
    } catch (_) {
      // MFA state unknown (offline); never block offline play.
    }
    notifyListeners();
  }

  Future<void> refreshMfaState() => _refreshMfaState();

  /// Verify the 6-digit authenticator code after sign-in (aal2).
  Future<void> verifyMfa(String code) async {
    final factorId = pendingMfaFactorId;
    if (session == null || factorId == null) return;
    session = await backend.verifyTotp(session!, factorId, code);
    pendingMfaFactorId = null;
    await _persistSession();
    notifyListeners();
    await syncNow();
  }

  /// Start TOTP enrolment; returns the secret to type into an
  /// authenticator app, then confirm with [confirmMfaEnrolment].
  Future<MfaFactor> startMfaEnrolment() async {
    final s = await _freshSession();
    return backend.enrollTotp(s);
  }

  Future<void> confirmMfaEnrolment(String factorId, String code) async {
    session = await backend.verifyTotp(session!, factorId, code);
    mfaEnabled = true;
    await _persistSession();
    notifyListeners();
  }

  Future<void> disableMfa() async {
    final s = await _freshSession();
    for (final f in await backend.listMfaFactors(s)) {
      await backend.unenrollTotp(s, f.id);
    }
    mfaEnabled = false;
    pendingMfaFactorId = null;
    notifyListeners();
  }

  /// Backup (item 5): progress as JSON the player can keep anywhere
  /// and paste back with [importBackupJson]. Supabase free tier has
  /// no point-in-time restore, so this copy is the player's own.
  String exportBackupJson() => jsonEncode({
    'app': 'kurd-journey',
    'version': 1,
    'exportedAt': DateTime.now().toIso8601String(),
    'progress': _readLocal(),
  });

  void importBackupJson(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) throw const FormatException('bad backup');
    final progress = decoded['progress'];
    if (progress is! Map) throw const FormatException('bad backup');
    final merged = mergeProgress(
      _readLocal(),
      Map<String, dynamic>.from(progress),
    );
    _applyLocal(merged);
    markDirty();
    notifyListeners();
  }

  /// Sign out on this device. Local progress stays on the device.
  Future<void> signOut() async {
    final s = session;
    session = null;
    pendingMfaFactorId = null;
    _debounce?.cancel();
    _retry?.cancel();
    status = CloudSyncStatus.idle;
    await _persistSession();
    notifyListeners();
    if (s != null) await backend.signOut(s);
  }

  /// Delete the online account + server progress. Local progress on
  /// this device is kept (deleting that is the separate local
  /// delete control).
  Future<void> deleteOnlineAccount() async {
    final s = await _freshSession();
    await backend.deleteAccount(s);
    session = null;
    await _setDirty(false);
    await _persistSession();
    status = CloudSyncStatus.idle;
    notifyListeners();
  }

  /// RPC with a fresh (refreshed if expired) session token. Used by
  /// the owner Admin Dashboard; the server enforces who is admin.
  Future<dynamic> rpc(
    String name, [
    Map<String, dynamic> params = const {},
  ]) async {
    if (!isConfigured || session == null) {
      throw const CloudException(CloudErrorKind.unconfigured);
    }
    final s = await _freshSession();
    return backend.rpc(s, name, params);
  }

  /// Local account deletion: forget session/dirty state on device.
  /// (AppStore.deleteLocalAccount clears all prefs afterwards anyway;
  /// this also stops timers firing into the wiped store.)
  Future<void> clearLocalSession() async {
    session = null;
    _dirty = false;
    _debounce?.cancel();
    _retry?.cancel();
    status = CloudSyncStatus.idle;
    lastSyncedAt = null;
    await _persistSession();
    notifyListeners();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _retry?.cancel();
    super.dispose();
  }
}
