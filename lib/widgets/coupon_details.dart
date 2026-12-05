import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../constants.dart';
import '../models/coupon.dart';
import '../providers/favorites_provider.dart';
import '../utils/expiry.dart';
import '../web_widgets/web_i18n.dart';
import 'savings_calculator.dart';

const _ink = Constants.textColor;
const _muted = Constants.secondaryTextColor;
const _font = Constants.primaryFontFamily;

/// نص البيانات بلغة الواجهة، أو [fallback] إذا لم يُدخل بهذه اللغة.
String _localized(BuildContext context, String ar, String en, String fallback) {
  final text = webText(context, ar, en).trim();
  return text.isEmpty ? fallback.trim() : text;
}

/// وصف عربي داخل الواجهة الإنجليزية يبقى من اليمين لليسار.
TextDirection _directionOf(String text) =>
    RegExp(r'[\u0600-\u06FF]').hasMatch(text)
        ? TextDirection.rtl
        : TextDirection.ltr;

String couponStoreName(BuildContext context, Coupon coupon, String fallback) =>
    _localized(context, coupon.storeNameAr, coupon.storeNameEn, fallback);

String couponDescription(BuildContext context, Coupon coupon) => _localized(
    context, coupon.descriptionAr, coupon.descriptionEn, coupon.description);

/// النص الذي يُرسل عند مشاركة الكوبون، بلغة الواجهة.
String couponShareText(BuildContext context, Coupon coupon, String storeName) {
  final description = couponDescription(context, coupon);
  final code = coupon.code.trim();
  final link = coupon.web.trim();
  return [
    couponStoreName(context, coupon, storeName),
    if (description.isNotEmpty) description,
    if (code.isNotEmpty)
      '${webText(context, 'كود الخصم', 'Coupon code')}: $code',
    if (link.isNotEmpty) '${webText(context, 'الرابط', 'Link')}: $link',
  ].join('\n');
}

/// عنوان شارة البطاقة بلغة الواجهة.
String couponBadgeText(BuildContext context, String title) => webText(
    context,
    title,
    switch (title) {
      'رصيد' || 'رصيد مسترجع' => 'Cashback',
      'عرض' => 'Offer',
      'شحن مجانًا' => 'Free shipping',
      'خصم إضافي' => 'Extra off',
      _ => 'Coupon',
    });

/// يفتح تفاصيل الكوبون: ورقة سفلية على الجوال ونافذة وسط الشاشة على الأكبر.
Future<void> showCouponDetails(BuildContext context, CouponDetails details) {
  if (MediaQuery.sizeOf(context).width >= 600) {
    return showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Constants.radiusXLarge),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: details,
        ),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius:
          BorderRadius.vertical(top: Radius.circular(Constants.radiusXLarge)),
    ),
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: details,
    ),
  );
}

/// محتوى تفاصيل الكوبون، مشترك بين التطبيق والموقع.
class CouponDetails extends StatefulWidget {
  final Coupon coupon;
  final String storeName;

  /// صورة الشعار فقط، والإطار ترسمه هذه الصفحة.
  final Widget storeLogo;

  /// صورة العرض، تظهر لنوع "عرض" فقط.
  final Widget? offerImage;
  final bool isFollowing;
  final Future<void> Function() onCopy;
  final Future<void> Function() onShop;
  final VoidCallback onShare;
  final Future<bool?> Function() onToggleFollow;

  const CouponDetails({
    super.key,
    required this.coupon,
    required this.storeName,
    required this.storeLogo,
    this.offerImage,
    required this.isFollowing,
    required this.onCopy,
    required this.onShop,
    required this.onShare,
    required this.onToggleFollow,
  });

  @override
  State<CouponDetails> createState() => _CouponDetailsState();
}

class _CouponDetailsState extends State<CouponDetails> {
  late bool _isFollowing = widget.isFollowing;
  bool _followBusy = false;
  bool _copied = false;
  bool _showCalculator = false;
  bool _needsSignIn = false;
  Timer? _copiedTimer;

  Coupon get _coupon => widget.coupon;
  bool get _hasCode => _coupon.code.trim().isNotEmpty;
  bool get _hasLink => _coupon.web.trim().isNotEmpty;
  bool get _isOffer => _coupon.couponType == 'offer';

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await widget.onCopy();
    if (!mounted) return;
    setState(() => _copied = true);
    _copiedTimer?.cancel();
    _copiedTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  Future<void> _primaryAction() async {
    if (_hasCode) await _copy();
    if (_hasLink) await widget.onShop();
  }

