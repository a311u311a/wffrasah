import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants.dart';
import '../models/coupon.dart';
import '../services/analytics_service.dart';
import '../services/cashback_service.dart';
import 'cashback_activated_sheet.dart';
import 'coupon_details.dart';
import '../web_widgets/web_i18n.dart';

// بطاقة الكوبون الرئيسية: تعرض بيانات الكوبون المختصرة داخل القائمة.
// عند الضغط عليها يتم فتح شاشة التفاصيل الكاملة للكوبون.
class CouponCard extends StatefulWidget {
  final Coupon coupon;
  final EdgeInsetsGeometry? margin;
  final String? storeName;
  final double? height;

  const CouponCard({
    super.key,
    required this.coupon,
    this.margin,
    this.storeName,
    this.height,
  });

  @override
  State<CouponCard> createState() => _CouponCardState();
}

// حالة بطاقة الكوبون: تتولى منطق النسخ، المشاركة، متابعة المتجر،
// تسجيل الاستخدام، وتحديد اسم الصورة والخصم المناسب لكل كوبون.
class _CouponCardState extends State<CouponCard> {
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

  String get _cardImageUrl {
    final isOffer = widget.coupon.couponType == 'offer' ||
        widget.coupon.couponType == 'عرض';

    if (isOffer) {
      final storeImage = widget.coupon.storeImage.trim();
      if (storeImage.isNotEmpty) return storeImage;
      return widget.coupon.image;
    }

    final storeImage = widget.coupon.storeImage.trim();
    if (storeImage.isNotEmpty) return storeImage;
    return widget.coupon.image;
  }

  String get _detailsImageUrl {
    final offerImage = widget.coupon.image.trim();
    if (offerImage.isNotEmpty) return offerImage;

    final storeImage = widget.coupon.storeImage.trim();
    if (storeImage.isNotEmpty) return storeImage;
    return '';
  }

  String get _discountLabel {
    return widget.coupon.discountPercent?.trim() ?? '';
  }

