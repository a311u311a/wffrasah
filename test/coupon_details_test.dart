import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wffrhasah/models/coupon.dart';
import 'package:wffrhasah/providers/favorites_provider.dart';
import 'package:wffrhasah/widgets/coupon_details.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://details-test.invalid',
      publishableKey: 'test-key',
      authOptions: FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
        localStorage: EmptyLocalStorage(),
      ),
    );
  });

  tearDownAll(() => Supabase.instance.dispose());

  test('time since last use follows Arabic number agreement', () {
    final now = DateTime(2026, 12, 5, 12);
    String ago(Duration d) => couponTimeAgo(now.subtract(d), now: now);
    expect(ago(const Duration(seconds: 5)), 'الآن');
    expect(ago(const Duration(hours: 1)), 'منذ ساعة');
    expect(ago(const Duration(days: 2)), 'منذ يومين');
    expect(ago(const Duration(hours: 5)), 'منذ 5 ساعات');
    expect(ago(const Duration(days: 15)), 'منذ 15 يومًا');
    expect(
      couponTimeAgo(now.subtract(const Duration(hours: 5)),
          now: now, english: true),
      '5 hours ago',
    );
  });

  for (final (type, value, language) in [
    ('coupon', '5 - 20', 'ar'),
    ('cashback', '10', 'en'),
    ('extra_discount', '500', 'ar'),
    ('free_shipping', null, 'en'),
    ('offer', null, 'ar'),
  ]) {
    testWidgets('$type fits a small phone, then copies and opens the store',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(340, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final calls = <String>[];
      final coupon = Coupon.fromSupabase({
        'id': '1',
        'store_id': 's',
        'code': 'F-WQJR14R4-LONG-CODE-2026',
        'description_ar': 'خصم على جميع المنتجات ' * 7,
        'store_name_en': 'A store with a very long name that wraps',
        'terms_ar': 'لا يشمل المنتجات المخفضة',
        'web': 'https://example.com',
        'coupon_type': type,
        'discount_percent': value,
        'last_used_at': '2026-08-13T19:53:44Z',
      }, 'ar');

      await tester.pumpWidget(ChangeNotifierProvider(
        create: (_) => FavoriteProvider(),
        child: MaterialApp(
          locale: Locale(language),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showCouponDetails(
                  context,
                  CouponDetails(
                    coupon: coupon,
                    storeName: 'متجر باسم طويل جدًا لا يتسع في سطر واحد',
                    storeLogo: const SizedBox.expand(key: Key('logo')),
                    isFollowing: false,
                    onCopy: () async => calls.add('copy'),
                    onShop: () async => calls.add('shop'),
                    onShare: () {},
                    onToggleFollow: () async => null,
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final logo = tester.getCenter(find.byKey(const Key('logo'))).dx;
      final name = tester
          .getCenter(
              find.textContaining(language == 'ar' ? 'متجر باسم' : 'A store'))
          .dx;
      expect(logo, language == 'ar' ? greaterThan(name) : lessThan(name));

      await tester.tap(find.text(language == 'ar'
          ? 'انسخ الكود وافتح المتجر'
          : 'Copy code and open store'));
      await tester.pump();
      expect(calls, ['copy', 'shop']);
      expect(
          find.text(language == 'ar' ? 'تم النسخ' : 'Copied'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 5));
    });
  }
}