  /// رسائل الشاشة الخلفية لا تُرى من هنا، فننبّه الزائر داخل التفاصيل.
  bool _requireSignIn() {
    final signedIn = Supabase.instance.client.auth.currentUser != null;
    if (!signedIn) setState(() => _needsSignIn = true);
    return signedIn;
  }

  Future<void> _toggleFollow() async {
    if (_followBusy || !_requireSignIn()) return;
    setState(() => _followBusy = true);
    final next = await widget.onToggleFollow();
    if (!mounted) return;
    setState(() {
      if (next != null) _isFollowing = next;
      _followBusy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final favorites = context.watch<FavoriteProvider>();
    final isFavorite = favorites.isFavorite(_coupon.id);
    final canCalculate = _coupon.couponType == 'coupon' &&
        (_coupon.discountPercent?.trim().isNotEmpty ?? false);
    final terms =
        _localized(context, _coupon.termsAr, _coupon.termsEn, _coupon.terms);
    final facts = [
      if (_coupon.expiryDate != null)
        '${webText(context, 'صالح حتى', 'Valid until')} ${formatExpiryDay(_coupon.expiryDate!)}',
      if (_coupon.lastUsedAt != null && !_isOffer)
        '${webText(context, 'آخر استخدام', 'Last used')} ${couponTimeAgo(_coupon.lastUsedAt!, english: !webIsArabic(context))}',
    ];

    return Directionality(
      textDirection: webTextDirection(context),
      child: Material(
        color: Colors.white,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: Stack(children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // الشعار والاسم ثابتان، وما تحتهما فقط يتحرك.
                    _buildStore(),
                    if (_needsSignIn)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                        child: Text(
                          webText(
                              context,
                              'سجّل الدخول لحفظ الكوبونات ومتابعة المتاجر',
                              'Sign in to save coupons and follow stores'),
                          textAlign: TextAlign.center,
                          style: _text(14, bold: true, color: _ink),
                        ),
                      ),
                    Flexible(
                        child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_isOffer && widget.offerImage != null) ...[
                            ClipRRect(
                              borderRadius:
                                  BorderRadius.circular(Constants.radiusCard),
                              child: SizedBox(
                                  height: 200, child: widget.offerImage),
                            ),
                            const SizedBox(height: 16),
                          ],
                          _Deal(
                            coupon: _coupon,
                            copied: _copied,
                            onCopy: _hasCode ? _copy : null,
                          ),
                          if (facts.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 20,
                              runSpacing: 4,
                              children: [
                                for (final fact in facts)
                                  Text(fact, style: _text(13, color: _muted)),
                              ],
                            ),
                          ],
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: _ActionButton(
                                  label: isFavorite
                                      ? webText(
                                          context, 'في المفضلة', 'In favorites')
                                      : webText(
                                          context, 'المفضلة', 'Favorites'),
                                  icon: isFavorite
                                      ? Icons.hotel_class_rounded
                                      : Icons.hotel_class_outlined,
                                  selected: isFavorite,
                                  onTap: () {
                                    if (_requireSignIn()) {
                                      favorites.toggleFavorite(
                                          _coupon, context);
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _ActionButton(
                                  label: webText(context, 'مشاركة', 'Share'),
                                  icon: Icons.ios_share_rounded,
                                  onTap: widget.onShare,
                                ),
                              ),
                            ],
                          ),
                          if (terms.isNotEmpty) ...[
                            const SizedBox(height: 20),
                            Text(
                                webText(
                                    context, 'شروط الاستخدام', 'Terms of use'),
                                style: _text(16, bold: true, color: _ink)),
                            const SizedBox(height: 6),
                            Text(
                              terms,
                              textDirection: _directionOf(terms),
                              style: _text(15, color: _muted, height: 1.6),
                            ),
                          ],
                          if (canCalculate) ...[
                            const SizedBox(height: 12),
                            if (_showCalculator)
                              SavingsCalculator(
                                discountPercent: _coupon.discountPercent,
                                couponType: _coupon.couponType,
                              )
                            else
                              Center(
                                child: TextButton.icon(
                                  onPressed: () =>
                                      setState(() => _showCalculator = true),
                                  style: TextButton.styleFrom(
                                    foregroundColor: _ink,
                                    minimumSize: const Size(0, 48),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16),
                                    textStyle: _text(15, bold: true),
                                  ),
                                  icon: const Icon(Icons.calculate_outlined),
                                  label: Text(webText(context, 'احسب كم توفّر',
                                      'Calculate your savings')),
                                ),
                              ),
                          ],
                          if (!_isOffer) ...[
                            const Divider(
                                height: 28, color: Constants.borderColor),
                            _StatusFeedback(couponId: _coupon.id),
                          ],
                        ],
                      ),
                    )),
                  ],
                ),
                PositionedDirectional(top: 4, end: 8, child: _buildClose()),
              ]),
            ),
            if (_hasCode || _hasLink) _buildPrimaryButton(),
          ],
        ),
      ),
    );
  }

  /// الشعار، وبجانبه الاسم وزر المتابعة.
  Widget _buildStore() {
    final radius = BorderRadius.circular(20);
    return Padding(
      // الفراغ العلوي يترك مكانًا لزر الإغلاق فوق زر المتابعة.
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 16),
      child: Row(
        children: [
          // إطار مربع موحّد: الصورة المربعة تملؤه والعريضة تظهر كاملة داخله.
          Container(
            width: 100,
            height: 100,
            foregroundDecoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: Constants.borderColor),
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: widget.storeLogo,
            ),
          ),
          const SizedBox(width: 14),
          // الاسم في منتصف الشعار، ويصغر إذا كان طويلًا ليتسع.
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 190),
                child: Semantics(
                  header: true,
                  child: Text(
                    couponStoreName(context, _coupon, widget.storeName),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _text(25, bold: true, color: _ink, height: 1.3),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 110),
            child: _buildFollow(),
          ),
        ],
      ),
    );
  }

  /// بنفسجي فاتح قبل المتابعة، وممتلئ بلون التطبيق مع علامة صح بعدها.
  Widget _buildFollow() {
    final color = _isFollowing ? Colors.white : _ink;
    final background =
        _isFollowing ? Constants.primaryColor : Constants.primaryLightColor;
    return Semantics(
      selected: _isFollowing,
      child: TextButton(
        onPressed: _followBusy ? null : _toggleFollow,
        style: TextButton.styleFrom(
          backgroundColor: background,
          foregroundColor: color,
          disabledBackgroundColor: background,
          disabledForegroundColor: color,
          minimumSize: const Size(0, 36),
          padding: const EdgeInsetsDirectional.only(start: 8, end: 12),
          tapTargetSize: MaterialTapTargetSize.padded,
          visualDensity: VisualDensity.standard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Constants.radiusSmall),
          ),
          textStyle: _text(14, bold: true),
        ),
        // يصغر المحتوى بدل أن يخرج عن الزر في الشاشات الضيقة.
        child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(_isFollowing ? Icons.check_rounded : Icons.add_rounded,
                    size: 18),
                const SizedBox(width: 4),
                Text(_isFollowing
                    ? webText(context, 'تتابعه', 'Following')
                    : webText(context, 'متابعة', 'Follow')),
              ],
            )),
      ),
    );
  }

  Widget _buildClose() {
    return IconButton(
      tooltip: webText(context, 'إغلاق', 'Close'),
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      style: IconButton.styleFrom(backgroundColor: Colors.white),
      onPressed: () => Navigator.pop(context),
      icon: const Icon(Icons.close_rounded, color: _muted),
    );
  }

  Widget _buildPrimaryButton() {
    final label = !_hasLink
        ? (_copied
            ? webText(context, 'تم نسخ الكود', 'Code copied')
            : webText(context, 'نسخ الكود', 'Copy code'))
        : (_hasCode
            ? webText(
                context, 'انسخ الكود وافتح المتجر', 'Copy code and open store')
            : webText(context, 'افتح المتجر', 'Open store'));
    final radius = BorderRadius.circular(Constants.radiusCard);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(colors: [Constants.primaryColor, _ink]),
            boxShadow: [
              BoxShadow(
                color: _ink.withValues(alpha: 0.28),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: FilledButton(
            onPressed: _primaryAction,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: Colors.white,
              shadowColor: Colors.transparent,
              minimumSize: const Size.fromHeight(58),
              shape: RoundedRectangleBorder(borderRadius: radius),
              textStyle: _text(18, bold: true),
            ),
            child: Text(label),
          ),
        ),
      ),
    );
  }
}

