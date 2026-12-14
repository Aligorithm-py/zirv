import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'supabase_config.dart';

enum ClaimResult { ok, taken, offline }

/// Topluluk ve Arena için Supabase bağlantısı.
/// Her cihaz Supabase'de anonim bir kullanıcı olarak oturum açar; veritabanı
/// kuralları (RLS) herkesin yalnızca kendi kayıtlarını yazmasına izin verir.
class CommunityApi {
  CommunityApi._();

  static const _kAccess = 'zirv_sb_access';
  static const _kRefresh = 'zirv_sb_refresh';
  static const _kExpires = 'zirv_sb_expires';
  static const _kUserId = 'zirv_sb_user';
  static const _timeout = Duration(seconds: 15);

  static String? _access;
  static String? _refresh;
  static int _expiresAtMs = 0;
  static String? userId;
  static Future<bool>? _sessionFuture;

  static String get _base => SupabaseConfig.url;

  static Map<String, String> get _anonHeaders => {
        'apikey': SupabaseConfig.anonKey,
        'Content-Type': 'application/json',
      };

  static Map<String, String> get _authHeaders => {
        'apikey': SupabaseConfig.anonKey,
        'Authorization': 'Bearer $_access',
        'Content-Type': 'application/json',
      };

  // ───────── Oturum ─────────

  static Future<bool> ensureSession() {
    if (_access != null &&
        DateTime.now().millisecondsSinceEpoch < _expiresAtMs - 60000) {
      return Future.value(true);
    }
    return _sessionFuture ??= _ensureSession().whenComplete(() {
      _sessionFuture = null;
    });
  }

  static Future<bool> _ensureSession() async {
    if (!SupabaseConfig.isConfigured) return false;
    final prefs = await SharedPreferences.getInstance();
    _access ??= prefs.getString(_kAccess);
    _refresh ??= prefs.getString(_kRefresh);
    userId ??= prefs.getString(_kUserId);
    if (_expiresAtMs == 0) _expiresAtMs = prefs.getInt(_kExpires) ?? 0;

    final now = DateTime.now().millisecondsSinceEpoch;
    if (_access != null && now < _expiresAtMs - 60000) return true;

    try {
      if (_refresh != null) {
        final r = await http
            .post(
              Uri.parse('$_base/auth/v1/token?grant_type=refresh_token'),
              headers: _anonHeaders,
              body: jsonEncode({'refresh_token': _refresh}),
            )
            .timeout(_timeout);
        if (r.statusCode == 200) {
          await _storeSession(prefs, jsonDecode(r.body));
          return true;
        }
        // Yenileme belirteci geçersizse aşağıda yeni anonim oturum açılır.
        if (r.statusCode >= 500) return false;
      }
      final r = await http
          .post(
            Uri.parse('$_base/auth/v1/signup'),
            headers: _anonHeaders,
            body: jsonEncode({}),
          )
          .timeout(_timeout);
      if (r.statusCode == 200) {
        await _storeSession(prefs, jsonDecode(r.body));
        return true;
      }
    } catch (_) {}
    return false;
  }

  static Future<void> _storeSession(
      SharedPreferences prefs, dynamic data) async {
    _access = data['access_token']?.toString();
    _refresh = data['refresh_token']?.toString();
    final expiresIn = (data['expires_in'] as num?)?.toInt() ?? 3600;
    _expiresAtMs = DateTime.now().millisecondsSinceEpoch + expiresIn * 1000;
    userId = data['user']?['id']?.toString() ?? userId;
    if (_access != null) await prefs.setString(_kAccess, _access!);
    if (_refresh != null) await prefs.setString(_kRefresh, _refresh!);
    if (userId != null) await prefs.setString(_kUserId, userId!);
    await prefs.setInt(_kExpires, _expiresAtMs);
  }

  // ───────── Profil / kullanıcı adı ─────────

