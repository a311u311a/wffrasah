import 'package:flutter/material.dart';

import '../constants.dart';
import '../screens/login_signup/widgets/snackbar.dart';
import '../services/notification_service.dart';

/// Opens a preview of the push notification for a coupon. The admin can tweak
/// the title and body, then press "إرسال" to push it to every user.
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
  bool _sending = false;

  String? get _image {
    final url = widget.imageUrl?.trim() ?? '';
    return url.isEmpty ? null : url;
  }

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(
        text: NotificationService.newCouponTitle(widget.storeName));
    _bodyCtrl = TextEditingController(
        text: NotificationService.newCouponBody(widget.description));
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final title = _titleCtrl.text.trim();
    final body = _bodyCtrl.text.trim();
    if (title.isEmpty || body.isEmpty) {
      showSnackBar(context, 'العنوان والنص مطلوبان', isError: true);
      return;
    }

    setState(() => _sending = true);
    final result = await NotificationService.sendPushNotificationDetailed(
      title: title,
      body: body,
      imageUrl: _image,
    );
    if (!mounted) return;
    setState(() => _sending = false);

    if (result.success) {
      Navigator.pop(context);
      showSnackBar(context, 'تم إرسال الإشعار لجميع المستخدمين ✅');
    } else {
      showSnackBar(context, 'فشل الإرسال: ${result.message ?? ''}',
          isError: true);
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
                const SizedBox(height: 18),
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
                Text('سيصل الإشعار لجميع المستخدمين حتى لو كان التطبيق مغلقًا.',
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
          FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: Constants.primaryColor),
            onPressed: _sending ? null : _send,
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
          if (_image != null) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.network(
                _image!,
                height: 140,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
