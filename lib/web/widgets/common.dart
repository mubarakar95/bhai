import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException, PostgrestException;

import '../../core/constants/colors.dart';
import '../../core/l10n/app_language.dart';
import '../../core/models/models.dart';
import '../data/web_api.dart';
import '../data/web_store.dart';

final _rupees = NumberFormat.decimalPattern('en_IN');

/// ₹1,25,000 - paise only when there are any.
String money(double value) {
  final whole = value == value.roundToDouble();
  return '₹${whole ? _rupees.format(value) : NumberFormat('#,##,##0.00', 'en_IN').format(value)}';
}

String shortDate(DateTime d) => trDate('dd MMM yyyy', d);

String rateText(double rate, RentalBillingType type) => switch (type) {
      RentalBillingType.hourly => tr('₹{0}/hr', [_rupees.format(rate)]),
      RentalBillingType.daily => tr('₹{0}/day', [_rupees.format(rate)]),
      RentalBillingType.monthly => tr('₹{0}/mo', [_rupees.format(rate)]),
    };

RentalBillingType billingTypeOf(Room r) =>
    RentalBillingType.values.where((t) => t.name == r.rentalType).firstOrNull ??
    RentalBillingType.monthly;

double roomRate(Room r, RentalBillingType type) => switch (type) {
      RentalBillingType.hourly => r.hourlyRate,
      RentalBillingType.daily => r.dailyRate,
      RentalBillingType.monthly => r.monthlyRate,
    };

String? notEmpty(String? v) => v == null || v.trim().isEmpty ? tr('Required') : null;

String? validMobile(String? v) =>
    notEmpty(v) ?? (digits(v!).length == 10 ? null : tr('Must be a 10-digit mobile number'));

String digits(String v) => v.replaceAll(RegExp(r'\D'), '');

String? validAmount(String? v, {bool allowZero = false}) {
  final amount = double.tryParse((v ?? '').trim());
  if (amount == null || !amount.isFinite || amount < 0) return tr('Must be valid positive amount');
  return amount == 0 && !allowZero ? tr('Must be a positive number') : null;
}

/// Says what went wrong in words an owner can act on.
String errorText(Object error) {
  if (error is RoomFullException) {
    return tr('Selected Room is already FULL. Please choose another room.');
  }
  if (error is RoomOccupiedException) {
    return tr('Guests are staying here. Check them out or move them first.');
  }
  if (error is AlreadyStayingException) return tr('This guest is already staying with you.');
  if (error is RecordChangedException) {
    return tr('This was changed on another device. Please check it and try again.');
  }
  if (error is AuthException && error.statusCode != null) return tr(error.message);
  if (error is PostgrestException) return tr('Could not save: {0}', [error.message]);
  return tr('Could not reach the server. Please check your internet and try again.');
}

void showMessage(BuildContext context, String text, {bool isError = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      width: 560,
      duration: Duration(seconds: isError ? 8 : 5),
      backgroundColor: isError ? AppColors.alertRed : AppColors.verifiedGreen,
      content: Text(text, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
    ));
}

/// Runs [action]; tells the user if it fails. Returns whether it worked.
Future<bool> runAction(BuildContext context, Future<void> Function() action, {String? done}) async {
  try {
    await action();
    if (done != null && context.mounted) showMessage(context, done);
    return true;
  } catch (e) {
    debugPrint('Action failed: $e');
    if (context.mounted) showMessage(context, errorText(e), isError: true);
    return false;
  }
}

/// A scrolling page with a title and buttons at the top right.
class WebPage extends StatelessWidget {
  const WebPage({super.key, required this.title, this.back = false, this.actions = const [], required this.children});

  final String title;
  final bool back;
  final List<Widget> actions;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 28, 32, 48),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1160),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (back)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back_rounded),
                    label: Text(tr('Back')),
                  ),
                ),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 16,
                runSpacing: 12,
                children: [
                  Text(title, style: Theme.of(context).textTheme.displayMedium),
                  Wrap(spacing: 12, runSpacing: 12, children: actions),
                ],
              ),
              const SizedBox(height: 24),
              ...children,
            ]),
          ),
        ),
      ],
    );
  }
}

class Panel extends StatelessWidget {
  const Panel({super.key, this.title, this.trailing, required this.child, this.padding = 24});

  final String? title;
  final Widget? trailing;
  final Widget child;
  final double padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.glassBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
              child: Row(children: [
                Expanded(child: Text(title!, style: Theme.of(context).textTheme.headlineSmall)),
                ?trailing,
              ]),
            ),
          Padding(padding: EdgeInsets.all(padding), child: child),
        ]),
      ),
    );
  }
}