  /// Kullanıcı adını bu cihaza ayırır (benzersizlik sunucuda garanti edilir).
  static Future<ClaimResult> claimProfile({
    required String username,
    required String displayName,
    int? xp,
    int? streak,
  }) async {
    if (!await ensureSession() || userId == null) return ClaimResult.offline;
    try {
      final r = await http
          .post(
            Uri.parse('$_base/rest/v1/profiles?on_conflict=id'),
            headers: {
              ..._authHeaders,
              'Prefer': 'resolution=merge-duplicates,return=minimal',
            },
            body: jsonEncode({
              'id': userId,
              'username': username.toLowerCase(),
              'display_name': displayName.trim().isEmpty
                  ? username
                  : displayName.trim().substring(
                      0, displayName.trim().length.clamp(0, 40)),
              if (xp != null) 'xp': xp,
              if (streak != null) 'streak': streak,
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            }),
          )
          .timeout(_timeout);
      if (r.statusCode == 201 || r.statusCode == 200 || r.statusCode == 204) {
        return ClaimResult.ok;
      }
      if (r.statusCode == 409 || r.body.contains('23505')) {
        return ClaimResult.taken;
      }
    } catch (_) {}
    return ClaimResult.offline;
  }

  /// Bu cihazın sunucuda bir profili var mı?
  static Future<bool> hasProfile() async {
    if (!await ensureSession() || userId == null) return false;
    try {
      final r = await http
          .get(
            Uri.parse('$_base/rest/v1/profiles?select=id&id=eq.$userId'),
            headers: _authHeaders,
          )
          .timeout(_timeout);
      return r.statusCode == 200 && (jsonDecode(r.body) as List).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// XP ve seriyi sunucuya yazar (profil yoksa sessizce geçer).
  static Future<void> syncStats(int xp, int streak) async {
    if (!await ensureSession() || userId == null) return;
    try {
      await http
          .patch(
            Uri.parse('$_base/rest/v1/profiles?id=eq.$userId'),
            headers: {..._authHeaders, 'Prefer': 'return=minimal'},
            body: jsonEncode({
              'xp': xp,
              'streak': streak,
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            }),
          )
          .timeout(_timeout);
    } catch (_) {}
  }

  // ───────── Profil fotoğrafı ─────────

  /// Herkese açıksa fotoğrafı yükler ve profile bağlar; gizliyse veya
  /// fotoğraf yoksa sunucudan kaldırır. Profil henüz yoksa false döner.
  static Future<bool> setAvatar(Uint8List? bytes, {required bool isPublic}) async {
    if (!await ensureSession() || userId == null) return false;
    final objectUrl = '$_base/storage/v1/object/avatars/$userId.jpg';
    try {
      String? url;
      if (bytes != null && isPublic) {
        final up = await http
            .post(
              Uri.parse(objectUrl),
              headers: {
                'apikey': SupabaseConfig.anonKey,
                'Authorization': 'Bearer $_access',
                'Content-Type': 'image/jpeg',
                'x-upsert': 'true',
              },
              body: bytes,
            )
            .timeout(const Duration(seconds: 30));
        if (up.statusCode >= 300) return false;
        url = '$_base/storage/v1/object/public/avatars/$userId.jpg'
            '?v=${DateTime.now().millisecondsSinceEpoch}';
      } else {
        await http
            .delete(Uri.parse(objectUrl), headers: _authHeaders)
            .timeout(_timeout);
      }
      final r = await http
          .patch(
            Uri.parse('$_base/rest/v1/profiles?id=eq.$userId'),
            headers: {..._authHeaders, 'Prefer': 'return=minimal'},
            body: jsonEncode({'avatar_url': url}),
          )
          .timeout(_timeout);
      return r.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  // ───────── Akış ─────────

  static Future<List<Map<String, dynamic>>?> fetchFeed() async {
    if (!await ensureSession()) return null;
    try {
      final r = await http
          .get(
            Uri.parse(
                '$_base/rest/v1/community_feed?select=*&order=created_at.desc&limit=100'),
            headers: _authHeaders,
          )
          .timeout(_timeout);
      if (r.statusCode != 200) return null;
      return (jsonDecode(utf8.decode(r.bodyBytes)) as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return null;
    }
  }

  static Future<bool> createPost({
    required String content,
    required String tagTr,
    required String tagEn,
  }) =>
      _insert('posts', {'content': content, 'tag_tr': tagTr, 'tag_en': tagEn});

  static Future<bool> addComment(String postId, String content) =>
      _insert('post_comments', {'post_id': postId, 'content': content});

  static Future<bool> setCheer(String postId, bool cheered) async {
    if (cheered) {
      return _insert('post_cheers', {'post_id': postId}, okOnConflict: true);
    }
    if (!await ensureSession() || userId == null) return false;
    try {
      final r = await http
          .delete(
            Uri.parse(
                '$_base/rest/v1/post_cheers?post_id=eq.$postId&user_id=eq.$userId'),
            headers: _authHeaders,
          )
          .timeout(_timeout);
      return r.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _insert(String table, Map<String, dynamic> body,
      {bool okOnConflict = false}) async {
    if (!await ensureSession()) return false;
    try {
      final r = await http
          .post(
            Uri.parse('$_base/rest/v1/$table'),
            headers: {..._authHeaders, 'Prefer': 'return=minimal'},
            body: jsonEncode(body),
          )
          .timeout(_timeout);
      return r.statusCode < 300 || (okOnConflict && r.statusCode == 409);
    } catch (_) {
      return false;
    }
  }

  // ───────── Moderasyon ─────────

  /// Paylaşımı şikayet eder. Aynı paylaşım iki kez şikayet edilirse de başarılı sayılır.
  static Future<bool> reportPost(String postId, String reason) => _insert(
      'post_reports', {'post_id': postId, 'reason': reason},
      okOnConflict: true);

  /// Paylaşımın sahibini engeller.
  static Future<bool> blockUser(String userIdToBlock) => _insert(
      'user_blocks', {'blocked_id': userIdToBlock},
      okOnConflict: true);

  /// Bu cihazın tüm engellemelerini kaldırır.
  static Future<bool> unblockAll() async {
    if (!await ensureSession() || userId == null) return false;
    try {
      final r = await http
          .delete(
            Uri.parse('$_base/rest/v1/user_blocks?blocker_id=eq.$userId'),
            headers: _authHeaders,
          )
          .timeout(_timeout);
      return r.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  // ───────── Hesap silme ─────────

  /// Topluluk hesabını ve sunucudaki tüm verisini (profil, fotoğraf,
  /// paylaşımlar, yorumlar, destekler) kalıcı olarak siler.
  static Future<bool> deleteAccount() async {
    if (!await ensureSession() || userId == null) return false;
    try {
      // Profil fotoğrafı Storage API ile silinir (yoksa sorun değil).
      await http
          .delete(
            Uri.parse('$_base/storage/v1/object/avatars/$userId.jpg'),
            headers: _authHeaders,
          )
          .timeout(_timeout);
      final r = await http
          .post(
            Uri.parse('$_base/rest/v1/rpc/delete_my_account'),
            headers: _authHeaders,
            body: jsonEncode({}),
          )
          .timeout(_timeout);
      if (r.statusCode >= 300) return false;
      final prefs = await SharedPreferences.getInstance();
      for (final k in [_kAccess, _kRefresh, _kExpires, _kUserId]) {
        await prefs.remove(k);
      }
      _access = null;
      _refresh = null;
      _expiresAtMs = 0;
      userId = null;
      return true;
    } catch (_) {
      return false;
    }
  }

  // ───────── Arena ─────────

  static Future<List<Map<String, dynamic>>?> fetchLeaderboard() async {
    if (!await ensureSession()) return null;
    try {
      final r = await http
          .get(
            Uri.parse(
                '$_base/rest/v1/profiles?select=id,username,display_name,xp,streak,avatar_url&order=xp.desc&limit=100'),
            headers: _authHeaders,
          )
          .timeout(_timeout);
      if (r.statusCode != 200) return null;
      return (jsonDecode(utf8.decode(r.bodyBytes)) as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return null;
    }
  }
}
