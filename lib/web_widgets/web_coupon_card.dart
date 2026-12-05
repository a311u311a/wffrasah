import 'dart:async';

import 'package:flutter/material.dart';
import 'web_network_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants.dart';
import '../models/coupon.dart';
import '../services/analytics_service.dart';
import '../widgets/coupon_details.dart';
import 'web_i18n.dart';

class WebCouponCard extends StatefulWidget {
  final Coupon coupon;
  final String? storeName;
  final bool compact;

  const WebCouponCard({
    super.key,
    required this.coupon,
    this.storeName,
    this.compact = false,
  });

  @override
  State<WebCouponCard> createState() => _WebCouponCardState();
}

class _WebCouponCardState extends State<WebCouponCard> {
  bool _hovered = false;
  bool _isFollowing = false;
  bool _followBusy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadFollowState());
  }

  String get _storeName {
    final name =
        couponStoreName(context, widget.coupon, widget.coupon.storeName);
    if (name.isNotEmpty) return name;
    final fallback = widget.storeName?.trim() ?? '';
    if (fallback.isNotEmpty) return fallback;
    return widget.coupon.name;
  }

  String get _imageUrl {
    final storeImage = widget.coupon.storeImage.trim();
    if (storeImage.isNotEmpty) return storeImage;
    return widget.coupon.image;
  }

  String get _discountLabel {
    return widget.coupon.discountPercent?.trim() ?? '';
  }

  String get _ticketTitle {
    switch (widget.coupon.couponType) {
      case 'cashback':
        return 'رصيد';
      case 'offer':
        return 'عرض';
      case 'free_shipping':
        return 'شحن مجانًا';
      case 'extra_discount':
        return 'خصم إضافي';
      default:
        return 'كوبون';
    }
  }

  Future<void> _copyCode() async {
    final code = widget.coupon.code.trim();
    if (code.isEmpty) return;

    await Clipboard.setData(ClipboardData(text: code));
    unawaited(_recordUsage('copy'));
    unawaited(AnalyticsService.trackEvent(
      eventType: 'coupon_copy',
      itemType: 'coupon',
      itemId: widget.coupon.id,
      storeId: widget.coupon.storeId,
    ));
    HapticFeedback.lightImpact();
  }

  Future<void> _shareCoupon() async {
    await SharePlus.instance.share(
      ShareParams(text: couponShareText(context, widget.coupon, _storeName)),
    );
    await _recordUsage('share');
  }

  Future<void> _visitStore() async {
    final raw = widget.coupon.web.trim();
    if (raw.isEmpty) return;

    Uri? uri = Uri.tryParse(raw);
    if (uri == null) return;
    if (!uri.hasScheme) uri = Uri.tryParse('https://$raw');
    if (uri == null) return;

    if (await canLaunchUrl(uri)) {
      // لا ننتظر التسجيل: المتصفح يمنع فتح المتجر إذا تأخر عن الضغطة.
      unawaited(_recordUsage('shop_now'));
      unawaited(AnalyticsService.trackEvent(
        eventType: 'store_click',
        itemType: 'coupon',
        itemId: widget.coupon.id,
        storeId: widget.coupon.storeId,
      ));
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _recordUsage(String eventType) async {
    final sb = Supabase.instance.client;
    final userId = sb.auth.currentUser?.id;
    try {
      await sb.from('coupon_usage_events').insert({
        'coupon_id': widget.coupon.id,
        'user_id': userId,
        'event_type': eventType,
      });
      await sb.from('coupons').update({
        'last_used_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', widget.coupon.id);
    } catch (_) {}
  }

  Future<void> _loadFollowState() async {
    final sb = Supabase.instance.client;
    final userId = sb.auth.currentUser?.id;
    if (userId == null || widget.coupon.storeId.trim().isEmpty) return;

    try {
      final row = await sb
          .from('store_follows')
          .select('id')
          .eq('user_id', userId)
          .eq('store_id', widget.coupon.storeId)
          .maybeSingle();
      if (mounted) setState(() => _isFollowing = row != null);
    } catch (_) {}
  }

  Future<bool?> _toggleFollow(BuildContext context) async {
    if (_followBusy) return _isFollowing;
    final sb = Supabase.instance.client;
    final user = sb.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(webText(context, 'سجل الدخول أولاً لمتابعة المتجر',
                'Sign in to follow this store'))),
      );
      return null;
    }
    if (widget.coupon.storeId.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(webText(context, 'لا يمكن متابعة متجر غير معروف',
                "This store can't be followed"))),
      );
      return null;
    }

    setState(() => _followBusy = true);
    try {
      if (_isFollowing) {
        await sb
            .from('store_follows')
            .delete()
            .eq('user_id', user.id)
            .eq('store_id', widget.coupon.storeId);
      } else {
        await sb.from('store_follows').insert({
          'user_id': user.id,
          'store_id': widget.coupon.storeId,
        });
      }
      final newValue = !_isFollowing;
      if (mounted) setState(() => _isFollowing = newValue);
      return newValue;
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        if (mounted) setState(() => _isFollowing = true);
        return true;
      }
      if (!context.mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(webText(
                context,
                'تعذر تحديث متابعة المتجر: ${e.message}',
                "Couldn't update following: ${e.message}"))),
      );
      return null;
    } catch (e) {
      if (!context.mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(webText(context, 'تعذر تحديث متابعة المتجر: $e',
                "Couldn't update following: $e"))),
      );
      return null;
    } finally {
      if (mounted) setState(() => _followBusy = false);
    }
  }

  void _openDetails() {
    showCouponDetails(
      context,
      CouponDetails(
        coupon: widget.coupon,
        storeName: _storeName,
        storeLogo: _imageUrl.trim().isEmpty
            ? Icon(Icons.store_rounded, color: Constants.primaryColor)
            : WebNetworkImage(
                _imageUrl,
                fit: BoxFit.contain,
                error: (_) =>
                    Icon(Icons.store_rounded, color: Constants.primaryColor),
              ),
        offerImage: WebNetworkImage(widget.coupon.image, fit: BoxFit.contain),
        isFollowing: _isFollowing,
        onCopy: _copyCode,
        onShop: _visitStore,
        onShare: _shareCoupon,
        onToggleFollow: () => _toggleFollow(context),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final description = couponDescription(context, widget.coupon);
    final cardHeight = widget.compact ? 136.0 : 156.0;
    final contentPadding = widget.compact
        ? const EdgeInsetsDirectional.fromSTEB(14, 12, 138, 12)
        : const EdgeInsetsDirectional.fromSTEB(16, 16, 144, 16);
    final logoSize = widget.compact ? 58.0 : 66.0;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: cardHeight,
        transform: Matrix4.translationValues(0, _hovered ? -4 : 0, 0),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFEDE9FE)),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF6D5DF6)
                  .withValues(alpha: _hovered ? 0.16 : 0.08),
              blurRadius: _hovered ? 24 : 14,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _openDetails,
            borderRadius: BorderRadius.circular(10),
            child: Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                Padding(
                  padding: contentPadding,
                  child: Row(
                    children: [
                      _StoreImage(imageUrl: _imageUrl, size: logoSize),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _storeName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Tajawal',
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF25213B),
                                height: 1.15,
                              ),
                            ),
                            if (description.isNotEmpty)
                              const SizedBox(height: 8),
                            if (description.isNotEmpty)
                              Text(
                                description,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'Tajawal',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF7B7492),
                                  height: 1.25,
                                ),
                              )
                            else
                              const SizedBox.shrink(),
                          ],
                        ),
                      ),
                      Icon(
                        webIsArabic(context)
                            ? Icons.chevron_left_rounded
                            : Icons.chevron_right_rounded,
                        color: Constants.primaryColor.withValues(alpha: 0.55),
                        size: 28,
                      ),
                    ],
                  ),
                ),
                PositionedDirectional(
                  end: 12,
                  top: 12,
                  bottom: 12,
                  child: Center(
                    child: _DiscountRibbon(
                      title: _ticketTitle,
                      value: _discountLabel,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StoreImage extends StatelessWidget {
  final String imageUrl;
  final double size;

  const _StoreImage({
    required this.imageUrl,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: size,
        height: size,
        color: Constants.primaryColor.withValues(alpha: 0.07),
        child: imageUrl.trim().isEmpty
            ? Icon(Icons.store_rounded, color: Constants.primaryColor)
            : WebNetworkImage(
                imageUrl,
                fit: BoxFit.contain,
                error: (context) =>
                    Icon(Icons.store_rounded, color: Constants.primaryColor),
              ),
      ),
    );
  }
}

class _DiscountRibbon extends StatelessWidget {
  final String title;
  final String value;

  const _DiscountRibbon({
    required this.title,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _TicketBadgePainter(),
      child: SizedBox(
        width: 118,
        height: 108,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final separatorY = constraints.maxHeight * 0.68;

            return Stack(
              children: [
                Positioned(
                  left: 13,
                  right: 13,
                  top: 12,
                  height: separatorY - 16,
                  child: Center(
                    child: Text(
                      couponBadgeText(context, title),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontFamily: 'Tajawal',
                        fontSize: couponBadgeText(context, title).length > 6 ||
                                title.length > 4
                            ? 12
                            : 16,
                        fontWeight: FontWeight.w800,
                        height: 1,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  top: separatorY + 5,
                  bottom: 8,
                  child: Center(
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            if (title == 'خصم إضافي') ...[
                              Transform.translate(
                                offset: const Offset(0, -2),
                                child: SvgPicture.asset(
                                  'assets/icon/Saudi_Riyal_Symbol-2.svg',
                                  width: 30,
                                  height: 35,
                                  colorFilter: const ColorFilter.mode(
                                    Colors.white,
                                    BlendMode.srcIn,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            if (title == 'شحن مجانًا')
                              const Icon(Icons.local_shipping_rounded,
                                  color: Colors.white, size: 22)
                            else
                              Transform.translate(
                                offset: title == 'خصم إضافي'
                                    ? const Offset(0, 2)
                                    : Offset.zero,
                                child: Text(
                                  value,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontFamily: 'Tajawal',
                                    fontSize: 38,
                                    fontWeight: FontWeight.w900,
                                    height: 1,
                                  ),
                                ),
                              ),
                            if (title != 'عرض' &&
                                title != 'خصم إضافي' &&
                                title != 'شحن مجانًا')
                              const Text(
                                '%',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontFamily: 'Tajawal',
                                  fontSize: 38,
                                  fontWeight: FontWeight.w900,
                                  height: 1,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _TicketBadgePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);
    final r = RRect.fromRectAndRadius(rect, const Radius.circular(15));
    final paint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFFA78BFA),
          Color(0xFF6D5DF6),
        ],
      ).createShader(rect);

    canvas.drawRRect(r, paint);

    final notchPaint = Paint()..color = Colors.white;
    final borderPaint = Paint()
      ..color = const Color(0xFF7C6BFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    canvas.drawRRect(r.deflate(0.7), borderPaint);

    final dashPaint = Paint()
      ..color = const Color(0xFF5F52DE).withValues(alpha: 0.45)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    const notchRadius = 8.0;
    canvas.drawCircle(Offset(0, size.height * 0.68), notchRadius, notchPaint);
    canvas.drawCircle(
        Offset(size.width, size.height * 0.68), notchRadius, notchPaint);

    const dashWidth = 4.0;
    const dashGap = 5.0;
    final y = size.height * 0.68;
    var x = 17.0;
    while (x < size.width - 17) {
      canvas.drawLine(Offset(x, y), Offset(x + dashWidth, y), dashPaint);
      x += dashWidth + dashGap;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    return false;
  }
}
