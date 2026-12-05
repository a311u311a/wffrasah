import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../constants.dart';
import '../localization/app_localizations.dart';
import '../services/cashback_service.dart';

/// محفظة الكاش باك: الرصيد (معلق / مؤكد / متاح)، متى يوصلك الكاش باك،
/// متاجر الكاش باك، سجل الحركات، السحوبات، وطلب سحب.
class CashbackWalletScreen extends StatefulWidget {
  const CashbackWalletScreen({super.key});

  @override
  State<CashbackWalletScreen> createState() => _CashbackWalletScreenState();
}

class _WalletData {
  final CashbackWallet wallet;
  final List<CashbackTransaction> transactions;
  final List<CashbackWithdrawal> withdrawals;
  final List<CashbackStoreInfo> stores;

  const _WalletData(
      this.wallet, this.transactions, this.withdrawals, this.stores);
}

class _CashbackWalletScreenState extends State<CashbackWalletScreen> {
  Future<_WalletData>? _future;
  String _lang = 'ar';
  int _tab = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _lang = AppLocalizations.of(context)?.locale.languageCode ?? 'ar';
    _future ??= _load();
  }

  Future<_WalletData> _load() async {
    // كل جزء يُحمّل لوحده: لو فشل واحد (مثلاً المتاجر) ما تنهار الشاشة كلها.
    // والمهلة تمنع الشاشة تعلق على التحميل لو الشبكة بطيئة.
    Future<T> safe<T>(String name, Future<T> f, T fallback) =>
        f.timeout(const Duration(seconds: 15)).catchError((Object e) {
          debugPrint('Cashback wallet: $name failed: $e');
          return fallback;
        });

    final results = await Future.wait<Object>([
      safe<CashbackWallet>(
          'wallet', CashbackService.fetchWallet(), const CashbackWallet()),
      safe<List<CashbackTransaction>>(
          'transactions', CashbackService.fetchTransactions(), const []),
      safe<List<CashbackWithdrawal>>(
          'withdrawals', CashbackService.fetchWithdrawals(), const []),
      safe<List<CashbackStoreInfo>>(
          'stores', CashbackService.fetchCashbackStores(_lang), const []),
    ]);
    return _WalletData(
      results[0] as CashbackWallet,
      results[1] as List<CashbackTransaction>,
      results[2] as List<CashbackWithdrawal>,
      results[3] as List<CashbackStoreInfo>,
    );
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() {
      _future = next;
    });
    await next;
  }

  bool get _isAr => _lang != 'en';

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F7FB),
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          centerTitle: true,
          iconTheme: IconThemeData(color: Constants.primaryColor),
          title: Text(
            _isAr ? 'محفظة الكاش باك' : 'Cashback Wallet',
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontWeight: FontWeight.w900,
              color: Constants.primaryColor,
            ),
          ),
        ),
        body: FutureBuilder<_WalletData>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting &&
                !snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return _ErrorState(isAr: _isAr, onRetry: _refresh);
            }
            final data = snap.data!;
            return RefreshIndicator(
              color: Constants.primaryColor,
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  _BalanceCard(
                    wallet: data.wallet,
                    isAr: _isAr,
                    onWithdraw: () => _openWithdrawSheet(data.wallet),
                  ),
                  const SizedBox(height: 16),
                  _TimelineCard(isAr: _isAr),
                  if (data.stores.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _StoresStrip(stores: data.stores, isAr: _isAr),
                  ],
                  const SizedBox(height: 16),
                  _TabSwitcher(
                    isAr: _isAr,
                    selected: _tab,
                    onChanged: (i) => setState(() {
                      _tab = i;
                    }),
                  ),
                  const SizedBox(height: 10),
                  if (_tab == 0)
                    _TransactionsList(
                      items: data.transactions,
                      isAr: _isAr,
                      storeNames: {
                        for (final st in data.stores) st.storeId: st.name,
                      },
                    )
                  else
                    _WithdrawalsList(items: data.withdrawals, isAr: _isAr),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _openWithdrawSheet(CashbackWallet wallet) async {
    if (wallet.available < CashbackService.minWithdrawal) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_isAr
            ? 'تقدر تسحب لما يوصل رصيدك المتاح ${_money(CashbackService.minWithdrawal)} ريال'
            : 'You can withdraw once your available balance reaches ${_money(CashbackService.minWithdrawal)} SAR'),
      ));
      return;
    }
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Directionality(
        textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
        child: _WithdrawSheet(available: wallet.available, isAr: _isAr),
      ),
    );
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_isAr
            ? 'استلمنا طلب السحب ونراجعه الحين ⏳'
            : 'Withdrawal request received ⏳'),
      ));
      _refresh();
    }
  }
}

