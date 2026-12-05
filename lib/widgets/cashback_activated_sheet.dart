import 'package:flutter/material.dart';

import '../constants.dart';
import '../localization/app_localizations.dart';
import '../services/cashback_service.dart';

/// نافذة «تم تفعيل الكاش باك ✅» قبل التحويل للمتجر.
/// ترجع true إذا ضغط المستخدم «كمّل للمتجر».
Future<bool?> showCashbackActivatedSheet(
    BuildContext context, CashbackVisit visit) {
  final isAr = AppLocalizations.of(context)?.locale.languageCode != 'en';
  final rate = visit.rate.toStringAsFixed(
      visit.rate.truncateToDouble() == visit.rate ? 0 : 1);

  Widget tip(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: Constants.primaryColor),
            const SizedBox(width: 10),
            Expanded(
              child: Text(text,
                  style: const TextStyle(fontFamily: 'Tajawal', fontSize: 14)),
            ),
          ],
        ),
      );

  return showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => Directionality(
      textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(Icons.verified_rounded,
                  size: 48, color: Constants.primaryColor),
              const SizedBox(height: 8),
              Text(
                isAr ? 'تم تفعيل الكاش باك ✅' : 'Cashback activated ✅',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontFamily: 'Tajawal',
                    fontWeight: FontWeight.w900,
                    fontSize: 20),
              ),
              const SizedBox(height: 4),
              Text(
                isAr
                    ? 'يرجع لك حتى $rate٪ من قيمة طلبك'
                    : 'Get up to $rate% of your order back',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontWeight: FontWeight.w800,
                    color: Constants.primaryColor),
              ),
              const SizedBox(height: 18),
              tip(
                  Icons.shopping_cart_outlined,
                  isAr
                      ? 'تأكد إن سلتك فاضية قبل ما تدخل المتجر، وكمّل الطلب في نفس الجلسة.'
                      : 'Make sure your cart is empty and finish the order in this session.'),
              tip(
                  Icons.block_rounded,
                  isAr
                      ? 'لا تستخدم كود خصم من موقع ثاني، عشان ما يضيع الكاش باك.'
                      : 'Don’t use coupon codes from other sites or the cashback may be lost.'),
              tip(
                  Icons.schedule_rounded,
                  isAr
                      ? 'بيظهر طلبك قيد المراجعة خلال 48 ساعة، ويتأكد بعد ${visit.reviewDays} يوم تقريباً.'
                      : 'Shows as pending within 48h, confirmed after ~${visit.reviewDays} days.'),
              tip(
                  Icons.receipt_long_rounded,
                  isAr
                      ? 'الكاش باك يُحسب على سعر المنتجات بدون الضريبة والشحن.'
                      : 'Cashback is calculated on product prices, excluding VAT and shipping.'),
              const SizedBox(height: 8),
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Constants.primaryColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Text(
                    isAr ? 'كمّل للمتجر' : 'Continue to store',
                    style: const TextStyle(
                        fontFamily: 'Tajawal', fontWeight: FontWeight.w900),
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
