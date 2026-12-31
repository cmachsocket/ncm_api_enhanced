// NcmApi: facade over the Rust ncm-api-rs backend.
//
// Every supported backend method (e.g. "album", "login_qr_key",
// "user_account") is callable as a method on [NcmApi]:
//
//     await api.album({'id': 12345});
//     await api.userAccount();
//     await api.loginQrKey({'type': 1});
//
// Calls are forwarded through the bridge as a JSON request and return the
// response body in the upstream shape:
//
//     { "status": 200, "body": { "code": 200, ... }, "cookie": ["..."] }
//
// Upstream business errors (e.g. {code: 502} on bad login) come back as a
// *resolved* map whose `body.code` is non-200 — they are NOT thrown.
// Protocol/bridge errors (process died, IPC broken, timeout) DO throw
// [BridgeError] / [TimeoutException].
//
// All calls go through the same [_bridge] Future pipeline, so issuing N
// requests without awaiting them runs them concurrently in the Rust runtime.

import 'dart:async';

import 'bridge.dart';
import 'platform_bridge.dart';

class NcmApi {
  NcmApi({NcmBridge? bridge}) : _bridge = bridge ?? NcmBridgeFactory.build();

  /// Exposed for advanced users (e.g. swapping the bridge at runtime,
  /// listening to bridge events, shutting down explicitly).
  final NcmBridge _bridge;

  /// Underlying bridge. Useful for: subscribing to `events` (logs, fatals),
  /// calling `shutdown()` cleanly on app teardown.
  NcmBridge get bridge => _bridge;

  /// Start the bridge runtime. Must be awaited before any API call.
  Future<void> start() => _bridge.start();

  /// Graceful shutdown. Closes the bridge and rejects pending calls.
  Future<void> shutdown() => _bridge.shutdown();

  /// Subscribe to bridge-side logs and fatal events.
  Stream<Map<String, dynamic>> get bridgeEvents => _bridge.events;

  /// Forward a raw call. Useful for module names that aren't valid Dart
  /// identifiers, or when you want to call dynamically.
  Future<Map<String, dynamic>> call(
    String method, [
    Map<String, dynamic>? params,
  ]) {
    _assertKnown(method);
    return _bridge.call(method, params);
  }

  // ---------------------------------------------------------------------------
  // Dynamic method dispatch
  // ---------------------------------------------------------------------------