String _money(double v) => v.toStringAsFixed(v.truncateToDouble() == v ? 0 : 2);

String _date(DateTime d) =>
    '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';

// ---------------------------------------------------------------------------
// بطاقة الرصيد
// ---------------------------------------------------------------------------
class _BalanceCard extends StatelessWidget {
  final CashbackWallet wallet;
  final bool isAr;
  final VoidCallback onWithdraw;

  const _BalanceCard({
    required this.wallet,
    required this.isAr,
    required this.onWithdraw,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Constants.primaryColor,
            Constants.primaryColor.withValues(alpha: 0.75),
          ],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isAr ? 'الرصيد المتاح للسحب' : 'Available to withdraw',
            style: const TextStyle(
                fontFamily: 'Tajawal', color: Colors.white70, fontSize: 14),
          ),
          const SizedBox(height: 6),
          Text(
            '${_money(wallet.available)} ${isAr ? 'ريال' : 'SAR'}',
            style: const TextStyle(
              fontFamily: 'Tajawal',
              color: Colors.white,
              fontSize: 34,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _MiniStat(
                  icon: Icons.schedule_rounded,
                  label: isAr ? 'قيد المراجعة' : 'Pending',
                  value: wallet.pending,
                  isAr: isAr,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MiniStat(
                  icon: Icons.verified_rounded,
                  label: isAr ? 'إجمالي المؤكد' : 'Total confirmed',
                  value: wallet.confirmed,
                  isAr: isAr,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: onWithdraw,
              icon: const Icon(Icons.account_balance_rounded),
              label: Text(
                isAr ? 'سحب الكاش باك' : 'Withdraw cashback',
                style: const TextStyle(
                    fontFamily: 'Tajawal', fontWeight: FontWeight.w900),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Constants.primaryColor,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final IconData icon;
  final String label;
  final double value;
  final bool isAr;

  const _MiniStat({
    required this.icon,
    required this.label,
    required this.value,
    required this.isAr,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.white, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(
                        fontFamily: 'Tajawal',
                        color: Colors.white70,
                        fontSize: 12)),
                Text('${_money(value)} ${isAr ? 'ريال' : 'SAR'}',
                    style: const TextStyle(
                        fontFamily: 'Tajawal',
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 15)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// متى يوصلك الكاش باك؟
// ---------------------------------------------------------------------------
class _TimelineCard extends StatelessWidget {
  final bool isAr;
  const _TimelineCard({required this.isAr});

  @override
  Widget build(BuildContext context) {
    final steps = isAr
        ? const [
            (
              '1',
              'اطلب من متجر عليه كاش باك',
              'من زر «تسوّق الآن» في وفّرها وسلتك فاضية'
            ),
            ('2', 'يظهر قيد المراجعة', 'خلال 48 ساعة من طلبك تقريباً'),
            (
              '3',
              'يتأكد ويصير متاح للسحب',
              'بعد 14 إلى 60 يوم حسب سياسة المتجر'
            ),
          ]
        : const [
            (
              '1',
              'Order from a cashback store',
              'Via “Shop now” in Wffrha, with an empty cart'
            ),
            ('2', 'It shows as pending', 'Usually within 48 hours'),
            (
              '3',
              'Confirmed & withdrawable',
              'After 14–60 days depending on the store'
            ),
          ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isAr ? 'متى يوصلك الكاش باك؟' : 'When do I get my cashback?',
            style: const TextStyle(
                fontFamily: 'Tajawal',
                fontWeight: FontWeight.w900,
                fontSize: 16),
          ),
          const SizedBox(height: 12),
          for (final s in steps)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor:
                        Constants.primaryColor.withValues(alpha: 0.12),
                    child: Text(s.$1,
                        style: TextStyle(
                            color: Constants.primaryColor,
                            fontWeight: FontWeight.w900)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.$2,
                            style: const TextStyle(
                                fontFamily: 'Tajawal',
                                fontWeight: FontWeight.w800)),
                        Text(s.$3,
                            style: const TextStyle(
                                fontFamily: 'Tajawal',
                                color: Colors.black54,
                                fontSize: 13)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// متاجر الكاش باك
// ---------------------------------------------------------------------------
class _StoresStrip extends StatelessWidget {
  final List<CashbackStoreInfo> stores;
  final bool isAr;
  const _StoresStrip({required this.stores, required this.isAr});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isAr ? 'متاجر الكاش باك 🤑' : 'Cashback stores 🤑',
          style: const TextStyle(
              fontFamily: 'Tajawal', fontWeight: FontWeight.w900, fontSize: 16),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 112,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: stores.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, i) {
              final s = stores[i];
              return Container(
                width: 96,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: s.image.isEmpty
                          ? const SizedBox(
                              width: 44,
                              height: 44,
                              child: Icon(Icons.storefront_rounded))
                          : CachedNetworkImage(
                              imageUrl: s.image,
                              width: 44,
                              height: 44,
                              fit: BoxFit.contain,
                              errorWidget: (_, __, ___) =>
                                  const Icon(Icons.storefront_rounded),
                            ),
                    ),
                    const SizedBox(height: 6),
                    Text(s.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontFamily: 'Tajawal', fontSize: 12)),
                    Text(
                      isAr
                          ? 'حتى ${_money(s.rate)}٪'
                          : 'Up to ${_money(s.rate)}%',
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontWeight: FontWeight.w900,
                        fontSize: 12,
                        color: Constants.primaryColor,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// التبويبات
// ---------------------------------------------------------------------------
class _TabSwitcher extends StatelessWidget {
  final bool isAr;
  final int selected;
  final ValueChanged<int> onChanged;
  const _TabSwitcher(
      {required this.isAr, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget tab(int i, String label) => Expanded(
          child: GestureDetector(
            onTap: () => onChanged(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color:
                    selected == i ? Constants.primaryColor : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Tajawal',
                  fontWeight: FontWeight.w900,
                  color: selected == i ? Colors.white : Colors.black54,
                ),
              ),
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          tab(0, isAr ? 'سجل الكاش باك' : 'Cashback history'),
          tab(1, isAr ? 'السحوبات' : 'Withdrawals'),
        ],
      ),
    );
  }
}

class _TransactionsList extends StatelessWidget {
  final List<CashbackTransaction> items;
  final bool isAr;
  final Map<String, String> storeNames;
  const _TransactionsList({
    required this.items,
    required this.isAr,
    this.storeNames = const {},
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return _Empty(
        isAr: isAr,
        title: isAr ? 'ما عندك أي كاش باك إلى الآن!' : 'No cashback yet!',
        subtitle: isAr
            ? 'اطلب من متجر عليه كاش باك عن طريق وفّرها، وبيظهر طلبك هنا قيد المراجعة.'
            : 'Order from a cashback store through Wffrha and it will show here.',
      );
    }
    return Column(
      children: [
        for (var i = 0; i < items.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Builder(builder: (context) {
              final t = items[i];
              final (label, color) = switch (t.status) {
                'confirmed' => (isAr ? 'مؤكد' : 'Confirmed', Colors.green),
                'rejected' => (isAr ? 'ملغي' : 'Cancelled', Colors.redAccent),
                _ => (isAr ? 'قيد المراجعة' : 'Pending', Colors.orange),
              };
              final title = switch (t.kind) {
                'bonus' => isAr ? 'هدية كاش باك' : 'Cashback gift',
                'compensation' => isAr ? 'تعويض' : 'Compensation',
                'deduction' => isAr ? 'خصم' : 'Deduction',
                _ => isAr
                    ? 'طلب من ${storeNames[t.storeId] ?? t.storeId}'
                    : 'Order at ${storeNames[t.storeId] ?? t.storeId}',
              };
              final sub = <String>[
                _date(t.orderedAt ?? t.createdAt),
                if (t.orderAmount != null && t.orderAmount! > 0)
                  isAr
                      ? 'محسوب على ${_money(t.orderAmount!)} ريال (بدون الضريبة)'
                      : 'On ${_money(t.orderAmount!)} SAR (excl. VAT)',
                if (t.status == 'pending' && t.expectedConfirmAt != null)
                  isAr
                      ? 'متوقع التأكيد ${_date(t.expectedConfirmAt!)}'
                      : 'Expected ${_date(t.expectedConfirmAt!)}',
                if ((t.note ?? '').isNotEmpty) t.note!,
              ].join(' • ');

              return _RowTile(
                title: title,
                subtitle: sub,
                amount:
                    '${t.amount >= 0 ? '+' : ''}${_money(t.amount)} ${isAr ? 'ريال' : 'SAR'}',
                badge: label,
                color: color,
              );
            }),
          ),
      ],
    );
  }
}

class _WithdrawalsList extends StatelessWidget {
  final List<CashbackWithdrawal> items;
  final bool isAr;
  const _WithdrawalsList({required this.items, required this.isAr});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return _Empty(
        isAr: isAr,
        title: isAr ? 'لم تسحب أي كاش باك إلى الآن' : 'No withdrawals yet',
        subtitle: isAr
            ? 'لما يتأكد رصيدك ويوصل ${_money(CashbackService.minWithdrawal)} ريال تقدر تسحبه لحسابك.'
            : 'Once you reach ${_money(CashbackService.minWithdrawal)} SAR confirmed, you can withdraw.',
      );
    }
    return Column(
      children: [
        for (var i = 0; i < items.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Builder(builder: (context) {
              final w = items[i];
              final (label, color) = switch (w.status) {
                'paid' => (isAr ? 'تم التحويل' : 'Paid', Colors.green),
                'cancelled' => (isAr ? 'ملغى' : 'Cancelled', Colors.redAccent),
                _ => (isAr ? 'قيد المراجعة' : 'Under review', Colors.orange),
              };
              final method = w.method == 'stc_pay'
                  ? 'STC Pay'
                  : (isAr ? 'تحويل بنكي (IBAN)' : 'Bank transfer (IBAN)');
              return _RowTile(
                title: isAr ? 'سحب عن طريق $method' : 'Withdrawal via $method',
                subtitle: _date(w.createdAt),
                amount: '-${_money(w.amount)} ${isAr ? 'ريال' : 'SAR'}',
                badge: label,
                color: color,
              );
            }),
          ),
      ],
    );
  }
}

class _RowTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final String amount;
  final String badge;
  final Color color;

  const _RowTile({
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.badge,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontFamily: 'Tajawal', fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(subtitle,
                    style: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 12,
                        color: Colors.black54)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(amount,
                  style: const TextStyle(
                      fontFamily: 'Tajawal', fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(badge,
                    style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: color)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  final bool isAr;
  final String title;
  final String subtitle;
  const _Empty(
      {required this.isAr, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Column(
        children: [
          Icon(Icons.savings_rounded,
              size: 56, color: Constants.primaryColor.withValues(alpha: 0.4)),
          const SizedBox(height: 12),
          Text(title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontFamily: 'Tajawal',
                  fontWeight: FontWeight.w900,
                  fontSize: 16)),
          const SizedBox(height: 6),
          Text(subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontFamily: 'Tajawal', color: Colors.black54)),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final bool isAr;
  final Future<void> Function() onRetry;
  const _ErrorState({required this.isAr, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(isAr ? 'تعذّر تحميل المحفظة' : 'Could not load wallet',
              style: const TextStyle(fontFamily: 'Tajawal')),
          TextButton(
            onPressed: onRetry,
            child: Text(isAr ? 'إعادة المحاولة' : 'Retry'),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// نافذة طلب السحب
// ---------------------------------------------------------------------------
class _WithdrawSheet extends StatefulWidget {
  final double available;
  final bool isAr;
  const _WithdrawSheet({required this.available, required this.isAr});

  @override
  State<_WithdrawSheet> createState() => _WithdrawSheetState();
}

class _WithdrawSheetState extends State<_WithdrawSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _name = TextEditingController();
  final _account = TextEditingController();
  String _method = 'iban';
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _amount.text = _money(widget.available);
  }

  @override
  void dispose() {
    _amount.dispose();
    _name.dispose();
    _account.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    final err = await CashbackService.requestWithdrawal(
      amount: double.parse(_amount.text.trim()),
      method: _method,
      accountName: _name.text,
      accountNumber: _account.text,
      isAr: Localizations.localeOf(context).languageCode == 'ar',
    );
    if (!mounted) return;
    if (err == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _sending = false;
        _error = err;
      });
    }
  }

  InputDecoration _dec(String label) => InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      );

  @override
  Widget build(BuildContext context) {
    final isAr = widget.isAr;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isAr ? 'سحب الكاش باك' : 'Withdraw cashback',
              style: const TextStyle(
                  fontFamily: 'Tajawal',
                  fontWeight: FontWeight.w900,
                  fontSize: 18),
            ),
            const SizedBox(height: 4),
            Text(
              isAr
                  ? 'الرصيد المتاح ${_money(widget.available)} ريال • الحد الأدنى ${_money(CashbackService.minWithdrawal)} ريال'
                  : 'Available ${_money(widget.available)} SAR • Min ${_money(CashbackService.minWithdrawal)} SAR',
              style:
                  const TextStyle(fontFamily: 'Tajawal', color: Colors.black54),
            ),
            const SizedBox(height: 16),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(
                    value: 'iban',
                    label: Text(isAr ? 'حساب بنكي' : 'Bank (IBAN)')),
                const ButtonSegment(value: 'stc_pay', label: Text('STC Pay')),
              ],
              selected: {_method},
              onSelectionChanged: (s) => setState(() => _method = s.first),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _amount,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: _dec(isAr ? 'المبلغ (ريال)' : 'Amount (SAR)'),
              validator: (v) {
                final n = double.tryParse((v ?? '').trim());
                if (n == null) {
                  return isAr ? 'أدخل مبلغ صحيح' : 'Enter a valid amount';
                }
                if (n < CashbackService.minWithdrawal) {
                  return isAr
                      ? 'الحد الأدنى ${_money(CashbackService.minWithdrawal)} ريال'
                      : 'Minimum is ${_money(CashbackService.minWithdrawal)} SAR';
                }
                if (n > widget.available) {
                  return isAr ? 'أكبر من رصيدك المتاح' : 'More than available';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _name,
              decoration:
                  _dec(isAr ? 'اسم صاحب الحساب' : 'Account holder name'),
              validator: (v) => (v ?? '').trim().length < 3
                  ? (isAr ? 'اكتب الاسم كامل' : 'Enter full name')
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _account,
              keyboardType:
                  _method == 'iban' ? TextInputType.text : TextInputType.phone,
              decoration: _dec(_method == 'iban'
                  ? (isAr ? 'رقم الآيبان (SA...)' : 'IBAN (SA...)')
                  : (isAr
                      ? 'رقم الجوال المسجّل في STC Pay'
                      : 'STC Pay mobile number')),
              validator: (v) {
                final s = (v ?? '').replaceAll(' ', '').toUpperCase();
                if (_method == 'iban') {
                  return RegExp(r'^SA\d{22}$').hasMatch(s)
                      ? null
                      : (isAr
                          ? 'آيبان سعودي غير صحيح (24 خانة تبدأ بـ SA)'
                          : 'Invalid Saudi IBAN');
                }
                return RegExp(r'^(05\d{8}|9665\d{8})$').hasMatch(s)
                    ? null
                    : (isAr ? 'رقم جوال غير صحيح' : 'Invalid mobile number');
              },
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!,
                  style: const TextStyle(
                      fontFamily: 'Tajawal', color: Colors.redAccent)),
            ],
            const SizedBox(height: 16),
            SizedBox(
              height: 50,
              child: ElevatedButton(
                onPressed: _sending ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Constants.primaryColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: _sending
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : Text(
                        isAr ? 'تأكيد طلب السحب' : 'Confirm withdrawal',
                        style: const TextStyle(
                            fontFamily: 'Tajawal', fontWeight: FontWeight.w900),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
