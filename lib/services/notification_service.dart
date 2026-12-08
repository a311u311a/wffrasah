import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:provider/provider.dart';
import '../providers/notification_provider.dart';
import '../constants.dart';
import '../firebase_options.dart';
import '../web_widgets/web_i18n.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }
  debugPrint("Handling a background message: ${message.messageId}");
}

class NotificationService {
  static final SupabaseClient _supabase = Supabase.instance.client;
  static FirebaseMessaging? _firebaseMessaging;
  static StreamSubscription? _subscription;
  static StreamSubscription<String>? _tokenRefreshSubscription;
  static Future<void>? _firebaseInitialization;
  static String? _lastShownId;
  static const String _webVapidKey =
      String.fromEnvironment('FIREBASE_WEB_VAPID_KEY');
  static const Set<TargetPlatform> _apnsPlatforms = {
    TargetPlatform.iOS,
    TargetPlatform.macOS,
  };

  /// Initialize Firebase Core and Messaging (System/Background)
  static Future<void> initFirebase() async {
    final existingInitialization = _firebaseInitialization;
    if (existingInitialization != null) {
      await existingInitialization;
      return;
    }

    final initialization = _initializeFirebase();
    _firebaseInitialization = initialization;
    await initialization;
  }

  static Future<void> _initializeFirebase() async {
    try {
      // 0. Initialize Firebase Core
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
      debugPrint('✅ Firebase Initialized');

      // 1. Initialize FCM
      if (!kIsWeb) {
        FirebaseMessaging.onBackgroundMessage(
            _firebaseMessagingBackgroundHandler);
      }
      await _initFCM();
    } catch (e) {
      debugPrint('❌ Firebase Init Error: $e');
    }
  }

  /// Toggle FCM subscription based on user preference
  static Future<void> updateFCMSubscription(bool isEnabled) async {
    try {
      _firebaseMessaging ??= FirebaseMessaging.instance;
      if (isEnabled) {
        if (kIsWeb) {
          await _registerWebToken();
          return;
        }
        if (!await _isNativeMessagingReady()) return;
        await _firebaseMessaging!.subscribeToTopic('all');
        await _registerNativeToken();
        debugPrint('✅ Subscribed to topic "all" (User Enabled)');
      } else {
        if (kIsWeb) {
          await _deleteWebToken();
          return;
        }
        await _firebaseMessaging!.unsubscribeFromTopic('all');
        await _setCurrentNativeTokenEnabled(false);
        debugPrint('🔕 Unsubscribed from topic "all" (User Disabled)');
      }
    } catch (e) {
      debugPrint('❌ Error updating FCM subscription: $e');
    }
  }

  /// Start Listening to Supabase Realtime (In-App UI)
  /// Should be called after Splash Screen (e.g. in BottomNavBar)
  static void listenToInAppNotifications(BuildContext context) {
    if (_subscription != null) {
      return;
    }
    _subscription = _initSupabaseRealtime(context);
  }

  /// Stop listening to Supabase Realtime
  /// Should be called when app goes to background
  static void stopListening() {
    if (_subscription == null) {
      return;
    }
    _subscription?.cancel();
    _subscription = null;
    debugPrint('🛑 Stopped In-App Notifications stream');
  }

