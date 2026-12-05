import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// نتيجة تجهيز زيارة متجر: الرابط النهائي + هل الكاش باك مفعّل لهذه الزيارة.
class CashbackVisit {
  final Uri uri;
  final bool enabled;
  final double rate;
  final int reviewDays;

  const CashbackVisit({
    required this.uri,
    this.enabled = false,
    this.rate = 0,
    this.reviewDays = 30,
  });
}

class CashbackWallet {
  final double pending;
  final double confirmed;
  final double withdrawn;
  final double available;

  const CashbackWallet({
    this.pending = 0,
    this.confirmed = 0,
    this.withdrawn = 0,
    this.available = 0,
  });

  factory CashbackWallet.fromMap(Map<String, dynamic> m) => CashbackWallet(
        pending: _num(m['pending']),
        confirmed: _num(m['confirmed']),
        withdrawn: _num(m['withdrawn']),
        available: _num(m['available']),
      );
}

class CashbackTransaction {
  final String id;
  final String storeId;
  final String kind; // purchase | bonus | compensation | deduction
  final String status; // pending | confirmed | rejected
  final double amount;
  final double? orderAmount;
  final String? note;
  final DateTime? orderedAt;
  final DateTime? expectedConfirmAt;
  final DateTime createdAt;

  const CashbackTransaction({
    required this.id,
    required this.storeId,
    required this.kind,
    required this.status,
    required this.amount,
    this.orderAmount,
    this.note,
    this.orderedAt,
    this.expectedConfirmAt,
    required this.createdAt,
  });

  factory CashbackTransaction.fromMap(Map<String, dynamic> m) =>
      CashbackTransaction(
        id: m['id'].toString(),
        storeId: (m['store_id'] ?? '').toString(),
        kind: (m['kind'] ?? 'purchase').toString(),
        status: (m['status'] ?? 'pending').toString(),
        amount: _num(m['amount']),
        orderAmount: m['order_amount'] == null ? null : _num(m['order_amount']),
        note: m['note']?.toString(),
        orderedAt: _date(m['ordered_at']),
        expectedConfirmAt: _date(m['expected_confirm_at']),
        createdAt: _date(m['created_at']) ?? DateTime.now(),
      );
}

class CashbackWithdrawal {
  final String id;
  final double amount;
  final String method; // iban | stc_pay
  final String status; // under_review | paid | cancelled
  final DateTime createdAt;

  const CashbackWithdrawal({
    required this.id,
    required this.amount,
    required this.method,
    required this.status,
    required this.createdAt,
  });

  factory CashbackWithdrawal.fromMap(Map<String, dynamic> m) =>
      CashbackWithdrawal(
        id: m['id'].toString(),
        amount: _num(m['amount']),
        method: (m['method'] ?? 'iban').toString(),
        status: (m['status'] ?? 'under_review').toString(),
        createdAt: _date(m['created_at']) ?? DateTime.now(),
      );
}

class CashbackStoreInfo {
  final String storeId;
  final double rate;
  final int reviewDays;
  final String name;
  final String image;
  final String terms;

  const CashbackStoreInfo({
    required this.storeId,
    required this.rate,
    required this.reviewDays,
    required this.name,
    required this.image,
    required this.terms,
  });
}

/// كل منطق الكاش باك في التطبيق:
/// - تجهيز رابط المتجر بـ subid عشان نعرف صاحب الطلب
/// - قراءة المحفظة والحركات والسحوبات
/// - طلب سحب
class CashbackService {
  CashbackService._();

  /// الكاش باك موقوف ومخفي عن المستخدم. اجعلها true لإعادته كما كان.
  static const bool isActive = false;

  static const double minWithdrawal = 50;

  static SupabaseClient get _sb => Supabase.instance.client;

  /// إذا المستخدم مسجّل والمتجر مفعّل فيه الكاش باك:
  /// ننشئ نقرة ونضيف رقمها للرابط كـ subid (Admitad يرجعه لنا مع الطلب).
  /// أي خطأ هنا لا يمنع التسوّق؛ نرجّع الرابط الأصلي.
  static Future<CashbackVisit> prepareVisit({
    required Uri uri,
    required String storeId,
    String? couponId,
  }) async {
    if (!isActive || _sb.auth.currentUser == null || storeId.trim().isEmpty) {
      return CashbackVisit(uri: uri);
    }
    try {
      final res = await _sb.rpc('start_cashback_click', params: {
        'p_store_id': storeId.trim(),
        'p_coupon_id': couponId,
      });
      final data = Map<String, dynamic>.from(res as Map);
      if (data['enabled'] != true || data['click_id'] == null) {
        return CashbackVisit(uri: uri);
      }
      // اسم المعامل يختلف حسب الشبكة: subid (Admitad) أو dp (علي إكسبريس).
      final paramName = (data['subid_param'] ?? 'subid').toString();
      final params = Map<String, List<String>>.from(uri.queryParametersAll)
        ..[paramName] = [data['click_id'].toString()];
      return CashbackVisit(
        uri: uri.replace(queryParameters: params),
        enabled: true,
        rate: _num(data['rate']),
        reviewDays: (data['review_days'] as num?)?.toInt() ?? 30,
      );
    } catch (e) {
      debugPrint('Cashback click failed: $e');
      return CashbackVisit(uri: uri);
    }
  }

