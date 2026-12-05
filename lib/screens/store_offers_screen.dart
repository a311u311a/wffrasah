import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/store.dart';
import '../widgets/loading_indicator.dart';
import '../utils/expiry.dart';
import '../web_widgets/web_i18n.dart';

class StoreOffersScreen extends StatelessWidget {
  final Store store;
  const StoreOffersScreen({super.key, required this.store});

  Future<String?> _resolveStoreId(SupabaseClient sb) async {
    final rawId = store.id.trim();
    if (rawId.isNotEmpty) return rawId;

    final slug = store.slug.trim();
    if (slug.isEmpty) return null;

    final res =
        await sb.from('stores').select('id').eq('slug', slug).maybeSingle();

    return res?['id'] as String?;
  }

  @override
  Widget build(BuildContext context) {
    final sb = Supabase.instance.client;

    return FutureBuilder<String?>(
      future: _resolveStoreId(sb),
      builder: (context, idSnap) {
        if (idSnap.connectionState == ConnectionState.waiting) {
          return CustomLoadingIndicator(
            message: webText(
                context, 'جاري تحميل عروض المتجر', 'Loading store offers'),
          );
        }

        final storeId = idSnap.data;
        if (storeId == null || storeId.isEmpty) {
          return Center(
              child: Text(webText(
                  context, 'تعذر تحديد المتجر', "Couldn't find this store")));
        }

        return StreamBuilder<List<Map<String, dynamic>>>(
          stream: sb
              .from('offers') // تأكدي اسم الجدول
              .stream(primaryKey: ['id'])
              .eq('store_id', storeId) // 🔥 UUID فقط
              .order('created_at', ascending: false),
          builder: (context, snap) {
            if (!snap.hasData &&
                snap.connectionState == ConnectionState.waiting) {
              return CustomLoadingIndicator(
                message: webText(
                    context, 'جاري تحميل عروض المتجر', 'Loading store offers'),
              );
            }
            if (snap.hasError) {
              return Center(child: Text('Error: ${snap.error}'));
            }

            final rows = (snap.data ?? [])
                .where((row) =>
                    !isExpiredDate(parseExpiryDate(row['expiry_date'])))
                .toList();
            if (rows.isEmpty) {
              return Center(
                  child: Text(webText(
                      context,
                      'لا توجد عروض لهذا المتجر حالياً',
                      'This store has no offers right now')));
            }

            return ListView.builder(
              itemCount: rows.length,
              itemBuilder: (context, i) => Text(rows[i].toString()),
            );
          },
        );
      },
    );
  }
}