  /// Every supported Rust backend method name. Used to validate that a
  /// typo'd method name fails fast instead of reaching an unknown-method
  /// error in the bridge.
  static const Set<String> _methodNames = <String>{
    'activate_init_profile',
    'aidj_content_rcmd',
    'album',
    'album_detail',
    'album_detail_dynamic',
    'album_list',
    'album_list_style',
    'album_new',
    'album_newest',
    'album_privilege',
    'album_songsaleboard',
    'album_sub',
    'album_sublist',
    'api',
    'artist_album',
    'artist_desc',
    'artist_detail',
    'artist_detail_dynamic',
    'artist_fans',
    'artist_follow_count',
    'artist_list',
    'artist_mv',
    'artist_new_mv',
    'artist_new_song',
    'artist_songs',
    'artist_sub',
    'artist_sublist',
    'artist_top_song',
    'artist_video',
    'artists',
    'audio_match',
    'banner',
    'batch',
    'broadcast_category_region_get',
    'broadcast_channel_collect_list',
    'broadcast_channel_currentinfo',
    'broadcast_channel_list',
    'broadcast_sub',
    'calendar',
    'captcha_sent',
    'captcha_verify',
    'cellphone_existence_check',
    'check_music',
    'cloud_import',
    'cloud_import_check',
    'cloud_lyric_get',
    'cloud_match',
    'cloud_publish',
    'cloud_upload_check',
    'cloud_upload_complete_info',
    'cloud_upload_complete_pub',
    'cloud_upload_info',
    'cloud_upload_token_alloc',
    'cloud_upload_token_check',
    'cloudsearch',
    'comment',
    'comment_album',
    'comment_delete',
    'comment_dj',
    'comment_event',
    'comment_floor',
    'comment_hot',
    'comment_hug_list',
    'comment_info_list',
    'comment_like',
    'comment_music',
    'comment_mv',
    'comment_new',
    'comment_playlist',
    'comment_reply',
    'comment_video',
    'countries_code_list',
    'creator_authinfo_get',
    'daily_signin',
    'digital_album_detail',
    'digital_album_ordering',
    'digital_album_purchased',
    'digital_album_sales',
    'dj_banner',
    'dj_category_excludehot',
    'dj_category_recommend',
    'dj_catelist',
    'dj_detail',
    'dj_difm_all_style_channel',
    'dj_difm_channel_subscribe',
    'dj_difm_channel_unsubscribe',
    'dj_difm_playing_tracks_list',
    'dj_difm_subscribe_channels_get',
    'dj_hot',
    'dj_paygift',
    'dj_personalize_recommend',
    'dj_program',
    'dj_program_detail',
    'dj_program_toplist',
    'dj_program_toplist_hours',
    'dj_radio_hot',
    'dj_radio_top',
    'dj_recommend',
    'dj_recommend_type',
    'dj_sub',
    'dj_sublist',
    'dj_subscriber',
    'dj_today_perfered',
    'dj_toplist',
    'dj_toplist_hours',
    'dj_toplist_newcomer',
    'dj_toplist_pay',
    'dj_toplist_popular',
    'eapi_decrypt',
    'event',
    'event_del',
    'event_forward',
    'fanscenter_basicinfo_age_get',
    'fanscenter_basicinfo_gender_get',
    'fanscenter_basicinfo_province_get',
    'fanscenter_overview_get',
    'fanscenter_trend_list',
    'fm_trash',
    'follow',
    'get_userids',
    'history_recommend_songs',
    'history_recommend_songs_detail',
    'homepage_block_page',
    'homepage_dragon_ball',
    'hot_topic',
    'hug_comment',
    'inner_version',
    'like',
    'likelist',
    'listen_data_realtime_report',
    'listen_data_report',
    'listen_data_today_song',
    'listen_data_total',
    'listen_data_year_report',
    'listentogether_accept',
    'listentogether_end',
    'listentogether_heatbeat',
    'listentogether_play_command',
    'listentogether_room_check',
    'listentogether_room_create',
    'listentogether_status',
    'listentogether_sync_list_command',
    'listentogether_sync_playlist_get',
    'login',
    'login_cellphone',
    'login_qr_check',
    'login_qr_create',
    'login_qr_key',
    'login_refresh',
    'login_status',
    'logout',
    'lyric',
    'lyric_new',
    'mlog_music_rcmd',
    'mlog_to_video',
    'mlog_url',
    'msg_comments',
    'msg_forwards',
    'msg_notices',
    'msg_private',
    'msg_private_history',
    'msg_recentcontact',
    'music_first_listen_info',
    'musician_cloudbean',
    'musician_cloudbean_obtain',
    'musician_data_overview',
    'musician_play_trend',
    'musician_sign',
    'musician_tasks',
    'musician_tasks_new',
    'musician_vip_tasks',
    'mv_all',
    'mv_detail',
    'mv_detail_info',
    'mv_exclusive_rcmd',
    'mv_first',
    'mv_sub',
    'mv_sublist',
    'mv_url',
    'nickname_check',
    'personal_fm',
    'personal_fm_mode',
    'personalized',
    'personalized_djprogram',
    'personalized_mv',
    'personalized_newsong',
    'personalized_privatecontent',
    'personalized_privatecontent_list',
    'pl_count',
    'playlist_category_list',
    'playlist_catlist',
    'playlist_cover_update',
    'playlist_create',
    'playlist_delete',
    'playlist_desc_update',
    'playlist_detail',
    'playlist_detail_dynamic',
    'playlist_detail_rcmd_get',
    'playlist_highquality_tags',
    'playlist_hot',
    'playlist_import_name_task_create',
    'playlist_import_task_status',
    'playlist_mylike',
    'playlist_name_update',
    'playlist_order_update',
    'playlist_privacy',
    'playlist_subscribe',
    'playlist_subscribers',
    'playlist_tags_update',
    'playlist_track_add',
    'playlist_track_all',
    'playlist_track_delete',
    'playlist_tracks',
    'playlist_update',
    'playlist_update_playcount',
    'playlist_video_recent',
    'playmode_intelligence_list',
    'playmode_song_vector',
    'program_recommend',
    'rebind',
    'recent_listen_list',
    'recommend_resource',
    'recommend_songs',
    'recommend_songs_dislike',
    'record_recent_album',
    'record_recent_dj',
    'record_recent_playlist',
    'record_recent_song',
    'record_recent_video',
    'record_recent_voice',
    'register_anonimous',
    'register_cellphone',
    'related_allvideo',
    'related_playlist',
    'resource_like',
    'scrobble',
    'search',
    'search_default',
    'search_hot',
    'search_hot_detail',
    'search_match',
    'search_multimatch',
    'search_suggest',
    'search_suggest_pc',
    'send_album',
    'send_playlist',
    'send_song',
    'send_text',
    'setting',
    'share_resource',
    'sheet_list',
    'sheet_preview',
    'sign_happy_info',
    'signin_progress',
    'simi_artist',
    'simi_mv',
    'simi_playlist',
    'simi_song',
    'simi_user',
    'song_chorus',
    'song_detail',
    'song_downlist',
    'song_download_url',
    'song_download_url_v1',
    'song_dynamic_cover',
    'song_like',
    'song_like_check',
    'song_lyrics_mark',
    'song_lyrics_mark_add',
    'song_lyrics_mark_del',
    'song_lyrics_mark_user_page',
    'song_monthdownlist',
    'song_music_detail',
    'song_order_update',
    'song_purchased',
    'song_red_count',
    'song_singledownlist',
    'song_url',
    'song_url_match',
    'song_url_ncmget',
    'song_url_v1',
    'song_url_v1_302',
    'song_wiki_summary',
    'starpick_comments_summary',
    'style_album',
    'style_artist',
    'style_detail',
    'style_list',
    'style_playlist',
    'style_preference',
    'style_song',
    'summary_annual',
    'threshold_detail_get',
    'top_album',
    'top_artists',
    'top_list',
    'top_mv',
    'top_playlist',
    'top_playlist_highquality',
    'top_song',
    'topic_detail',
    'topic_detail_event_hot',
    'topic_sublist',
    'toplist',
    'toplist_artist',
    'toplist_detail',
    'toplist_detail_v2',
    'ugc_album_get',
    'ugc_artist_get',
    'ugc_artist_search',
    'ugc_detail',
    'ugc_mv_get',
    'ugc_song_get',
    'ugc_user_devote',
    'user_account',
    'user_audio',
    'user_binding',
    'user_bindingcellphone',
    'user_cloud',
    'user_cloud_del',
    'user_cloud_detail',
    'user_comment_history',
    'user_detail',
    'user_detail_new',
    'user_dj',
    'user_event',
    'user_follow_mixed',
    'user_followeds',
    'user_follows',
    'user_level',
    'user_medal',
    'user_mutualfollow_get',
    'user_playlist',
    'user_playlist_collect',
    'user_playlist_create',
    'user_record',
    'user_replacephone',
    'user_social_status',
    'user_social_status_edit',
    'user_social_status_rcmd',
    'user_social_status_support',
    'user_subcount',
    'user_update',
    'verify_get_qr',
    'verify_qrcodestatus',
    'video_category_list',
    'video_detail',
    'video_detail_info',
    'video_group',
    'video_group_list',
    'video_sub',
    'video_timeline_all',
    'video_timeline_recommend',
    'video_url',
    'vip_growthpoint',
    'vip_growthpoint_details',
    'vip_growthpoint_get',
    'vip_info',
    'vip_info_v2',
    'vip_sign',
    'vip_sign_info',
    'vip_tasks',
    'vip_timemachine',
    'voice_delete',
    'voice_detail',
    'voice_lyric',
    'voicelist_detail',
    'voicelist_list',
    'voicelist_list_search',
    'voicelist_my_created',
    'voicelist_search',
    'voicelist_trans',
    'weblog',
    'yunbei',
    'yunbei_expense',
    'yunbei_info',
    'yunbei_rcmd_song',
    'yunbei_rcmd_song_history',
    'yunbei_receipt',
    'yunbei_sign',
    'yunbei_task_finish',
    'yunbei_tasks',
    'yunbei_tasks_todo',
    'yunbei_today',
  };

