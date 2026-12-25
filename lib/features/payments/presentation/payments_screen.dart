import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/colors.dart';
import '../../../core/models/models.dart';
import '../../../core/providers/app_providers.dart';

import '../../../core/widgets/replica_header_scaffold.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/free_plan_reminder.dart';
import '../../../core/utils/try_save.dart';
import '../../../core/constants/app_style.dart';

class PaymentsScreen extends ConsumerWidget {
  final Stay stay;

  const PaymentsScreen({Key? key, required this.stay}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ReplicaHeaderScaffold(
      title: '${stay.person?.name ?? tr("Guest")}',
      showBackButton: true,
      actions: [
        // Also allowed after checkout, so late-collected dues / deferred refunds can be recorded.
        IconButton(
            icon: const Icon(Icons.add_card_rounded, color: AppColors.primaryPill),
            tooltip: tr('Add payment'),
            onPressed: () {
              showDialog(
                context: context,
                builder: (context) => AddPaymentDialog(stay: stay),
              );
            },
          ),
      ],
      body: Padding(
          padding: EdgeInsets.all(styled(16, 12)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Billing Status Card
              ref.watch(billingSummaryProvider(stay.id)).when(
                    data: (billing) {
                      if (billing == null) return const SizedBox();
                      final isPending = billing.pendingAmount > 0;
                      return Container(
                        padding: EdgeInsets.all(styled(20, 14)),
                        decoration: BoxDecoration(
                          color: AppColors.glassCard,
                          borderRadius: BorderRadius.circular(styled(28, 14)),
                          border: Border.all(
                            color: isPending ? AppColors.alertRed : AppColors.verifiedGreen,
                            width: 1.5,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x0F000000),
                              blurRadius: 20,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 16,
                          runSpacing: 12,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isPending ? tr('Guest has to pay') : billing.pendingAmount < 0 ? tr('You have to return') : tr('All paid'),
                                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                        color: isPending ? AppColors.alertRed : AppColors.verifiedGreen,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13.5,
                                        ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '₹${billing.pendingAmount.abs().toStringAsFixed(2)}',
                                  style: TextStyle(
                                    fontSize: 32,
                                    fontWeight: FontWeight.w800,
                                    color: isPending ? AppColors.alertRed : AppColors.verifiedGreen,
                                  ),
                                ),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(tr('Total rent: ₹{0}', [billing.totalAmountDue.toStringAsFixed(2)]), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 2),
                                Text(tr('Total paid: ₹{0}', [billing.totalPaid.toStringAsFixed(2)]), style: const TextStyle(fontSize: 15, color: AppColors.textSecondary)),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                    loading: () => const Center(child: CircularProgressIndicator()),
                    error: (e, s) => Text(tr('Error calculating billing: {0}', [e])),
                  ),
              SizedBox(height: styled(20, 14)),

              // Action Bar Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      tr('Payments'),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryPill,
                            ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryPill,
                        shape: buttonShape(),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      ),
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (context) => AddPaymentDialog(stay: stay),
                        );
                      },
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(tr('Add payment'), style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                    ),
                ],
              ),
              const SizedBox(height: 12),

              // Payments Table List
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.glassCard,
                    borderRadius: BorderRadius.circular(styled(24, 14)),
                    border: Border.all(color: AppColors.glassBorder),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(styled(24, 14)),
                    child: PaymentsListWidget(stayId: stay.id),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
  }

// --- PAYMENTS LIST WIDGET ---
class PaymentsListWidget extends ConsumerWidget {
  final String stayId;