/// Panels beside each other, or below each other in a narrow window.
class SideBySide extends StatelessWidget {
  const SideBySide({super.key, required this.left, required this.right, this.leftFlex = 1, this.rightFlex = 1});

  final List<Widget> left;
  final List<Widget> right;
  final int leftFlex;
  final int rightFlex;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, size) {
      if (size.maxWidth < 820) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [...left, ...right]);
      }
      Widget column(List<Widget> children) =>
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: leftFlex, child: column(left)),
        const SizedBox(width: 20),
        Expanded(flex: rightFlex, child: column(right)),
      ]);
    });
  }
}

/// Form fields in two columns, or one in a narrow window.
class FieldGrid extends StatelessWidget {
  const FieldGrid(this.fields, {super.key});

  final List<Widget> fields;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, size) {
      final width = size.maxWidth < 560 ? size.maxWidth : (size.maxWidth - 16) / 2;
      return Wrap(spacing: 16, runSpacing: 16, children: [
        for (final f in fields) SizedBox(width: width, child: f),
      ]);
    });
  }
}

/// Big buttons of which one is chosen. They wrap, so long words always fit.
class ChoiceRow<T> extends StatelessWidget {
  const ChoiceRow({super.key, required this.options, required this.value, required this.onChanged});

  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(spacing: 10, runSpacing: 10, children: [
        for (final MapEntry(:key, value: text) in options.entries)
          ChoiceChip(
            label: Text(text),
            labelStyle: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontSize: 17, color: key == value ? Colors.white : AppColors.textMain),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            side: const BorderSide(color: AppColors.inputBorder),
            showCheckmark: false,
            selectedColor: AppColors.primary,
            backgroundColor: Colors.white,
            selected: key == value,
            onSelected: (_) => onChanged(key),
          ),
      ]);
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.color = AppColors.neutralPillText, this.background = AppColors.neutralPill});

  const Pill.good(this.text, {super.key})
      : color = AppColors.verifiedGreen,
        background = AppColors.verifiedBg;

  const Pill.bad(this.text, {super.key})
      : color = AppColors.alertRed,
        background = AppColors.alertBg;

  final String text;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: TextStyle(color: color, fontSize: 15, fontWeight: FontWeight.w700)),
      );
}

Widget stayPill(Stay stay) => stay.person?.isBlacklisted == true
    ? Pill.bad(tr('Blacklisted'))
    : stay.status == 'active'
        ? Pill.good(tr('Staying now'))
        : Pill(trCode(stay.status));

/// What a stay owes, in words and colour.
Widget balanceText(BillingSummary b, {double size = 17}) {
  final due = b.pendingAmount;
  return Text(
    due > 0
        ? money(due)
        : due < 0
            ? tr('Return {0}', [money(-due)])
            : tr('Paid'),
    style: TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w800,
      color: due > 0 ? AppColors.alertRed : (due < 0 ? AppColors.primary : AppColors.verifiedGreen),
    ),
  );
}

class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: Text(text,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary)),
        ),
      );
}

/// One column of a [WebTable].
class TableColumnSpec {
  const TableColumnSpec(this.label, {this.flex = 2, this.right = false});

  final String label;
  final int flex;
  final bool right;
}

/// A plain table with tall rows that open when clicked. Shows [pageSize] rows
/// and a "Show more" button.
class WebTable extends StatefulWidget {
  const WebTable({super.key, required this.columns, required this.rowCount, required this.row, this.onOpen, required this.empty});

  static const pageSize = 50;

  final List<TableColumnSpec> columns;
  final int rowCount;
  final List<Widget> Function(int index) row;
  final void Function(int index)? onOpen;
  final String empty;

  @override
  State<WebTable> createState() => _WebTableState();
}

class _WebTableState extends State<WebTable> {
  int _shown = WebTable.pageSize;

