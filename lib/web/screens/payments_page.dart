import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/colors.dart';
import '../../core/l10n/app_language.dart';
import '../../core/models/models.dart';
import '../data/web_store.dart';
import '../widgets/common.dart';
import 'home_page.dart';
import 'reports_page.dart';

class PaymentsPage extends ConsumerWidget {
  const PaymentsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(webStoreProvider);
    final billed = store.stays.where((s) => s.status != 'cancelled').toList();
    double due(Stay s) => store.billing(s).pendingAmount;
    final owing = billed.where((s) => due(s) > 0).toList()..sort((a, b) => due(b).compareTo(due(a)));
    final staying = owing.where((s) => s.status == 'active').toList();
    final left = owing.where((s) => s.status != 'active').toList();
    final toReturn = billed.where((s) => due(s) < 0).toList();
    double total(List<Stay> list) => list.fold(0.0, (sum, s) => sum + due(s).abs());
    final amount = Theme.of(context).textTheme.headlineMedium;

    Widget panel(String title, List<Stay> list, Color color) => Panel(
          title: title,
          trailing: Text(money(total(list)), style: amount?.copyWith(color: color)),
          padding: 0,
          child: Padding(padding: const EdgeInsets.only(top: 16), child: UnpaidTable(list)),
        );

    return WebPage(
      title: tr('Payments'),
      actions: [if (owing.isNotEmpty) const CashToReceiveButton()],
      children: [
        panel(tr('Guests staying now who have to pay'), staying, AppColors.alertRed),
        if (left.isNotEmpty) panel(tr('Guests who left without paying'), left, AppColors.alertRed),
        if (toReturn.isNotEmpty) panel(tr('You have to return'), toReturn, AppColors.primary),
        Panel(
          title: tr('Payments saved'),
          padding: 0,
          child: Padding(
            padding: const EdgeInsets.only(top: 16),
            child: PaymentTable(store.payments),
          ),
        ),
      ],
    );
  }
}

/// Money received in green; money given back in blue with a minus.
Widget paymentAmount(Payment p) {
  final refund = p.paymentType == PaymentCategory.refund;
  return Text('${refund ? '- ' : ''}${money(p.amount)}',
      style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w800,
          color: refund ? AppColors.primary : AppColors.verifiedGreen));
}

class PaymentTable extends ConsumerWidget {
  const PaymentTable(this.payments, {super.key});

  final List<Payment> payments;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(webStoreProvider);
    return WebTable(
      empty: tr('No payments yet'),
      columns: [
        TableColumnSpec(tr('Date')),
        TableColumnSpec(tr('Guest'), flex: 3),
        TableColumnSpec(tr('For')),
        TableColumnSpec(tr('Payment Mode')),
        TableColumnSpec(tr('Amount'), right: true),
      ],
      rowCount: payments.length,
      onOpen: (i) => Navigator.pushNamed(context, '/guests/${payments[i].stayId}'),
      row: (i) {
        final p = payments[i];
        return [
          Text(shortDate(p.paidAt)),
            Text(store.stay(p.stayId)?.person?.name ?? tr('Unknown Guest'),
                style: Theme.of(context).textTheme.titleMedium),
          Text(trCode(p.paymentType.name)),
          Text(trCode(p.paymentMode)),
          paymentAmount(p),
        ];
      },
    );
  }
}