  static Future<CashbackWallet> fetchWallet() async {
    if (_sb.auth.currentUser == null) return const CashbackWallet();
    final row = await _sb.from('cashback_wallet').select().maybeSingle();
    return row == null ? const CashbackWallet() : CashbackWallet.fromMap(row);
  }

  static Future<List<CashbackTransaction>> fetchTransactions() async {
    final userId = _sb.auth.currentUser?.id;
    if (userId == null) return const [];
    final rows = await _sb
        .from('cashback_transactions')
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(200);
    return (rows as List)
        .map((r) => CashbackTransaction.fromMap(Map<String, dynamic>.from(r)))
        .toList();
  }

  static Future<List<CashbackWithdrawal>> fetchWithdrawals() async {
    final userId = _sb.auth.currentUser?.id;
    if (userId == null) return const [];
    final rows = await _sb
        .from('cashback_withdrawals')
        .select('id,amount,method,status,created_at')
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(100);
    return (rows as List)
        .map((r) => CashbackWithdrawal.fromMap(Map<String, dynamic>.from(r)))
        .toList();
  }

  /// متاجر الكاش باك مع أسمائها وصورها من جدول stores (الربط بالـ slug).
  static Future<List<CashbackStoreInfo>> fetchCashbackStores(
      String langCode) async {
    final rows = await _sb
        .from('cashback_stores')
        .select('store_id,display_rate,review_days,terms_ar,terms_en')
        .eq('is_enabled', true)
        .order('display_rate', ascending: false);
    final list = (rows as List).cast<Map<String, dynamic>>();
    if (list.isEmpty) return const [];

    final ids = list.map((r) => r['store_id'].toString()).toList();
    final storeRows = await _sb
        .from('stores')
        .select('slug,name,name_ar,name_en,image')
        .inFilter('slug', ids);
    final byId = {
      for (final s in (storeRows as List).cast<Map<String, dynamic>>())
        s['slug'].toString(): s,
    };
    final isAr = langCode == 'ar';

    return list.map((r) {
      final id = r['store_id'].toString();
      final s = byId[id];
      final name = isAr
          ? (s?['name_ar'] ?? s?['name'] ?? id)
          : (s?['name_en'] ?? s?['name'] ?? id);
      return CashbackStoreInfo(
        storeId: id,
        rate: _num(r['display_rate']),
        reviewDays: (r['review_days'] as num?)?.toInt() ?? 30,
        name: name.toString(),
        image: (s?['image'] ?? '').toString(),
        terms: ((isAr ? r['terms_ar'] : r['terms_en']) ?? '').toString(),
      );
    }).toList();
  }

  /// يرجّع null عند النجاح، أو رسالة الخطأ بلغة الواجهة.
  static Future<String?> requestWithdrawal({
    required double amount,
    required String method,
    required String accountName,
    required String accountNumber,
    bool isAr = true,
  }) async {
    try {
      await _sb.rpc('request_cashback_withdrawal', params: {
        'p_amount': amount,
        'p_method': method,
        'p_account_name': accountName,
        'p_account_number': accountNumber,
      });
      return null;
    } on PostgrestException catch (e) {
      final msg = e.message;
      if (msg.contains('below_minimum')) {
        final min = minWithdrawal.toStringAsFixed(0);
        return isAr
            ? 'الحد الأدنى للسحب $min ريال'
            : 'The minimum withdrawal is $min SAR';
      }
      if (msg.contains('insufficient_balance')) {
        return isAr
            ? 'رصيدك المتاح لا يكفي'
            : "Your available balance isn't enough";
      }
      if (msg.contains('missing_account')) {
        return isAr ? 'أكمل بيانات الحساب' : 'Complete the account details';
      }
      if (msg.contains('not_signed_in')) {
        return isAr ? 'سجّل دخولك أولاً' : 'Sign in first';
      }
      return isAr
          ? 'تعذّر إرسال الطلب، حاول لاحقاً'
          : "Couldn't send the request. Try again later";
    } catch (_) {
      return isAr
          ? 'تعذّر إرسال الطلب، حاول لاحقاً'
          : "Couldn't send the request. Try again later";
    }
  }
}

double _num(dynamic v) {
  if (v is num) return v.toDouble();
  return double.tryParse((v ?? '').toString()) ?? 0;
}

DateTime? _date(dynamic v) =>
    v == null ? null : DateTime.tryParse(v.toString())?.toLocal();