  static void _assertKnown(String method) {
    if (!_methodNames.contains(method)) {
      throw ArgumentError(
        'NcmApi: "$method" is not a known method. '
        'Use a snake_case method name from ncm-api-rs, or api.call("$method", params).',
      );
    }
  }

  /// Maps a Dart-style method name back to the upstream module name. Most
  /// modules are snake_case already, but a few upstream names contain
  /// characters (e.g. hyphens) that are awkward to call from Dart — those
  /// are added to [_nameAliases].
  static const Map<String, String> _nameAliases = <String, String>{
    // Add entries here for any module that needs Dart-side renaming.
    // Example: if upstream is `foo-bar`, use 'fooBar': 'foo-bar',
  };

  /// Resolve a Dart method name to its upstream module name.
  static String _resolve(String dartName) {
    return _nameAliases[dartName] ?? dartName;
  }

  /// Strip the `Symbol("...")` wrapper from a symbol's string form so it
  /// becomes a bare identifier (`Symbol("id")` -> `id`).
  static String _symbolName(String raw) {
    return raw.startsWith('Symbol("') && raw.endsWith('")')
        ? raw.substring(8, raw.length - 2)
        : raw;
  }

  /// Dynamic dispatch. Lets callers write `api.album(...)` for any supported
  /// method without hand-writing a wrapper for each one.
  ///
  /// Supported invocations:
  ///   api.album()                       // no-arg
  ///   api.album(params)                 // single map arg
  ///   api.album(id: 12345, cookie: '...') // named/positional
  ///
  /// Returns a `Future<Map<String, dynamic>>` — same shape as [call].
  ///
  /// Implementation note: we route ALL non-Object method calls through here.
  /// To avoid intercepting Object protocol methods (`toString`, `==`, etc.),
  /// we explicitly bail out to super.noSuchMethod for those.
  @override
  @pragma('vm:entry-point')
  dynamic noSuchMethod(Invocation invocation) {
    final name = _symbolName(invocation.memberName.toString());
    if (_objectMembers.contains(name)) {
      return super.noSuchMethod(invocation);
    }

    final methodName = _resolve(name);

    final Map<String, dynamic> params = <String, dynamic>{};
    if (invocation.positionalArguments.isNotEmpty) {
      final p = invocation.positionalArguments.first;
      if (p is Map) {
        params.addAll(p.cast<String, dynamic>());
      } else {
        throw ArgumentError(
          'NcmApi.$methodName: positional arg must be a Map<String, dynamic>; got ${p.runtimeType}',
        );
      }
    }
    // invocation.namedArguments is `Map<Symbol, dynamic>`; convert each key
    // back to its identifier name (the upstream module keys are always
    // bare identifiers, so the Symbol-to-String conversion is lossless).
    invocation.namedArguments.forEach((sym, value) {
      params[_symbolName(sym.toString())] = value;
    });

    _assertKnown(methodName);
    return _bridge.call(methodName, params.isEmpty ? null : params);
  }

  /// Method names defined on [Object] that should bypass the dynamic
  /// dispatch and fall through to Object's default behavior. Otherwise we
  /// would intercept `==`, `hashCode`, `toString`, etc., and `api == other`
  /// would try to look up a method called `==`.
  static const Set<String> _objectMembers = <String>{
    '==', 'hashCode', 'toString', 'noSuchMethod', 'runtimeType',
    // From the dart:core / dart:ui protocols invoked by tooling/serializers:
    'toJson', 'toJsonString',
  };
}