TextStyle _text(
  double size, {
  bool bold = false,
  Color? color,
  double? height,
}) {
  return TextStyle(
    fontFamily: _font,
    fontSize: size,
    fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
    color: color,
    height: height,
  );
}

/// "منذ ..." بصيغة العدد العربية الصحيحة.
String couponTimeAgo(DateTime value, {DateTime? now, bool english = false}) {
  final diff = (now ?? DateTime.now()).difference(value);
  if (english) {
    if (diff.inMinutes < 1) return 'just now';
    final (count, unit) = diff.inHours < 1
        ? (diff.inMinutes, 'minute')
        : diff.inDays < 1
            ? (diff.inHours, 'hour')
            : (diff.inDays, 'day');
    return '$count $unit${count == 1 ? '' : 's'} ago';
  }
  if (diff.inMinutes < 1) return 'الآن';
  final (count, one, two, few, many) = diff.inHours < 1
      ? (diff.inMinutes, 'دقيقة', 'دقيقتين', 'دقائق', 'دقيقة')
      : diff.inDays < 1
          ? (diff.inHours, 'ساعة', 'ساعتين', 'ساعات', 'ساعة')
          : (diff.inDays, 'يوم', 'يومين', 'أيام', 'يومًا');
  if (count == 1) return 'منذ $one';
  if (count == 2) return 'منذ $two';
  final rest = count % 100;
  return 'منذ $count ${rest >= 3 && rest <= 10 ? few : many}';
}