  const PaymentsListWidget({Key? key, required this.stayId}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final paymentsState = ref.watch(paymentsProvider(stayId));

    return paymentsState.when(
      data: (payments) {
        if (payments.isEmpty) {
          return Center(
            child: Padding(
              padding: EdgeInsets.all(styled(24, 14)),
              child: Text(
                tr('No recorded payment transactions found for this stay.'),
                style: TextStyle(fontStyle: FontStyle.italic, color: AppColors.textSecondary),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: payments.length,
          separatorBuilder: (context, idx) => const Divider(height: 1, color: AppColors.glassBorder),
          itemBuilder: (context, idx) {
            final payment = payments[idx];
            final isRefund = payment.paymentType == PaymentCategory.refund;

            return ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isRefund ? AppColors.alertBg : AppColors.verifiedBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isRefund ? Icons.keyboard_return_rounded : Icons.add_rounded,
                  color: isRefund ? AppColors.alertRed : AppColors.verifiedGreen,
                  size: 20,
                ),
              ),
              title: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                children: [
                  Text(
                    trCode(payment.paymentType.name),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                  ),
                  Text(
                    '${isRefund ? "-" : "+"} ₹${payment.amount.toStringAsFixed(2)}',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      color: isRefund ? AppColors.alertRed : AppColors.verifiedGreen,
                    ),
                  ),
                ],
              ),
              subtitle: Text(
                [
                  '${trDate('d MMM yyyy, h:mm a', payment.paidAt)} • ${trCode(payment.paymentMode)}',
                  if (payment.notes != null && payment.notes!.isNotEmpty) payment.notes!,
                ].join('\n'),
                style: const TextStyle(fontSize: 15, color: AppColors.textSecondary),
              ),
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, s) => Center(child: Text(tr('Error loading payments: {0}', [e]))),
    );
  }
}

// --- RECORD NEW TRANSACTION DIALOG ---
class AddPaymentDialog extends ConsumerStatefulWidget {
  final Stay stay;

  const AddPaymentDialog({Key? key, required this.stay}) : super(key: key);

  @override
  ConsumerState<AddPaymentDialog> createState() => _AddPaymentDialogState();
}

class _AddPaymentDialogState extends ConsumerState<AddPaymentDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _notesController = TextEditingController();
  PaymentCategory _selectedType = PaymentCategory.rent;
  String _selectedMode = 'upi';

  final List<String> _modes = ['upi', 'cash', 'bank_transfer', 'card'];

  @override
  void dispose() {
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final amount = double.tryParse(_amountController.text.trim()) ?? 0.0;
    if (amount <= 0) return;

    final newPayment = Payment(
      id: '',
      stayId: widget.stay.id,
      personId: widget.stay.personId,
      ownerId: widget.stay.ownerId,
      paymentType: _selectedType,
      amount: amount,
      paymentMode: _selectedMode,
      paidAt: DateTime.now(),
      notes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
      recordedBy: widget.stay.ownerId,
      createdAt: DateTime.now(),
    );

    final saved = await trySave(
      context,
      () => ref.read(paymentsProvider(widget.stay.id).notifier).addPayment(newPayment),
    );
    if (!saved) return;
    if (mounted) {
      final navigator = Navigator.of(context);
      navigator.pop();
      remindFreeOwner(navigator, ref.read(authProvider).value);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Transaction recorded successfully.'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(styled(28, 14))),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Row(
        children: [
          Icon(Icons.payments_rounded, color: AppColors.primaryPill),
          SizedBox(width: 10),
          Expanded(child: Text(tr('Add payment'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20))),
        ],
      ),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(top: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<PaymentCategory>(
                isExpanded: true,
                value: _selectedType,
                items: PaymentCategory.values
                    .map((type) => DropdownMenuItem(
                          value: type,
                          child: FitText(trCode(type.name)),
                        ))
                    .toList(),
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _selectedType = val);
                  }
                },
                decoration: InputDecoration(labelText: tr('Transaction Type'), prefixIcon: Icon(Icons.category_rounded)),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _amountController,
                decoration: InputDecoration(
                  labelText: tr('Amount (₹) *'),
                  prefixIcon: Icon(Icons.currency_rupee_rounded),
                  hintText: 'e.g. 5000',
                ),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) return tr('Required');
                  final amt = double.tryParse(value.trim());
                  if (amt == null || amt <= 0) return tr('Must be a positive number');
                  return null;
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                value: _selectedMode,
                items: _modes
                    .map((mode) => DropdownMenuItem(
                          value: mode,
                          child: FitText(trCode(mode)),
                        ))
                    .toList(),
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _selectedMode = val);
                  }
                },
                decoration: InputDecoration(labelText: tr('Payment Mode'), prefixIcon: Icon(Icons.account_balance_wallet_rounded)),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notesController,
                decoration: InputDecoration(
                  labelText: tr('Notes / Description'),
                  prefixIcon: Icon(Icons.note_alt_rounded),
                  hintText: tr('e.g. Rent for Sept 2026'),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel')),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryPill,
            shape: buttonShape(),
          ),
          onPressed: _submit,
          child: Text(tr('Save payment')),
        ),
      ],
    );
  }
}
