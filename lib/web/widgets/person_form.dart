import 'package:flutter/material.dart';

import '../../core/constants/indian_states.dart';
import '../../core/l10n/app_language.dart';
import '../../core/models/models.dart';
import 'common.dart';

/// What is typed into [PersonFields].
class PersonFormData {
  PersonFormData(this.original)
      : name = TextEditingController(text: original?.name),
        mobile = TextEditingController(text: original?.mobileNo),
        father = TextEditingController(text: original?.fatherName),
        mother = TextEditingController(text: original?.motherName),
        spouse = TextEditingController(text: original?.wifeName),
        spouseMobile = TextEditingController(text: original?.wifeMobileNo),
        police = TextEditingController(text: original?.policeStationCircle),
        address = TextEditingController(text: original?.address),
        city = TextEditingController(text: original?.city),
        pincode = TextEditingController(text: original?.pincode),
        state = original == null ? 'Kerala' : original.state,
        dob = original?.dob,
        personPhoto = original?.personPhoto ?? '',
        aadhaarPhoto = original?.aadhaarCardPhoto ?? '';

  /// The saved guest, or null for a new one.
  final Person? original;
  final TextEditingController name, mobile, father, mother, spouse, spouseMobile, police, address, city, pincode;
  String state;
  DateTime? dob;
  String personPhoto;
  String aadhaarPhoto;

  void dispose() {
    for (final c in [name, mobile, father, mother, spouse, spouseMobile, police, address, city, pincode]) {
      c.dispose();
    }
  }

  Person toPerson(String aadhaar) {
    String? optional(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    return Person(
      id: original?.id ?? '',
      name: name.text.trim(),
      mobileNo: digits(mobile.text),
      aadhaarNo: aadhaar,
      fatherName: father.text.trim(),
      motherName: optional(mother),
      wifeName: optional(spouse),
      wifeMobileNo: optional(spouseMobile),
      policeStationCircle: police.text.trim(),
      aadhaarCardPhoto: aadhaarPhoto.isEmpty ? null : aadhaarPhoto,
      personPhoto: personPhoto,
      address: address.text.trim(),
      city: city.text.trim(),
      state: state,
      pincode: pincode.text.trim(),
      dob: dob!,
      isBlacklisted: original?.isBlacklisted ?? false,
      createdByOwnerId: original?.createdByOwnerId ?? '',
      createdAt: original?.createdAt ?? DateTime.now(),
    );
  }
}

class PersonFields extends StatefulWidget {
  const PersonFields(this.data, {super.key, this.onMobileChanged});

  final PersonFormData data;
  final ValueChanged<String>? onMobileChanged;

  @override
  State<PersonFields> createState() => _PersonFieldsState();
}

class _PersonFieldsState extends State<PersonFields> {
  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final today = DateTime.now();
    return FieldGrid([
      PhotoField(
          label: tr('Guest photo'),
          bucket: 'person-photos',
          stored: d.personPhoto,
          onUploaded: (url) => setState(() => d.personPhoto = url)),
      PhotoField(
          label: tr('Aadhaar card photo'),
          bucket: 'aadhaar-photos',
          stored: d.aadhaarPhoto,
          onUploaded: (url) => setState(() => d.aadhaarPhoto = url)),
      AppField(d.name, tr('Full Name *'), validator: notEmpty),
      AppField(d.mobile, tr('Mobile Number *'), number: true, validator: validMobile, onChanged: widget.onMobileChanged),
      FormField<DateTime>(
        validator: (_) => d.dob == null ? tr('Please select Date of Birth.') : null,
        builder: (field) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          DateField(
              label: tr('Date of Birth *'),
              value: d.dob,
              first: DateTime(1920),
              last: DateTime(today.year - 14, today.month, today.day),
              onChanged: (v) => setState(() => d.dob = v)),
          if (field.hasError)
            Padding(
              padding: const EdgeInsets.only(left: 20, top: 6),
              child: Text(field.errorText!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 14)),
            ),
        ]),
      ),
      AppField(d.father, tr("Father's Name *"), validator: notEmpty),
      AppField(d.address, tr('Address *'), validator: notEmpty),
      AppField(d.city, tr('City / District *'), validator: notEmpty),
      ChoiceField<String>(
          label: tr('Home State *'),
          value: d.state,
          options: {
            if (d.state.isNotEmpty) d.state: tr(d.state),
            for (final s in indianStatesAndUTs) s: tr(s),
          },
          validator: notEmpty,
          onChanged: (v) => setState(() => d.state = v)),
      AppField(d.pincode, tr('Pincode *'), number: true, validator: notEmpty),
      AppField(d.police, tr('Home Police Station / Circle *'),
          validator: notEmpty, hint: tr('e.g. Murshidabad PS / Patna PS')),
      AppField(d.mother, tr("Mother's Name (Optional)")),
      AppField(d.spouse, tr('Spouse Name (Optional)')),
      AppField(d.spouseMobile, tr('Spouse Mobile Number (Optional)'), number: true),
    ]);
  }
}