  Widget _cells(List<Widget> cells) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        child: Row(children: [
          for (final (i, cell) in cells.indexed)
            Expanded(
              flex: widget.columns[i].flex,
              child: Padding(
                padding: EdgeInsets.only(right: i == cells.length - 1 ? 0 : 16),
                child: Align(
                  alignment: widget.columns[i].right ? Alignment.centerRight : Alignment.centerLeft,
                  child: cell,
                ),
              ),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    if (widget.rowCount == 0) return EmptyNote(widget.empty);
    final count = widget.rowCount < _shown ? widget.rowCount : _shown;
    final table = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ColoredBox(
        color: AppColors.neutralPill,
        child: _cells([
          for (final c in widget.columns)
            Text(c.label,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
        ]),
      ),
      for (var i = 0; i < count; i++) ...[
        if (i > 0) const Divider(height: 1),
        InkWell(
          onTap: widget.onOpen == null ? null : () => widget.onOpen!(i),
          child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 68),
              child: Align(alignment: Alignment.center, heightFactor: 1, child: _cells(widget.row(i)))),
        ),
      ],
      if (count < widget.rowCount)
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextButton(
            onPressed: () => setState(() => _shown += WebTable.pageSize),
            child: Text(tr('Show more ({0} left)', [widget.rowCount - count])),
          ),
        ),
    ]);
    return LayoutBuilder(
      builder: (context, size) => size.maxWidth >= 720
          ? table
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal, child: SizedBox(width: 720, child: table)),
    );
  }
}

/// Name with a photo, and a smaller line below it.
class PersonCell extends StatelessWidget {
  const PersonCell(this.person, {super.key, this.below});

  final Person? person;
  final String? below;

  @override
  Widget build(BuildContext context) => Row(children: [
        StoredPhoto(person?.personPhoto ?? '', size: 46),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(person?.name ?? tr('Unknown Guest'), style: Theme.of(context).textTheme.titleMedium),
            Text(below ?? person?.mobileNo ?? '', style: Theme.of(context).textTheme.bodySmall),
          ]),
        ),
      ]);
}

/// A photo from the online storage. Click to see it large.
class StoredPhoto extends ConsumerStatefulWidget {
  const StoredPhoto(this.stored, {super.key, this.size = 46, this.width, this.canOpen = false, this.icon = Icons.person_rounded});

  final String stored;
  final double size;
  final double? width;
  final bool canOpen;
  final IconData icon;

  @override
  ConsumerState<StoredPhoto> createState() => _StoredPhotoState();
}

class _StoredPhotoState extends ConsumerState<StoredPhoto> {
  late Future<String?> _link = _find();

  Future<String?> _find() async {
    if (widget.stored.isEmpty) return null;
    try {
      return await ref.read(webStoreProvider).api.photoLink(widget.stored);
    } catch (_) {
      return null;
    }
  }

  @override
  void didUpdateWidget(StoredPhoto old) {
    super.didUpdateWidget(old);
    if (old.stored != widget.stored) _link = _find();
  }

  @override
  Widget build(BuildContext context) {
    final width = widget.width ?? widget.size;
    final none = Container(
      width: width,
      height: widget.size,
      color: AppColors.gradientStart,
      child: Icon(widget.icon, color: AppColors.primary, size: widget.size * 0.5),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.size > 80 ? 16 : widget.size / 2),
      child: FutureBuilder<String?>(
        future: _link,
        builder: (context, snapshot) {
          final url = snapshot.data;
          if (url == null) return none;
          final image = Image.network(url,
              width: width, height: widget.size, fit: BoxFit.cover, errorBuilder: (_, _, _) => none);
          if (!widget.canOpen) return image;
          return InkWell(
            onTap: () => showDialog<void>(
              context: context,
              builder: (context) => Dialog(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: Stack(alignment: Alignment.topRight, children: [
                  InteractiveViewer(child: Image.network(url, errorBuilder: (_, _, _) => none)),
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: IconButton.filled(
                      tooltip: tr('Close'),
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
                ]),
              ),
            ),
            child: image,
          );
        },
      ),
    );
  }
}

/// Lets the user choose a picture from the computer and uploads it.
class PhotoField extends ConsumerStatefulWidget {
  const PhotoField({super.key, required this.label, required this.bucket, required this.stored, required this.onUploaded});

  final String label;
  final String bucket;
  final String stored;
  final ValueChanged<String> onUploaded;

  @override
  ConsumerState<PhotoField> createState() => _PhotoFieldState();
}

class _PhotoFieldState extends ConsumerState<PhotoField> {
  bool _busy = false;

  Future<void> _choose() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600);
    if (file == null || !mounted) return;
    setState(() => _busy = true);
    await runAction(context, () async {
      final url = await ref.read(webStoreProvider).uploadPhoto(widget.bucket, await file.readAsBytes());
      if (mounted) widget.onUploaded(url);
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final isCard = widget.bucket == 'aadhaar-photos';
    return Row(children: [
      StoredPhoto(widget.stored,
          size: 110,
          width: isCard ? 170 : 110,
          canOpen: true,
          icon: isCard ? Icons.badge_rounded : Icons.person_rounded),
      const SizedBox(width: 16),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.label, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy ? null : _choose,
            icon: const Icon(Icons.upload_rounded),
            label: Text(_busy ? tr('Saving...') : tr('Choose photo')),
          ),
        ]),
      ),
    ]);
  }
}

