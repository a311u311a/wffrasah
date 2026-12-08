import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../constants.dart';
import '../screens/login_signup/widgets/snackbar.dart';
import '../services/notification_service.dart';

/// Opens a preview of the notification for a coupon. The admin can tweak the
/// title, body and image, then either push it to every user ("إرسال") or show
/// it inside the app as an in-app popup ("إرسال داخل التطبيق").
Future<void> showSendCouponNotificationDialog(
  BuildContext context, {
  required String storeName,
  String? description,
  String? imageUrl,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _SendCouponNotificationDialog(
      storeName: storeName,
      description: description,
      imageUrl: imageUrl,
    ),
  );
}

class _SendCouponNotificationDialog extends StatefulWidget {
  const _SendCouponNotificationDialog({
    required this.storeName,
    this.description,
    this.imageUrl,
  });

  final String storeName;
  final String? description;
  final String? imageUrl;

  @override
  State<_SendCouponNotificationDialog> createState() =>
      _SendCouponNotificationDialogState();
}

class _SendCouponNotificationDialogState
    extends State<_SendCouponNotificationDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _bodyCtrl;
  final ImagePicker _picker = ImagePicker();
  bool _sending = false;

  /// Image already online (the coupon's image, or the last uploaded pick).
  String? _imageUrl;

  /// Image picked from the device and not uploaded yet.
  XFile? _pickedFile;
  Uint8List? _pickedBytes;

  bool get _hasImage => _pickedBytes != null || _imageUrl != null;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(
        text: NotificationService.newCouponTitle(widget.storeName));
    _bodyCtrl = TextEditingController(
        text: NotificationService.newCouponBody(widget.description));
    final url = widget.imageUrl?.trim() ?? '';
    _imageUrl = url.isEmpty ? null : url;
  }

  Future<void> _pickImage() async {
    final file =
        await _picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() {
      _pickedFile = file;
      _pickedBytes = bytes;
    });
  }

  void _removeImage() => setState(() {
        _pickedFile = null;
        _pickedBytes = null;
        _imageUrl = null;
      });

  /// Uploads a newly picked image (once) and returns the URL to send.
  Future<String?> _resolveImageUrl() async {
    final file = _pickedFile;
    final bytes = _pickedBytes;
    if (file == null || bytes == null) return _imageUrl;

    final ext = file.name.contains('.') ? file.name.split('.').last : 'jpg';
    final path = 'notifications/${DateTime.now().millisecondsSinceEpoch}.$ext';
    final storage = Supabase.instance.client.storage.from('notifications');
    await storage.uploadBinary(path, bytes);
    final url = storage.getPublicUrl(path);
    _imageUrl = url;
    _pickedFile = null;
    _pickedBytes = null;
    return url;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  Future<void> _send({required bool inApp}) async {
    final title = _titleCtrl.text.trim();
    final body = _bodyCtrl.text.trim();
    if (title.isEmpty || body.isEmpty) {
      showSnackBar(context, 'العنوان والنص مطلوبان', isError: true);
      return;
    }

    setState(() => _sending = true);
    String? error;
    try {
      final imageUrl = await _resolveImageUrl();
      if (inApp) {
        await Supabase.instance.client.from('notifications').insert({
          'title': title,
          'body': body,
          'image_url': imageUrl,
          'is_broadcast': true,
        });
      } else {
        final result = await NotificationService.sendPushNotificationDetailed(
          title: title,
          body: body,
          imageUrl: imageUrl,
        );
        if (!result.success) error = result.message ?? '';
      }
    } catch (e) {
      error = e.toString();
    }
    if (!mounted) return;
    setState(() => _sending = false);

    if (error == null) {
      Navigator.pop(context);
      showSnackBar(
          context,
          inApp
              ? 'تم إرسال الإشعار داخل التطبيق ✅'
              : 'تم إرسال الإشعار لجميع المستخدمين ✅');
    } else {
      showSnackBar(context, 'فشل الإرسال: $error', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('إرسال إشعار',
            style: TextStyle(fontWeight: FontWeight.w800)),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('معاينة',
                    style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[600],
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                _preview(),
                const SizedBox(height: 10),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: _sending ? null : _pickImage,
                      icon: const Icon(Icons.image_outlined, size: 18),
                      label: Text(_hasImage ? 'تغيير الصورة' : 'إضافة صورة'),
                    ),
                    if (_hasImage) ...[
                      const SizedBox(width: 8),
                      TextButton.icon(
                        onPressed: _sending ? null : _removeImage,
                        style: TextButton.styleFrom(
                            foregroundColor: Colors.redAccent),
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text('حذف الصورة'),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text('المقاس المناسب 1080×1920',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                const SizedBox(height: 14),
                TextField(
                  controller: _titleCtrl,
                  enabled: !_sending,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'العنوان',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _bodyCtrl,
                  enabled: !_sending,
                  minLines: 2,
                  maxLines: 4,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'النص',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                    '«إرسال»: إشعار يصل لجميع المستخدمين حتى لو كان التطبيق مغلقًا.\n'
                    '«داخل التطبيق»: نافذة تظهر لمن يفتح التطبيق وتُحفظ في قائمة الإشعارات.',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600])),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _sending ? null : () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          OutlinedButton.icon(
            onPressed: _sending ? null : () => _send(inApp: true),
            icon: const Icon(Icons.phone_android_rounded, size: 18),
            label: const Text('داخل التطبيق'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: Constants.primaryColor),
            onPressed: _sending ? null : () => _send(inApp: false),
            icon: _sending
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.send_rounded, size: 18),
            label: Text(_sending ? 'جارٍ الإرسال…' : 'إرسال'),
          ),
        ],
      ),
    );
  }

  /// Looks like a phone notification banner.
  Widget _preview() {
    final title = _titleCtrl.text.trim();
    final body = _bodyCtrl.text.trim();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey[100],
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: Constants.primaryColor,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Icon(Icons.local_offer_rounded,
                    size: 14, color: Colors.white),
              ),
              const SizedBox(width: 8),
              Text('الآن',
                  style: TextStyle(fontSize: 11, color: Colors.grey[600])),
            ],
          ),
          const SizedBox(height: 8),
          Text(title.isEmpty ? 'العنوان' : title,
              style: const TextStyle(
                  fontWeight: FontWeight.w800, fontSize: 14)),
          const SizedBox(height: 4),
          Text(body.isEmpty ? 'النص' : body,
              style: TextStyle(fontSize: 13, color: Colors.grey[800])),
          if (_hasImage) ...[
            const SizedBox(height: 10),
            // Same 9:16 frame the in-app popup uses (TikTok size 1080x1920).
            Center(
              child: SizedBox(
                width: 180,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: AspectRatio(
                    aspectRatio: 9 / 16,
                    child: _pickedBytes != null
                        ? Image.memory(_pickedBytes!, fit: BoxFit.cover)
                        : Image.network(
                            _imageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) =>
                                Container(color: Colors.grey[200]),
                          ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