  static Future<void> registerCurrentDeviceToken() async {
    try {
      _firebaseMessaging ??= FirebaseMessaging.instance;
      if (kIsWeb) {
        await _registerWebToken();
        return;
      }
      final settings = await _firebaseMessaging!.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus != AuthorizationStatus.authorized &&
          settings.authorizationStatus != AuthorizationStatus.provisional) {
        debugPrint('Notifications permission is not granted; token not saved.');
        return;
      }
      if (!await _isNativeMessagingReady()) return;
      await _registerNativeToken();
    } catch (e) {
      debugPrint('Register current device token failed: $e');
    }
  }

  static StreamSubscription? _initSupabaseRealtime(BuildContext context) {
    try {
      debugPrint('🔔 Initializing In-App Notifications (Supabase)...');
      return _supabase
          .from('notifications')
          .stream(primaryKey: ['id'])
          .order('created_at', ascending: false)
          .limit(1)
          .listen((List<Map<String, dynamic>> data) {
            if (data.isNotEmpty) {
              _handleSupabaseNotification(context, data.first);
            }
          }, onError: (Object error, StackTrace stackTrace) {
            // Realtime errors must not escape into Flutter's error handler.
            debugPrint('⚠️ Supabase realtime notification error: $error');
          });
    } catch (e) {
      debugPrint('❌ Error initializing Supabase realtime: $e');
      return null;
    }
  }

  static Future<void> _initFCM() async {
    try {
      debugPrint('🔔 Initializing FCM...');
      _firebaseMessaging = FirebaseMessaging.instance;

      // Request Permission (iOS / Android 13+)
      NotificationSettings settings =
          await _firebaseMessaging!.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        debugPrint('✅ User granted permission');

        // Check preference before subscribing
        final prefs = await SharedPreferences.getInstance();
        final isEnabled = prefs.getBool('notifications_enabled') ?? true;

        if (isEnabled) {
          if (kIsWeb) {
            await _registerWebToken();
            _tokenRefreshSubscription?.cancel();
            _tokenRefreshSubscription =
                _firebaseMessaging!.onTokenRefresh.listen(_saveWebToken);
          } else {
            if (!await _isNativeMessagingReady()) return;
            await _registerNativeToken();
            _tokenRefreshSubscription?.cancel();
            _tokenRefreshSubscription =
                _firebaseMessaging!.onTokenRefresh.listen(_saveNativeToken);
            await _firebaseMessaging!.subscribeToTopic('all');
          }
          debugPrint('✅ Subscribed to topic "all"');
        } else {
          debugPrint('🔕 Notifications disabled, skipping subscription');
        }
      } else {
        debugPrint('❌ User declined or has not accepted permission');
      }

      // Listen to foreground messages to debug receipt
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        debugPrint('🔔 FCM Foreground Message Received: ${message.messageId}');
        if (message.notification != null) {
          debugPrint('   Title: ${message.notification!.title}');
          debugPrint('   Body: ${message.notification!.body}');
        }
      });
    } catch (e) {
      debugPrint('❌ Error initializing FCM: $e');
    }
  }

  static Future<bool> _isNativeMessagingReady() async {
    if (kIsWeb || !_apnsPlatforms.contains(defaultTargetPlatform)) {
      return true;
    }

    for (var attempt = 0; attempt < 5; attempt++) {
      try {
        final token = await _firebaseMessaging!.getAPNSToken();
        if (token != null && token.isNotEmpty) return true;
      } on FirebaseException catch (e) {
        if (e.code != 'apns-token-not-set') rethrow;
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }

    debugPrint(
      '⚠️ APNS token is not ready yet; skipping FCM topic subscription for now.',
    );
    return false;
  }

  static Future<void> _registerWebToken() async {
    if (!kIsWeb) return;
    if (_webVapidKey.isEmpty) {
      debugPrint(
        'Web push is missing FIREBASE_WEB_VAPID_KEY. '
        'Run with --dart-define=FIREBASE_WEB_VAPID_KEY=YOUR_KEY',
      );
      return;
    }

    final token = await _firebaseMessaging!.getToken(vapidKey: _webVapidKey);
    if (token == null || token.isEmpty) {
      debugPrint('FCM web token is empty');
      return;
    }

    await _saveWebToken(token);
  }

  static Future<void> _registerNativeToken() async {
    if (kIsWeb) return;

    final token = await _firebaseMessaging!.getToken();
    if (token == null || token.isEmpty) {
      debugPrint('FCM native token is empty');
      return;
    }

    await _saveNativeToken(token);
  }

  static Future<void> _saveNativeToken(String token) async {
    final platform = defaultTargetPlatform.name;
    final userId = _supabase.auth.currentSession?.user.id;
    if (userId == null || userId.isEmpty) {
      debugPrint('Native FCM token not saved: no active Supabase session');
      return;
    }
    await _supabase.rpc(
      'register_fcm_token',
      params: {
        'p_token': token,
        'p_platform': platform,
      },
    );
    debugPrint('Native FCM token registered for user $userId');
  }

  static Future<void> _setCurrentNativeTokenEnabled(bool isEnabled) async {
    if (kIsWeb) return;
    final token = await _firebaseMessaging!.getToken();
    if (token == null || token.isEmpty) return;
    await _supabase.from('fcm_tokens').update({
      'is_enabled': isEnabled,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('token', token);
  }

  static Future<void> _saveWebToken(String token) async {
    await _supabase.from('fcm_tokens').upsert(
      {
        'token': token,
        'user_id': _supabase.auth.currentUser?.id,
        'platform': 'web',
        'is_enabled': true,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      onConflict: 'token',
    );
    debugPrint('Web FCM token registered');
  }

  static Future<void> _deleteWebToken() async {
    if (!kIsWeb || _webVapidKey.isEmpty) return;

    final token = await _firebaseMessaging!.getToken(vapidKey: _webVapidKey);
    if (token != null && token.isNotEmpty) {
      await _supabase.from('fcm_tokens').delete().eq('token', token);
    }
    await _firebaseMessaging!.deleteToken();
    debugPrint('Web FCM token deleted');
  }

  static void _handleSupabaseNotification(
      BuildContext context, Map<String, dynamic> notification) {
    // ✅ فحص مبكر للتأكد من أن الـ context صالح
    if (!context.mounted) {
      debugPrint('⚠️ Context not mounted, skipping notification');
      return;
    }

    final id = notification['id']?.toString();
    if (id != null && id == _lastShownId) {
      debugPrint('🚫 Skipping duplicate notification: $id');
      return;
    }

    // Check if user has enabled notifications
    final isEnabled = Provider.of<NotificationProvider>(context, listen: false)
        .isNotificationsEnabled;
    if (!isEnabled) {
      debugPrint('🔕 In-app notifications are disabled by user');
      return;
    }

    // Logic for showing the dialog when app is open
    final title = notification['title'] ??
        webText(context, 'إشعار جديد', 'New notification');
    final body = notification['body'] ?? '';
    final isBroadcast = notification['is_broadcast'] ?? false;
    final userId = notification['user_id'];
    final currentUserId = _supabase.auth.currentUser?.id;

    // Show if broadcast OR specific to this user
    if (isBroadcast || (userId != null && userId == currentUserId)) {
      _lastShownId = id; // Mark as shown

      // ✅ فحص نهائي قبل عرض الحوار
      if (context.mounted) {
        _showNotificationDialog(
            context, title, body, notification['image_url']);
      }
    }
  }

  static Future<PushNotificationResult> sendPushNotificationDetailed({
    required String title,
    required String body,
    String? imageUrl,
  }) async {
    try {
      final response = await _supabase.functions.invoke(
        'send-push-notification',
        body: {
          'title': title,
          'body': body,
          if (imageUrl != null && imageUrl.isNotEmpty) 'imageUrl': imageUrl,
        },
      );

      final data = response.data;
      if (response.status >= 200 &&
          response.status < 300 &&
          data is Map &&
          data['success'] == true) {
        return PushNotificationResult(
          success: true,
          message: data.toString(),
        );
      }

      return PushNotificationResult(
        success: false,
        message: 'Status ${response.status}: ${_formatFunctionError(data)}',
      );
    } catch (e) {
      return PushNotificationResult(success: false, message: e.toString());
    }
  }

  static String _formatFunctionError(dynamic data) {
    if (data is Map) {
      final error = data['error'];
      if (error is Map) {
        final message = error['message'];
        if (message != null) return message.toString();
      }
      if (error != null) return error.toString();
      final message = data['message'];
      if (message != null) return message.toString();
    }
    if (data != null) return data.toString();
    return 'Unknown push notification error';
  }

  /// Send Push Notification via Supabase Edge Function
  /// The Firebase Service Account key is stored securely on the server side
  static Future<bool> sendPushNotification({
    required String title,
    required String body,
    String? imageUrl,
  }) async {
    try {
      final response = await _supabase.functions.invoke(
        'send-push-notification',
        body: {
          'title': title,
          'body': body,
          if (imageUrl != null && imageUrl.isNotEmpty) 'imageUrl': imageUrl,
        },
      );

      if (response.status == 200) {
        final data = response.data;
        if (data != null && data['success'] == true) {
          debugPrint('✅ Push notification sent successfully via Edge Function');
          return true;
        }
      }

      debugPrint('❌ Failed to send push via Edge Function: ${response.data}');
      return false;
    } catch (e) {
      debugPrint('❌ Error sending push via Edge Function: $e');
      return false;
    }
  }

  /// Push a "new coupon" notification to every user (FCM topic `all`).
  /// Delivered by the OS even when the app is closed. Push only: no row in
  /// the `notifications` table, so no in-app popup is shown.
  static Future<PushNotificationResult> notifyAllUsersNewCoupon({
    required String storeName,
    String? description,
    String? imageUrl,
  }) async {
    final result = await sendPushNotificationDetailed(
      title: newCouponTitle(storeName),
      body: newCouponBody(description),
      imageUrl: imageUrl,
    );
    debugPrint('New coupon push result: ${result.success} ${result.message}');
    return result;
  }

  static String newCouponTitle(String storeName) {
    final name = storeName.trim();
    return name.isEmpty ? '🎉 كود خصم جديد' : '🎉 كود خصم جديد في $name';
  }

  static String newCouponBody(String? description) {
    final desc = description?.trim() ?? '';
    return desc.isNotEmpty ? desc : 'اكتشف كود الخصم الجديد الآن';
  }

  static Future<PushNotificationResult> notifyFavoriteStoreFollowers({
    required String couponId,
    required String storeId,
    required String storeName,
    String? imageUrl,
  }) async {
    if (storeId.trim().isEmpty) {
      return const PushNotificationResult(
        success: false,
        message: 'storeId is empty',
      );
    }

    try {
      final response = await _supabase.functions.invoke(
        'notify-favorite-store-followers',
        body: {
          'couponId': couponId,
          'storeId': storeId,
          'storeName': storeName,
          if (imageUrl != null && imageUrl.isNotEmpty) 'imageUrl': imageUrl,
        },
      );
      debugPrint(
        'Favorite store notification result: ${response.status} ${response.data}',
      );
      final data = response.data;
      if (response.status >= 200 &&
          response.status < 300 &&
          data is Map &&
          data['success'] == true) {
        final sent = data['sent'] ?? 0;
        final followers = data['followers'] ?? 0;
        final enabledFollowers = data['enabledFollowers'] ?? 0;
        final failed = data['failed'] ?? 0;
        return PushNotificationResult(
          success: true,
          message:
              'followers=$followers enabled=$enabledFollowers sent=$sent failed=$failed',
        );
      }

      return PushNotificationResult(
        success: false,
        message: 'Status ${response.status}: ${_formatFunctionError(data)}',
      );
    } catch (e) {
      debugPrint('Favorite store notification failed: $e');
      return PushNotificationResult(success: false, message: e.toString());
    }
  }

  static void _showNotificationDialog(
      BuildContext context, String title, String body, String? imageUrl) {
    final hasImage = imageUrl != null && imageUrl.isNotEmpty;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        // The image keeps its own aspect ratio: never cropped or enlarged,
        // only shrunk when it is larger than the dialog (max ~60% of the
        // screen height so the text and close button stay visible).
        final maxImageHeight = MediaQuery.of(ctx).size.height * 0.6;
        final content = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasImage)
              Stack(
                alignment: Alignment.topCenter,
                children: [
                  Container(
                    width: double.infinity,
                    color: Colors.grey[100],
                    alignment: Alignment.center,
                    constraints: BoxConstraints(maxHeight: maxImageHeight),
                    child: Image.network(
                      imageUrl,
                      fit: BoxFit.contain,
                      errorBuilder: (c, e, s) => Container(
                        height: 150,
                        color: Colors.grey[200],
                        child: const Center(
                          child: Icon(Icons.broken_image,
                              size: 50, color: Colors.grey),
                        ),
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    top: 8,
                    end: 8,
                    child: Material(
                      color: Colors.black45,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => Navigator.pop(ctx),
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child:
                              Icon(Icons.close, size: 18, color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            Padding(
              padding: hasImage
                  ? const EdgeInsets.fromLTRB(14, 12, 14, 14)
                  : const EdgeInsets.all(20),
              child: Column(
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: hasImage ? 16 : 18,
                      color: Constants.primaryColor,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: hasImage ? 6 : 10),
                  Text(
                    body,
                    textAlign: TextAlign.center,
                    maxLines: hasImage ? 3 : null,
                    overflow: hasImage ? TextOverflow.ellipsis : null,
                    style: TextStyle(
                        color: Colors.grey[700], fontSize: hasImage ? 13 : 14),
                  ),
                  SizedBox(height: hasImage ? 12 : 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Constants.primaryColor,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        padding: EdgeInsets.symmetric(
                            vertical: hasImage ? 10 : 12),
                      ),
                      child: Text(
                        webText(context, 'إغلاق', 'Close'),
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
        return Dialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          clipBehavior: Clip.antiAlias,
          insetPadding: hasImage
              ? const EdgeInsets.symmetric(horizontal: 24, vertical: 16)
              : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
          child: hasImage
              ? ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: SingleChildScrollView(child: content),
                )
              : content,
        );
      },
    );
  }
}

class PushNotificationResult {
  const PushNotificationResult({
    required this.success,
    this.message,
  });

  final bool success;
  final String? message;
}