  String get _ticketTitle {
    switch (widget.coupon.couponType) {
      case 'cashback':
        return 'رصيد مسترجع';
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
      // الكاش باك: إذا المتجر مفعّل، نضيف subid للرابط ونبلغ المستخدم قبل التحويل.
      final visit = await CashbackService.prepareVisit(
        uri: uri,
        storeId: widget.coupon.storeId,
        couponId: widget.coupon.id,
      );
      if (visit.enabled && mounted) {
        final go = await showCashbackActivatedSheet(context, visit);
        if (go != true) return;
      }
      // لا ننتظر التسجيل: المتصفح يمنع فتح المتجر إذا تأخر عن الضغطة.
      unawaited(_recordUsage('shop_now'));
      unawaited(AnalyticsService.trackEvent(
        eventType: 'store_click',
        itemType: 'coupon',
        itemId: widget.coupon.id,
        storeId: widget.coupon.storeId,
      ));
      await launchUrl(visit.uri, mode: LaunchMode.externalApplication);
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
    } catch (_) {
      // Usage tracking should not block shopping, sharing, or copying.
    }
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
        storeLogo: _cardImageUrl.trim().isEmpty
            ? Icon(Icons.store_rounded, color: Constants.primaryColor)
            : CachedNetworkImage(
                imageUrl: _cardImageUrl,
                fit: BoxFit.contain,
                errorWidget: (_, __, ___) =>
                    Icon(Icons.store_rounded, color: Constants.primaryColor),
              ),
        offerImage: _detailsImageUrl.isEmpty
            ? null
            : CachedNetworkImage(
                imageUrl: _detailsImageUrl,
                fit: BoxFit.contain,
                errorWidget: (_, __, ___) => const SizedBox.shrink(),
              ),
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
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.0,
      child: Container(
        margin: widget.margin ??
            const EdgeInsets.only(top: 7, left: 15, right: 15, bottom: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Constants.primaryColor.withValues(alpha: 0.075),
              blurRadius: 22,
              offset: const Offset(0, 12),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.025),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _openDetails,
            child: Container(
              height: widget.height ?? 124,
              decoration: BoxDecoration(
                border: Border.all(
                  color: Constants.primaryColor.withValues(alpha: 0.22),
                  width: 1.15,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: Padding(
                      padding:
                          const EdgeInsetsDirectional.fromSTEB(14, 14, 112, 14),
                      child: Center(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Container(
                              clipBehavior: Clip.antiAlias,
                              decoration: BoxDecoration(
                                color: Constants.primaryColor
                                    .withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: _StoreImage(
                                  imageUrl: _cardImageUrl, size: 72),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _storeName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: 'Tajawal',
                                      fontSize: 17,
                                      fontWeight: FontWeight.w900,
                                      color: Constants.storeNameColor,
                                      height: 1.15,
                                    ),
                                  ),
                                  if (description.isNotEmpty)
                                    const SizedBox(height: 7),
                                  if (description.isNotEmpty)
                                    Text(
                                      description,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontFamily: 'Tajawal',
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        color: Color(0xFF817A96),
                                        height: 1.35,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    end: 10,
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
      ),
    );
  }
}

// عنصر صورة المتجر: يعرض صورة المتجر أو أيقونة افتراضية إذا كانت الصورة غير موجودة.
class _StoreImage extends StatelessWidget {
  final String imageUrl;
  final double size;

  const _StoreImage({
    required this.imageUrl,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    const radius = 12.0;

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: const Color(0xFF1F1B2D).withValues(alpha: 0.1),
            width: 1.1,
          ),
        ),
        child: imageUrl.trim().isEmpty
            ? Icon(Icons.store_rounded, color: Constants.primaryColor)
            : CachedNetworkImage(
                imageUrl: imageUrl,
                fit: BoxFit.contain,
                errorWidget: (_, __, ___) =>
                    Icon(Icons.store_rounded, color: Constants.primaryColor),
              ),
      ),
    );
  }
}

// شريط الخصم: عرض قيمته بشكل مخصص في هيئة شريط/رداء يبرز النسبة أو القيمة.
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
        width: 82,
        height: 88,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final separatorY = constraints.maxHeight * 0.68;

            return Stack(
              children: [
                Positioned(
                  left: 12,
                  right: 12,
                  top: 5,
                  height: separatorY - 10,
                  child: Center(
                    child: Text(
                      couponBadgeText(context, title),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontFamily: 'Tajawal',
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        height: 1,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 4,
                  right: 4,
                  top: separatorY + 6,
                  bottom: 6,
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
                                  width: 25,
                                  height: 28,
                                  colorFilter: const ColorFilter.mode(
                                    Colors.white,
                                    BlendMode.srcIn,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 7),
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
                                    fontSize: 29,
                                    fontWeight: FontWeight.w900,
                                    height: 1,
                                  ),
                                ),
                              ),
                            if (title != 'عرض' &&
                                title != 'خصم إضافي' &&
                                title != 'شحن مجانًا')
                              const Text(
                                ' %',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontFamily: 'Tajawal',
                                  fontSize: 29,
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

// رسام شارة الخصم: يحافظ على شكل التذكرة مع فصل بصري واضح بين العنوان والقيمة.
class _TicketBadgePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);
    final r = RRect.fromRectAndRadius(rect, const Radius.circular(14));
    final paint = Paint()..color = const Color(0xFF6D5DF6);

    canvas.drawRRect(r, paint);

    final notchPaint = Paint()..color = Colors.white;
    final borderPaint = Paint()
      ..color = const Color(0xFF8B80F8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    canvas.drawRRect(r.deflate(0.7), borderPaint);

    final dashPaint = Paint()
      ..color = const Color.fromARGB(255, 245, 245, 246).withValues(alpha: 0.45)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    const notchRadius = 8.0;
    canvas.drawCircle(Offset(0, size.height * 0.68), notchRadius, notchPaint);
    canvas.drawCircle(
        Offset(size.width, size.height * 0.68), notchRadius, notchPaint);

    const dashWidth = 4.0;
    const dashGap = 5.0;
    final y = size.height * 0.68;
    var x = 16.0;
    while (x < size.width - 16) {
      canvas.drawLine(Offset(x, y), Offset(x + dashWidth, y), dashPaint);
      x += dashWidth + dashGap;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    return false;
  }
}
