import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/colors.dart';
import '../../core/l10n/app_language.dart';
import '../../core/models/models.dart';
import '../data/web_store.dart';
import '../widgets/common.dart';

class BlacklistPage extends ConsumerStatefulWidget {
  const BlacklistPage({super.key});

  @override
  ConsumerState<BlacklistPage> createState() => _BlacklistPageState();
}

class _BlacklistPageState extends ConsumerState<BlacklistPage> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(webStoreProvider);
    final words = _search.trim().toLowerCase();
    final people = store.blacklist
        .where((p) => [p.name, p.mobileNo, p.aadhaarNo].any((f) => f.toLowerCase().contains(words)))
        .toList();
    return WebPage(title: tr('Blacklist'), children: [
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Your guests who have been reported. When you add a new guest, we check the reports of all owners for you.'),
              style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: 16),
          TextField(
            onChanged: (v) => setState(() => _search = v),
            decoration: InputDecoration(
                labelText: tr('Search name, mobile or Aadhaar'), prefixIcon: const Icon(Icons.search_rounded)),
          ),
        ]),
      ),
      Panel(
        padding: 0,
        child: WebTable(
          key: ValueKey(words),
          empty: words.isEmpty ? tr('Nobody is blacklisted') : tr('Nobody with this name or number is blacklisted'),
          columns: [
            TableColumnSpec(tr('Guest'), flex: 3),
            TableColumnSpec(tr('Reason'), flex: 4),
            TableColumnSpec(tr('Date Reported')),
          ],
          rowCount: people.length,
          onOpen: (i) => showDialog<void>(context: context, builder: (_) => _ReportedGuest(people[i])),
          row: (i) => [
            PersonCell(people[i]),
            Text(people[i].blacklistReason ?? '', maxLines: 2, overflow: TextOverflow.ellipsis),
            Text(people[i].blacklistedAt == null ? '' : shortDate(people[i].blacklistedAt!.toLocal())),
          ],
        ),
      ),
    ]);
  }
}

class _ReportedGuest extends ConsumerWidget {
  const _ReportedGuest(this.person);

  final Person person;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = person.blacklistedBy == ref.watch(webStoreProvider).owner?.id;
    return AlertDialog(
      constraints: const BoxConstraints(minWidth: 560, maxWidth: 560),
      title: Text(person.name, style: Theme.of(context).textTheme.headlineMedium),
      content: SingleChildScrollView(child: BlacklistNotice(person)),
      actions: [
        if (mine) RemoveFromBlacklistButton(person, onDone: () => Navigator.pop(context)),
        ElevatedButton(onPressed: () => Navigator.pop(context), child: Text(tr('Close'))),
      ],
    );
  }
}

/// Only the owner who reported a guest can take the report back.
class RemoveFromBlacklistButton extends ConsumerWidget {
  const RemoveFromBlacklistButton(this.person, {super.key, this.onDone});

  final Person person;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) => OutlinedButton(
        onPressed: () async {
          final yes = await confirm(context,
              title: tr('Remove from blacklist'),
              text: tr('Are you sure you want to remove the blacklisted status for {0}?', [person.name]),
              action: tr('Remove from blacklist'),
              danger: false);
          if (!yes || !context.mounted) return;
          final ok = await runAction(
              context, () => ref.read(webStoreProvider).removeFromBlacklist(person.id),
              done: tr('Blacklist status removed successfully.'));
          if (ok) onDone?.call();
        },
        child: Text(tr('Remove from blacklist')),
      );
}

/// Why a guest was reported and who to call about it.
class BlacklistNotice extends ConsumerStatefulWidget {
  const BlacklistNotice(this.person, {super.key, this.sameMobileOnly = false});

  final Person person;

  /// Found by the mobile number, not the Aadhaar.
  final bool sameMobileOnly;

  @override
  ConsumerState<BlacklistNotice> createState() => _BlacklistNoticeState();
}

class _BlacklistNoticeState extends ConsumerState<BlacklistNotice> {
  late final Future<Owner?> _reporter = _find();

  Future<Owner?> _find() async {
    final id = widget.person.blacklistedBy;
    if (id == null) return null;
    try {
      return await ref.read(webStoreProvider).api.ownerContact(id);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.person;
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: AppColors.alertBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.alertRed)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.gpp_bad_rounded, color: AppColors.alertRed, size: 28),
          const SizedBox(width: 10),
          Expanded(
              child: Text(tr('Warning: blacklisted guest'),
                  style: text.titleLarge?.copyWith(color: AppColors.alertRed))),
        ]),
        const SizedBox(height: 10),
        if (widget.sameMobileOnly) ...[
          Text(tr('The mobile number is the same. It may be another person, so check the photo and Aadhaar.'),
              style: text.titleMedium),
          const SizedBox(height: 10),
          StoredPhoto(p.personPhoto, size: 96),
          const SizedBox(height: 10),
        ],
        Text(tr('Reason: {0}', [p.blacklistReason ?? '']), style: text.bodyLarge),
        if (p.blacklistedAt != null)
          Text('${tr('Date Reported')}: ${shortDate(p.blacklistedAt!.toLocal())}', style: text.bodyLarge),
        FutureBuilder<Owner?>(
          future: _reporter,
          builder: (context, snapshot) {
            final o = snapshot.data;
            if (o == null) return const SizedBox.shrink();
            return Text('${tr('Blacklisted By')}: ${o.fullName}, ${o.mobileNo}', style: text.bodyLarge);
          },
        ),
      ]),
    );
  }
}

/// Shows a reported guest. Returns true if the owner wants to continue.
Future<bool> warnAboutReport(BuildContext context, Person person, {bool sameMobileOnly = false}) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        constraints: const BoxConstraints(minWidth: 560, maxWidth: 560),
        title: Text(person.name, style: Theme.of(context).textTheme.headlineMedium),
        content: SingleChildScrollView(child: BlacklistNotice(person, sameMobileOnly: sameMobileOnly)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('Continue anyway'))),
          ElevatedButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Stop'))),
        ],
      ),
    ) ??
    false;