/// قيمة الخصم ثم الوصف ثم الكود، موسّطة على خلفية الصفحة.
class _Deal extends StatelessWidget {
  final Coupon coupon;
  final bool copied;
  final VoidCallback? onCopy;

  const _Deal({
    required this.coupon,
    required this.copied,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final description = couponDescription(context, coupon);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: BoxDecoration(
            color: Constants.primaryLightColor,
            borderRadius: BorderRadius.circular(Constants.radiusLarge),
            border: Border.all(color: Constants.borderColor),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: _buildValue(context),
          ),
        ),
        if (description.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            description,
            textDirection: _directionOf(description),
            textAlign: TextAlign.center,
            style: _text(14, color: _muted, height: 1.7),
          ),
        ],
        if (onCopy != null) ...[
          const SizedBox(height: 24),
          _buildCode(context),
        ],
      ],
    );
  }

  /// بطاقة واحدة: الكود بعرضها كاملًا، وشريط النسخ ملتصق أسفله.
  Widget _buildCode(BuildContext context) {
    final color = copied ? Constants.successColor : Constants.primaryColor;
    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Constants.radiusLarge),
        side: BorderSide(color: color, width: 1.6),
      ),
      child: InkWell(
        onTap: onCopy,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  coupon.code.trim(),
                  textDirection: TextDirection.ltr,
                  style: _text(27, bold: true, color: _ink)
                      .copyWith(letterSpacing: 4),
                ),
              ),
            ),
            Ink(
              color: color,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    copied ? Icons.check_rounded : Icons.copy_rounded,
                    size: 20,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      copied
                          ? webText(context, 'تم النسخ', 'Copied')
                          : webText(context, 'انسخ الكود', 'Copy code'),
                      style: _text(15, bold: true, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildValue(BuildContext context) {
    final type = coupon.couponType;
    final value = (coupon.discountPercent ?? '')
        .trim()
        .replaceFirst(RegExp(r'\.0+$'), '');

    if (value.isEmpty || !Coupon.hasDiscountValue(type)) {
      final (icon, label) = switch (type) {
        'free_shipping' => (
            Icons.local_shipping_rounded,
            webText(context, 'شحن مجاني', 'Free shipping'),
          ),
        'cashback' => (
            Icons.account_balance_wallet_rounded,
            webText(context, 'رصيد مسترجع', 'Cashback'),
          ),
        'offer' => (
            Icons.local_offer_rounded,
            webText(context, 'عرض خاص', 'Special offer'),
          ),
        'extra_discount' => (
            Icons.local_offer_rounded,
            webText(context, 'خصم إضافي', 'Extra discount'),
          ),
        _ => (
            Icons.local_offer_rounded,
            webText(context, 'خصم', 'Discount'),
          ),
      };
      return Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: Constants.primaryColor,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 30, color: Colors.white),
          ),
          const SizedBox(width: 16),
          _Sheen(
            child: Text(
              label,
              style: _text(34, bold: true, color: _ink, height: 1.3),
            ),
          ),
        ],
      );
    }

    // سطر واحد: "خصم 10%" بالعربية و"10% off" بالإنجليزية.
    final isAmount = type == 'extra_discount';
    final isArabic = webIsArabic(context);

    // حروف الخط وأرقامه أعلى من منتصف سطرها بقدر مختلف، فننزل كلًا منها
    // حتى تقع الكلمة في منتصف ارتفاع الرقم.
    Widget word(String text) => Transform.translate(
          offset: const Offset(0, 4),
          child: Text(
            text,
            style: _text(34, bold: true, color: _ink, height: 1),
          ),
        );
    final label = word(switch (type) {
      'cashback' => webText(context, 'رصيد مسترجع', 'cashback'),
      'extra_discount' => webText(context, 'خصم إضافي', 'SAR off'),
      _ => webText(context, 'خصم', 'off'),
    });

    return Row(
      children: [
        if (isArabic) ...[label, const SizedBox(width: 12)],
        Transform.translate(
          offset: const Offset(0, 11),
          child: _Sheen(
            child: Text(
              isAmount ? value : '$value%',
              textDirection: TextDirection.ltr,
              style: _text(68, bold: true, color: _ink, height: 1),
            ),
          ),
        ),
        if (!isArabic) ...[const SizedBox(width: 12), label],
        if (isArabic && isAmount) ...[const SizedBox(width: 10), word('ريال')],
      ],
    );
  }
}