/// A field that opens a calendar.
class DateField extends StatelessWidget {
  const DateField({super.key, required this.label, required this.value, required this.first, required this.last, required this.onChanged});

  final String label;
  final DateTime? value;
  final DateTime first;
  final DateTime last;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () async {
          final start = value ?? DateTime(1995);
          final picked = await showDatePicker(
            context: context,
            initialDate: start.isBefore(first) ? first : (start.isAfter(last) ? last : start),
            firstDate: first,
            lastDate: last,
          );
          if (picked != null) onChanged(picked);
        },
        child: InputDecorator(
          isEmpty: value == null,
          decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.calendar_today_rounded)),
          child: value == null ? null : Text(shortDate(value!), style: Theme.of(context).textTheme.bodyLarge),
        ),
      );
}

class ChoiceField<T> extends StatelessWidget {
  const ChoiceField({super.key, required this.label, required this.value, required this.options, required this.onChanged, this.validator});

  final String label;
  final T? value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;
  final String? Function(T?)? validator;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<T>(
        key: ValueKey((label, value, options.length)),
        isExpanded: true,
        initialValue: options.containsKey(value) ? value : null,
        decoration: InputDecoration(labelText: label),
        validator: validator,
        items: [
          for (final MapEntry(:key, value: text) in options.entries)
            DropdownMenuItem(value: key, child: Text(text, overflow: TextOverflow.ellipsis)),
        ],
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      );
}

class AppField extends StatelessWidget {
  const AppField(this.controller, this.label,
      {super.key, this.validator, this.number = false, this.hint, this.helper, this.lines = 1, this.enabled = true, this.onChanged});

  final TextEditingController controller;
  final String label;
  final String? Function(String?)? validator;
  final bool number;
  final String? hint;
  final String? helper;
  final int lines;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        enabled: enabled,
        validator: validator,
        minLines: lines,
        maxLines: lines,
        onChanged: onChanged,
        keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : null,
        decoration: InputDecoration(labelText: label, hintText: hint, helperText: helper, helperMaxLines: 2),
      );
}

Map<RentalBillingType, String> billingTypeOptions() => {
      RentalBillingType.monthly: tr('Monthly Rate'),
      RentalBillingType.daily: tr('Daily Rate'),
      RentalBillingType.hourly: tr('Hourly Rate'),
    };

Map<String, String> paymentModeOptions() =>
    {for (final m in ['cash', 'upi', 'bank_transfer', 'card']) m: trCode(m)};

/// Asks before something that cannot be undone.
Future<bool> confirm(BuildContext context,
    {required String title, required String text, required String action, bool danger = true}) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title, style: Theme.of(context).textTheme.headlineMedium),
      content: Text(text, style: Theme.of(context).textTheme.bodyLarge),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Cancel'))),
        ElevatedButton(
          style: danger ? ElevatedButton.styleFrom(backgroundColor: AppColors.alertRed) : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return yes ?? false;
}

/// A window with a form. It stays open, with everything typed still there,
/// if saving fails.
class FormWindow extends StatefulWidget {
  const FormWindow({super.key, required this.title, required this.action, required this.onSave, required this.children, this.width = 560, this.danger = false});

  final String title;
  final String action;

  /// Returns the message to show when it is done.
  final Future<String?> Function() onSave;
  final List<Widget> children;
  final double width;
  final bool danger;

  @override
  State<FormWindow> createState() => _FormWindowState();
}

class _FormWindowState extends State<FormWindow> {
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final done = await widget.onSave();
      if (!mounted) return;
      if (done != null) showMessage(context, done);
      Navigator.pop(context, true);
    } catch (e) {
      debugPrint('Save failed: $e');
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_busy,
        child: AlertDialog(
          constraints: BoxConstraints(minWidth: widget.width, maxWidth: widget.width),
          title: Text(widget.title, style: Theme.of(context).textTheme.headlineMedium),
          content: SingleChildScrollView(
            child: Form(
              key: _form,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const SizedBox(height: 8),
                for (final child in widget.children) Padding(padding: const EdgeInsets.only(bottom: 16), child: child),
                if (_error != null)
                  Text(_error!,
                      style: const TextStyle(color: AppColors.alertRed, fontSize: 17, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: Text(tr('Cancel'))),
            ElevatedButton(
              style: widget.danger ? ElevatedButton.styleFrom(backgroundColor: AppColors.alertRed) : null,
              onPressed: _busy ? null : _save,
              child: Text(_busy ? tr('Saving...') : widget.action),
            ),
          ],
        ),
      );
}
