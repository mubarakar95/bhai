import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart' show DateTimeRange, debugPrint;
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import '../models/cash_to_receive.dart';
import '../models/models.dart';

class PdfService {
  static final PdfService instance = PdfService._internal();
  PdfService._internal();

  /// [hideAppName] leaves out the Bhai App logo and name, a premium choice.
  Future<Uint8List> generatePoliceReport({
    required String propertyName,
    required String propertyAddress,
    String? businessName,
    String? businessAddress,
    required List<Stay> stays,
    DateTimeRange? dateRange,
    bool isFreeTier = false,
    bool hideAppName = false,
    Uint8List? logoImageBytes,
  }) async {
    final pdf = pw.Document();

    final fontTitle = pw.Font.helveticaBold();
    final fontBody = pw.Font.helvetica();
    final fontBodyBold = pw.Font.helveticaBold();

    final pw.MemoryImage? logoImage = hideAppName ? null : await _loadLogo(logoImageBytes);

    // Fetch images in parallel before rendering the PDF pages to avoid blocking.
    final Map<String, Uint8List> guestPhotos = {};
    await Future.wait(
      stays.map((stay) async {
        final guest = stay.person;
        if (guest != null && guest.personPhoto.isNotEmpty) {
          try {
            if (guest.personPhoto.startsWith('http://') ||
                guest.personPhoto.startsWith('https://')) {
              final response = await http
                  .get(Uri.parse(guest.personPhoto))
                  .timeout(const Duration(seconds: 4));
              if (response.statusCode == 200) {
                guestPhotos[guest.id] = response.bodyBytes;
              }
            } else {
              final file = File(guest.personPhoto);
              if (await file.exists()) {
                guestPhotos[guest.id] = await file.readAsBytes();
              }
            }
          } catch (e) {
            debugPrint('Failed to load photo for ${guest.name}: $e');
          }
        }
      }),
    );

    pdf.addPage(
      pw.MultiPage(
        pageTheme: _pageTheme(isFreeTier: isFreeTier, watermarkFont: fontTitle),
        header: (pw.Context context) {
          // On pages after page 1, show a compact running header (height ~20pt)
          if (context.pageNumber > 1) {
            return pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 12),
              padding: const pw.EdgeInsets.only(bottom: 5),
              decoration: pw.BoxDecoration(
                border: pw.Border(
                  bottom: pw.BorderSide(
                    color: PdfColor.fromHex('#D8D5CE'),
                    width: 0.8,
                  ),
                ),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Row(
                    children: [
                      if (logoImage != null) ...[
                        pw.Image(logoImage, width: 14, height: 14),
                        pw.SizedBox(width: 5),
                      ],
                      pw.Text(
                        hideAppName
                            ? 'OFFICIAL GUEST REGISTRATION RECORD'
                            : 'BHAI APP - OFFICIAL GUEST REGISTRATION RECORD',
                        style: pw.TextStyle(
                          font: fontBodyBold,
                          fontSize: 7.5,
                          color: PdfColor.fromHex('#1F2A44'),
                        ),
                      ),
                    ],
                  ),
                  pw.Text(
                    propertyName,
                    style: pw.TextStyle(
                      font: fontBody,
                      fontSize: 7.5,
                      color: PdfColor.fromHex('#64748B'),
                    ),
                  ),
                ],
              ),
            );
          }
          return pw.SizedBox();
        },
        footer: (pw.Context context) {
          return pw.Container(
            margin: const pw.EdgeInsets.only(top: 8),
            padding: const pw.EdgeInsets.only(top: 4),
            decoration: pw.BoxDecoration(
              border: pw.Border(
                top: pw.BorderSide(
                  color: PdfColor.fromHex('#D8D5CE'),
                  width: 1,
                ),
              ),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  hideAppName
                      ? 'Confidential Official Record'
                      : 'Generated securely via Bhai App | Confidential Official Record',
                  style: pw.TextStyle(
                    font: fontBody,
                    fontSize: 8,
                    color: PdfColor.fromHex('#64748B'),
                  ),
                ),
                pw.Text(
                  'Page ${context.pageNumber} of ${context.pagesCount}',
                  style: pw.TextStyle(
                    font: fontBody,
                    fontSize: 8,
                    color: PdfColor.fromHex('#64748B'),
                  ),
                ),
              ],
            ),
          );
        },
        build: (pw.Context context) {
          return [
            // Top Bhai App Branding Bar with Logo (No "Available on Play Store" heading)
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    if (logoImage != null) ...[
                      pw.Container(
                        width: 26,
                        height: 26,
                        decoration: const pw.BoxDecoration(
                          borderRadius:
                              pw.BorderRadius.all(pw.Radius.circular(6)),
                        ),
                        child: pw.ClipRRect(
                          horizontalRadius: 6,
                          verticalRadius: 6,
                          child: pw.Image(logoImage, fit: pw.BoxFit.contain),
                        ),
                      ),
                      pw.SizedBox(width: 8),
                    ],
                    if (!hideAppName) pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: pw.BoxDecoration(
                        color: PdfColor.fromHex('#1F2A44'),
                        borderRadius:
                            const pw.BorderRadius.all(pw.Radius.circular(4)),
                      ),
                      child: pw.Text(
                        'BHAI APP',
                        style: pw.TextStyle(
                          font: fontTitle,
                          fontSize: 11,
                          color: PdfColors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                pw.Text(
                  'Document ID: BA-${DateTime.now().millisecondsSinceEpoch.toString().substring(5)}',
                  style: pw.TextStyle(
                    font: fontBody,
                    fontSize: 8,
                    color: PdfColor.fromHex('#64748B'),
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 10),

            // Header: owner (top-left, emphasised) | camp + date (top-right, normal)
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      if (businessName != null && businessName.isNotEmpty)
                        pw.Text(
                          businessName,
                          style: pw.TextStyle(
                            font: fontBodyBold,
                            fontSize: 13,
                            color: PdfColor.fromHex('#1F2A44'),
                          ),
                        ),
                      if (businessAddress != null && businessAddress.isNotEmpty)
                        pw.Text(
                          businessAddress,
                          style: pw.TextStyle(
                            font: fontBodyBold,
                            fontSize: 9,
                            color: PdfColor.fromHex('#1F2A44'),
                          ),
                        ),
                    ],
                  ),
                ),
                pw.SizedBox(width: 16),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        propertyName,
                        textAlign: pw.TextAlign.right,
                        style: pw.TextStyle(
                          font: fontBody,
                          fontSize: 11,
                          color: PdfColor.fromHex('#2B2B2E'),
                        ),
                      ),
                      pw.Text(
                        propertyAddress,
                        textAlign: pw.TextAlign.right,
                        style: pw.TextStyle(
                          font: fontBody,
                          fontSize: 9,
                          color: PdfColor.fromHex('#2B2B2E'),
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        'Date: ${DateFormat('dd-MMM-yyyy').format(DateTime.now())}',
                        style: pw.TextStyle(font: fontBody, fontSize: 9.5),
                      ),
                      if (dateRange != null)
                        pw.Text(
                          'Period: ${DateFormat('dd/MM/yy').format(dateRange.start)} - ${DateFormat('dd/MM/yy').format(dateRange.end)}',
                          style: pw.TextStyle(font: fontBody, fontSize: 9),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 8),

            // Title
            pw.Text(
              'OFFICIAL GUEST REGISTRATION RECORD',
              style: pw.TextStyle(
                font: fontTitle,
                fontSize: 16,
                color: PdfColor.fromHex('#1F2A44'),
              ),
            ),
            pw.SizedBox(height: 2),
            pw.Text(
              'Verified Resident & Tenant Registration Ledger',
              style: pw.TextStyle(
                font: fontBody,
                fontSize: 9.5,
                color: PdfColor.fromHex('#64748B'),
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Divider(thickness: 1.5, color: PdfColor.fromHex('#1F2A44')),
            pw.SizedBox(height: 8),

            // Statistics Summary
            pw.Container(
              padding:
                  const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 8),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColor.fromHex('#D8D5CE')),
                color: PdfColor.fromHex('#F3F5F4'),
                borderRadius:
                    const pw.BorderRadius.all(pw.Radius.circular(4)),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                children: [
                  _buildStatItem('Total Guests', stays.length.toString(),
                      fontBodyBold, fontBody),
                  _buildStatItem(
                    'Active Checked-in',
                    stays.where((s) => s.status == 'active').length.toString(),
                    fontBodyBold,
                    fontBody,
                  ),
                  _buildStatItem(
                    'Blacklisted Flagged',
                    stays
                        .where((s) => s.person?.isBlacklisted == true)
                        .length
                        .toString(),
                    fontBodyBold,
                    fontBody,
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 12),

            // Guest Ledger Title
            pw.Text(
              'GUEST VERIFICATION RECORDS',
              style: pw.TextStyle(
                font: fontBodyBold,
                fontSize: 11,
                color: PdfColor.fromHex('#1F2A44'),
              ),
            ),
            pw.SizedBox(height: 8),

            // Stays List
            ...stays.map((stay) {
              final guest = stay.person;
              if (guest == null) return pw.SizedBox();

              final photoBytes = guestPhotos[guest.id];
              final image =
                  photoBytes != null ? pw.MemoryImage(photoBytes) : null;

              return pw.Container(
                margin: const pw.EdgeInsets.only(bottom: 9),
                padding: const pw.EdgeInsets.all(7),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(
                      color: PdfColor.fromHex('#D8D5CE'), width: 0.8),
                  borderRadius:
                      const pw.BorderRadius.all(pw.Radius.circular(4)),
                ),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    // Photo Column
                    pw.Container(
                      width: 66,
                      height: 75,
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(
                            color: PdfColor.fromHex('#D8D5CE'), width: 0.8),
                        color: PdfColor.fromHex('#F3F5F4'),
                      ),
                      child: image != null
                          ? pw.Image(image, fit: pw.BoxFit.cover)
                          : pw.Center(
                              child: pw.Text(
                                'NO PHOTO',
                                style:
                                    pw.TextStyle(font: fontBody, fontSize: 7.5),
                                textAlign: pw.TextAlign.center,
                              ),
                            ),
                    ),
                    pw.SizedBox(width: 9),

                    // Primary Guest Info Column
                    pw.Expanded(
                      flex: 3,
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            guest.name.toUpperCase(),
                            style: pw.TextStyle(
                              font: fontBodyBold,
                              fontSize: 10.5,
                              color: PdfColor.fromHex('#1F2A44'),
                            ),
                          ),
                          pw.SizedBox(height: 1.5),
                          pw.Text('Father: ${guest.fatherName}',
                              style: pw.TextStyle(
                                  font: fontBody, fontSize: 8.5)),
                          pw.Text(
                              'DOB: ${DateFormat('dd-MMM-yyyy').format(guest.dob)}',
                              style: pw.TextStyle(
                                  font: fontBody, fontSize: 8.5)),
                          pw.Text('Mobile: ${guest.mobileNo}',
                              style: pw.TextStyle(
                                  font: fontBody, fontSize: 8.5)),
                          pw.Text(
                            'Aadhaar: ${guest.aadhaarNo.replaceAllMapped(RegExp(r'.{4}'), (match) => '${match.group(0)} ')}',
                            style: pw.TextStyle(
                                font: fontBodyBold, fontSize: 8.5),
                          ),
                        ],
                      ),
                    ),

                    // Stay & Police Details Column
                    pw.Expanded(
                      flex: 3,
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text('Room No: ${stay.room?.roomNumber ?? 'N/A'}',
                              style: pw.TextStyle(
                                  font: fontBodyBold, fontSize: 9.5)),
                          pw.SizedBox(height: 1.5),
                          pw.Text(
                            'Check-in: ${DateFormat('dd-MMM-yyyy hh:mm a').format(stay.checkInDate)}',
                            style: pw.TextStyle(
                                font: fontBody, fontSize: 8.5),
                          ),
                          pw.Text(
                            stay.checkOutDate != null
                                ? 'Check-out: ${DateFormat('dd-MMM-yyyy hh:mm a').format(stay.checkOutDate!)}'
                                : 'Check-out: Active Guest',
                            style: pw.TextStyle(
                                font: fontBody, fontSize: 8.5),
                          ),
                          pw.Text(
                              'Police Circle: ${guest.policeStationCircle}',
                              style: pw.TextStyle(
                                  font: fontBody, fontSize: 8.5)),
                          pw.Text(
                            'Address: ${guest.address}, ${guest.city}, ${guest.state} - ${guest.pincode}',
                            style: pw.TextStyle(font: fontBody, fontSize: 8),
                            maxLines: 2,
                          ),
                        ],
                      ),
                    ),

                    // Status Flag Column
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(
                              horizontal: 6, vertical: 3),
                          decoration: pw.BoxDecoration(
                            color: stay.status == 'active'
                                ? PdfColor.fromHex('#2F6F5E')
                                : PdfColor.fromHex('#2B2B2E'),
                            borderRadius:
                                const pw.BorderRadius.all(pw.Radius.circular(2)),
                          ),
                          child: pw.Text(
                            stay.status == 'active'
                                ? 'CHECKED-IN'
                                : 'CHECKED-OUT',
                            style: pw.TextStyle(
                                font: fontBodyBold,
                                fontSize: 7.5,
                                color: PdfColors.white),
                          ),
                        ),
                        pw.SizedBox(height: 8),
                        if (guest.isBlacklisted)
                          pw.Container(
                            padding: const pw.EdgeInsets.symmetric(
                                horizontal: 6, vertical: 3),
                            decoration: pw.BoxDecoration(
                              color: PdfColor.fromHex('#8C2F2F'),
                              borderRadius: const pw.BorderRadius.all(
                                  pw.Radius.circular(2)),
                            ),
                            child: pw.Text(
                              'BLACKLISTED',
                              style: pw.TextStyle(
                                  font: fontBodyBold,
                                  fontSize: 7.5,
                                  color: PdfColors.white),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              );
            }),
          ];
        },
      ),
    );

    return pdf.save();
  }

  pw.Widget _buildStatItem(
      String label, String value, pw.Font fontValue, pw.Font fontLabel,
      {double scale = 1}) {
    return pw.Column(
      children: [
        pw.Text(
          value,
          style: pw.TextStyle(
              font: fontValue, fontSize: 13 * scale, color: PdfColor.fromHex('#1F2A44')),
        ),
        pw.Text(
          label,
          style: pw.TextStyle(
              font: fontLabel, fontSize: 8 * scale, color: PdfColor.fromHex('#2B2B2E')),
        ),
      ],
    );
  }

  /// Bhai App logo from the given bytes, else the bundled asset.
  Future<pw.MemoryImage?> _loadLogo([Uint8List? bytes]) async {
    if (bytes == null) {
      try {
        final byteData = await rootBundle.load('assets/logo.png');
        bytes = byteData.buffer.asUint8List();
      } catch (e) {
        // Fallback to direct file read if running in tests or if bundle lookup fails
        try {
          final logoFile = File('assets/logo.png');
          if (await logoFile.exists()) {
            bytes = await logoFile.readAsBytes();
          }
        } catch (_) {}
      }
    }
    return bytes != null ? pw.MemoryImage(bytes) : null;
  }

  /// A4 page, with the diagonal Bhai App watermark on the free tier.
  pw.PageTheme _pageTheme({
    required bool isFreeTier,
    required pw.Font watermarkFont,
  }) {
    return pw.PageTheme(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.symmetric(horizontal: 28, vertical: 28),
      buildBackground: (pw.Context context) {
        if (!isFreeTier) return pw.SizedBox();
        return pw.FullPage(
          ignoreMargins: true,
          child: pw.Center(
            child: pw.Transform.rotate(
              angle: -math.pi / 4,
              child: pw.Text(
                'Bhai App',
                style: pw.TextStyle(
                  font: watermarkFont,
                  fontSize: 88,
                  color: PdfColor.fromHex('#E2E8F0'),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// "Cash to Receive": everyone whose payment is pending and how much they owe.
  /// Guests staying now and guests who checked out unpaid are listed separately,
  /// so the first subtotal matches the dashboard's TO RECEIVE card.
  Future<Uint8List> generateCashToReceiveReport({
    required List<CashToReceiveEntry> entries,
    String? businessName,
    String? businessAddress,
    bool isFreeTier = false,
    bool hideAppName = false,
    Uint8List? logoImageBytes,
  }) async {
    final pdf = pw.Document();
    final font = pw.Font.helvetica();
    final fontBold = pw.Font.helveticaBold();
    final navy = PdfColor.fromHex('#1F2A44');
    final grey = PdfColor.fromHex('#64748B');
    final line = PdfColor.fromHex('#D8D5CE');
    final logoImage = hideAppName ? null : await _loadLogo(logoImageBytes);
    final now = DateTime.now();

    // The built-in PDF fonts only cover Latin letters, so names typed in Hindi etc.
    // are drawn by the phone's own text engine and placed in the PDF as images.
    final drawnText = <String, pw.MemoryImage>{};
    for (final text in {
      ?businessName,
      ?businessAddress,
      for (final e in entries) ...[e.guestName, e.propertyName],
    }) {
      if (text.runes.any((c) => c > 0xFF)) {
        drawnText[text] = await _drawText(text);
      }
    }
    pw.Widget label(String text, pw.TextStyle style, {pw.TextAlign? align}) {
      final image = drawnText[text];
      if (image == null) return pw.Text(text, style: style, textAlign: align);
      return pw.Image(image, height: style.fontSize! * 1.5);
    }

    final current = entries.where((e) => !e.isCheckedOut).toList();
    final checkedOut = entries.where((e) => e.isCheckedOut).toList();
    double sum(List<CashToReceiveEntry> list) =>
        list.fold(0.0, (total, e) => total + e.pending);

    List<pw.Widget> section(String title, List<CashToReceiveEntry> list) {
      if (list.isEmpty) return const [];
      return [
        pw.SizedBox(height: 14),
        pw.Text(
          '$title (${list.length})',
          style: pw.TextStyle(font: fontBold, fontSize: 13, color: navy),
        ),
        pw.SizedBox(height: 6),
        pw.TableHelper.fromTextArray(
          headers: const [
            '#',
            'Guest',
            'Room',
            'Stay',
            'Rent (Rs.)',
            'Paid (Rs.)',
            'To receive (Rs.)',
          ],
          data: [
            for (var i = 0; i < list.length; i++)
              [
                '${i + 1}',
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    label(list[i].guestName,
                        pw.TextStyle(font: fontBold, fontSize: 11.5)),
                    if (list[i].mobileNo.isNotEmpty)
                      pw.Text(list[i].mobileNo,
                          style: pw.TextStyle(font: font, fontSize: 11)),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    if (list[i].roomNumber.isNotEmpty)
                      pw.Text('Room ${list[i].roomNumber}',
                          style: pw.TextStyle(font: fontBold, fontSize: 10.5)),
                    if (list[i].propertyName.isNotEmpty)
                      label(list[i].propertyName,
                          pw.TextStyle(font: font, fontSize: 10)),
                  ],
                ),
                _stayPeriod(list[i]),
                _amount(list[i].totalDue),
                _amount(list[i].totalPaid),
                pw.Text(_amount(list[i].pending),
                    style: pw.TextStyle(font: fontBold, fontSize: 11.5)),
              ],
          ],
          border: pw.TableBorder(
            horizontalInside: pw.BorderSide(color: line, width: 0.6),
            bottom: pw.BorderSide(color: line, width: 0.6),
          ),
          headerStyle:
              pw.TextStyle(font: fontBold, fontSize: 10, color: PdfColors.white),
          headerDecoration: pw.BoxDecoration(color: navy),
          cellStyle: pw.TextStyle(font: font, fontSize: 10),
          cellPadding:
              const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 7),
          headerAlignment: pw.Alignment.centerLeft,
          cellAlignment: pw.Alignment.centerLeft,
          cellAlignments: const {
            4: pw.Alignment.centerRight,
            5: pw.Alignment.centerRight,
            6: pw.Alignment.centerRight,
          },
          columnWidths: const {
            0: pw.FixedColumnWidth(28),
            1: pw.FlexColumnWidth(1.4),
            2: pw.FlexColumnWidth(1),
            3: pw.FixedColumnWidth(84),
            4: pw.FixedColumnWidth(68),
            5: pw.FixedColumnWidth(68),
            6: pw.FixedColumnWidth(96),
          },
        ),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            'Subtotal: ${_rupees(sum(list))}',
            style: pw.TextStyle(font: fontBold, fontSize: 12, color: navy),
          ),
        ),
      ];
    }

    pdf.addPage(
      pw.MultiPage(
        maxPages: 200,
        pageTheme: _pageTheme(isFreeTier: isFreeTier, watermarkFont: fontBold),
        footer: (context) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 8),
          padding: const pw.EdgeInsets.only(top: 4),
          decoration: pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: line, width: 1)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                hideAppName ? 'Cash to Receive' : 'Generated via Bhai App | Cash to Receive',
                style: pw.TextStyle(font: font, fontSize: 8, color: grey),
              ),
              pw.Text(
                'Page ${context.pageNumber} of ${context.pagesCount}',
                style: pw.TextStyle(font: font, fontSize: 8, color: grey),
              ),
            ],
          ),
        ),
        build: (context) => [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              if (logoImage != null) ...[
                pw.Image(logoImage, width: 34, height: 34),
                pw.SizedBox(width: 10),
              ],
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'CASH TO RECEIVE',
                      style: pw.TextStyle(
                          font: fontBold, fontSize: 20, color: navy),
                    ),
                    pw.Text(
                      'Guests with pending payments as of ${DateFormat('dd-MMM-yyyy hh:mm a').format(now)}',
                      style: pw.TextStyle(font: font, fontSize: 10.5, color: grey),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(width: 12),
              pw.ConstrainedBox(
                constraints: const pw.BoxConstraints(maxWidth: 190),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    if (businessName != null && businessName.isNotEmpty)
                      label(
                        businessName,
                        pw.TextStyle(font: fontBold, fontSize: 12, color: navy),
                        align: pw.TextAlign.right,
                      ),
                    if (businessAddress != null && businessAddress.isNotEmpty)
                      label(
                        businessAddress,
                        pw.TextStyle(font: font, fontSize: 10),
                        align: pw.TextAlign.right,
                      ),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 6),
          pw.Divider(thickness: 1.5, color: navy),
          pw.SizedBox(height: 6),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: line),
              color: PdfColor.fromHex('#F3F5F4'),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
              children: [
                _buildStatItem(
                    'Total to receive', _rupees(sum(entries)), fontBold, font,
                    scale: 1.35),
                _buildStatItem(
                    'Staying now', _rupees(sum(current)), fontBold, font,
                    scale: 1.35),
                _buildStatItem('Checked out, unpaid', _rupees(sum(checkedOut)),
                    fontBold, font,
                    scale: 1.35),
              ],
            ),
          ),
          if (entries.isEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 24),
              child: pw.Center(
                child: pw.Text(
                  'No pending payments.',
                  style: pw.TextStyle(font: font, fontSize: 11, color: grey),
                ),
              ),
            ),
          ...section('STAYING NOW', current),
          ...section('CHECKED OUT, UNPAID', checkedOut),
        ],
      ),
    );

    return pdf.save();
  }

  /// Draws one line of text with the device fonts (any script) as a sharp PNG.
  Future<pw.MemoryImage> _drawText(String text) async {
    const fontSize = 48.0;
    final builder = ui.ParagraphBuilder(
      ui.ParagraphStyle(maxLines: 1, fontSize: fontSize),
    )
      ..pushStyle(ui.TextStyle(color: const ui.Color(0xFF000000), fontSize: fontSize))
      ..addText(text);
    final paragraph = builder.build()
      ..layout(const ui.ParagraphConstraints(width: 4000));
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawParagraph(paragraph, ui.Offset.zero);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      math.max(1, paragraph.longestLine.ceil()),
      math.max(1, paragraph.height.ceil()),
    );
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    paragraph.dispose();
    return pw.MemoryImage(png!.buffer.asUint8List());
  }

  String _stayPeriod(CashToReceiveEntry e) {
    final fmt = DateFormat('dd-MMM-yyyy');
    final from = fmt.format(e.checkInDate.toLocal());
    if (!e.isCheckedOut || e.checkOutDate == null) return 'From\n$from';
    return '$from to\n${fmt.format(e.checkOutDate!.toLocal())}';
  }

  /// "Rs." because the PDF's built-in Helvetica has no rupee sign.
  String _rupees(double v) => 'Rs. ${_amount(v)}';

  String _amount(double v) {
    final whole = v == v.roundToDouble();
    return NumberFormat(whole ? '#,##,##0' : '#,##,##0.00', 'en_IN').format(v);
  }
}