/// لمعة تمر على الخصم مرة واحدة عند فتح الصفحة.
class _Sheen extends StatelessWidget {
  final Widget child;

  const _Sheen({required this.child});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 3, end: -3),
      duration: const Duration(milliseconds: 1400),
      curve: Curves.easeInOut,
      builder: (context, x, child) => ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (bounds) => LinearGradient(
          begin: Alignment(x - 0.5, -0.4),
          end: Alignment(x + 0.5, 0.4),
          colors: [_ink, Constants.primaryColor, _ink],
        ).createShader(bounds),
        child: child,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: child,
      ),
    );
  }
}

/// زر المفضلة أو المشاركة، ويمتلئ بلون التطبيق عند تفعيله.
class _ActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  const _ActionButton({
    required this.label,
    required this.icon,
    this.selected = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? Constants.primaryColor : Constants.primaryLightColor,
        borderRadius: BorderRadius.circular(Constants.radiusMedium),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon,
                    size: 22,
                    color: selected ? Colors.white : Constants.primaryColor),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _text(15,
                        bold: true, color: selected ? Colors.white : _ink),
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

/// سؤال ما بعد الاستخدام. لا توجد إجابة مختارة مسبقًا حتى يُسجَّل رأي المستخدم.
class _StatusFeedback extends StatefulWidget {
  final String couponId;

  const _StatusFeedback({required this.couponId});

  @override
  State<_StatusFeedback> createState() => _StatusFeedbackState();
}

class _StatusFeedbackState extends State<_StatusFeedback> {
  bool _busy = false;
  bool _sent = false;
  bool _failed = false;

  Future<void> _submit(bool working) async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await _save(working);
      if (mounted) setState(() => _sent = true);
    } catch (error) {
      debugPrint('Coupon status report failed: $error');
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save(bool working) async {
    final sb = Supabase.instance.client;
    final userId = sb.auth.currentUser?.id;
    try {
      await sb.from('coupon_status_reports').insert({
        'coupon_id': widget.couponId,
        'user_id': userId,
        'status': working ? 'working' : 'not_working',
      });
    } catch (error) {
      debugPrint(
          'coupon_status_reports insert failed, using analytics_events: $error');
      await sb.from('analytics_events').insert({
        'event_type':
            working ? 'coupon_status_working' : 'coupon_status_not_working',
        'item_type': 'coupon',
        'item_id': widget.couponId,
        'user_id': userId,
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_sent) {
      return SizedBox(
        height: 48,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
              webText(context, 'شكرًا، وصلنا رأيك', 'Thanks for your feedback'),
              style: _text(15, bold: true, color: _ink)),
        ),
      );
    }
    return Row(
      children: [
        Expanded(
          child: Text(
            _failed
                ? webText(context, 'لم يُرسل رأيك، حاول مرة أخرى',
                    "Your feedback wasn't sent. Try again")
                : webText(
                    context, 'هل اشتغل معك الكوبون؟', 'Did this coupon work?'),
            style: _text(15, bold: true, color: _ink),
          ),
        ),
        for (final (label, working) in [
          (webText(context, 'نعم', 'Yes'), true),
          (webText(context, 'لا', 'No'), false)
        ]) ...[
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: _busy ? null : () => _submit(working),
            style: OutlinedButton.styleFrom(
              foregroundColor: _ink,
              minimumSize: const Size(60, 48),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              side: const BorderSide(color: Constants.borderColor),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(Constants.radiusButton),
              ),
              textStyle: _text(15, bold: true),
            ),
            child: Text(label),
          ),
        ],
      ],
    );
  }
}
