import 'dart:io';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';

/// يولّد PDF احترافي فخم لإقرار جمركي واحد، بتنسيق شبكي منظم (حقول محاطة
/// بإطارات) يطابق قالب الإقرار المعتمد: رأس المكتب، بيانات البيان، بيانات
/// المستورد والمورد، بيانات الشحنة، بيانات السائق، بيانات الفاتورة، جدول
/// البضائع، كشف رسوم HS Code، الرسوم الثابتة والغرامات، المجاميع، والتوقيع.
class DeclarationPdfGenerator {
  static final currencyFormatter = NumberFormat('#,##0.00');
  static final yerFormatter = NumberFormat('#,##0');

  // الهوية اللونية الفخمة (كحلي + ذهبي) - مطابقة لألوان التطبيق
  static const PdfColor navy = PdfColor.fromInt(0xFF1B2A4A);
  static const PdfColor gold = PdfColor.fromInt(0xFFD4AF37);
  static const PdfColor goldLight = PdfColor.fromInt(0xFFF4D03F);
  static const PdfColor lightTint = PdfColor.fromInt(0xFFF7F5EE);
  static const PdfColor rowAlt = PdfColor.fromInt(0xFFFAF8F2);
  static const PdfColor textGrey = PdfColor.fromInt(0xFF6C757D);
  static const PdfColor fieldBorder = PdfColor.fromInt(0xFFD9DEE6);

  static Future<File> generate({
    required Map<String, dynamic> office,
    required Map<String, dynamic> declaration,
    required List<Map<String, dynamic>> items,
    required Map<String, dynamic> feeBreakdownJson,
    String? representativeName,
    String? approvalDate,
    List<Map<String, dynamic>> attachments = const [],
  }) async {
    final arabicFont = pw.Font.ttf(await rootBundle.load('assets/fonts/Arabic-Regular.ttf'));
    final arabicFontBold = pw.Font.ttf(await rootBundle.load('assets/fonts/Arabic-Bold.ttf'));

    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: arabicFont, bold: arabicFontBold),
    );

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.fromLTRB(22, 20, 22, 20),
        footer: (context) => _buildFooter(context),
        build: (context) => [
          _buildHeader(office, declaration),
          pw.SizedBox(height: 4),
          pw.Center(
            child: pw.Text('إقرار جمركي', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: navy)),
          ),
          pw.SizedBox(height: 12),

          _boxedSection('بيانات البيان', [
            _fieldGrid(4, [
              _F('نوع البيان', declaration['statement_type']),
              _F('رقم البيان', declaration['statement_number']),
              _F('تاريخ البيان', declaration['statement_date']),
              _F('المركز الجمركي', declaration['customs_center_name'] ?? declaration['customs_center']),
            ]),
          ]),
          pw.SizedBox(height: 8),

          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: _boxedSection('بيانات المستورد', [
                  _fieldGrid(1, [
                    _F('اسم المستورد', declaration['importer_name']),
                    _F('الرقم الضريبي', declaration['importer_tax_number']),
                    _F('رقم السجل التجاري', declaration['importer_commercial_register']),
                    _F('العنوان', declaration['importer_address']),
                    _F('الهاتف', declaration['importer_phone']),
                  ]),
                ]),
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(
                child: _boxedSection('بيانات المورد', [
                  _fieldGrid(1, [
                    _F('اسم المورد', declaration['supplier_name']),
                    _F('الدولة', declaration['supplier_country']),
                    _F('العنوان', declaration['supplier_address']),
                    _F('الهاتف', declaration['supplier_phone']),
                  ]),
                ]),
              ),
            ],
          ),
          pw.SizedBox(height: 8),

          _boxedSection('بيانات الشحنة ووسيلة النقل', [
            _fieldGrid(4, [
              _F('بلد المنشأ', declaration['origin_country']),
              _F('بلد التصدير', declaration['export_country']),
              _F('نوع الشحنة', declaration['shipment_type']),
              _F('وسيلة النقل', declaration['transport_method']),
              _F('اسم السفينة', declaration['vessel_name']),
              _F('رقم الحاوية', declaration['container_number']),
            ]),
          ]),
          pw.SizedBox(height: 8),

          if (_hasDriverInfo(declaration)) ...[
            _boxedSection('بيانات السائق', [
              _fieldGrid(4, [
                _F('اسم السائق', declaration['driver_name']),
                _F('رقم الهوية / البطاقة', declaration['driver_id_number']),
                _F('رقم الإقامة / بطاقة السائق', declaration['driver_residency_number']),
                _F('رقم الهاتف', declaration['driver_phone']),
                _F('رقم اللوحة', declaration['plate_number']),
              ]),
            ]),
            pw.SizedBox(height: 8),
          ],

          _boxedSection('بيانات الفاتورة', [
            _fieldGrid(3, [
              _F('رقم الفاتورة', declaration['invoice_number']),
              _F('تاريخ الفاتورة', declaration['invoice_date']),
              _F('العملة', declaration['currency']),
              _F('قيمة الفاتورة', currencyFormatter.format((declaration['invoice_value_usd'] as num?) ?? 0)),
              _F('سعر الصرف', currencyFormatter.format((declaration['exchange_rate'] as num?) ?? 0)),
              _F('القيمة بالريال', yerFormatter.format(((declaration['invoice_value_usd'] as num?) ?? 0) * ((declaration['exchange_rate'] as num?) ?? 0))),
            ]),
          ]),
          pw.SizedBox(height: 14),

          _sectionLabel('بيانات الأصناف'),
          pw.SizedBox(height: 6),
          _buildItemsTable(items),
          pw.SizedBox(height: 14),

          _sectionLabel('كشف الرسوم حسب التعرفة الجمركية (HS Code)'),
          pw.SizedBox(height: 6),
          _buildFeesTable(feeBreakdownJson),
          pw.SizedBox(height: 12),

          pw.Align(alignment: pw.Alignment.centerLeft, child: _buildTotals(feeBreakdownJson, declaration)),
          pw.SizedBox(height: 26),
          _buildSignature(office, representativeName, approvalDate),
        ],
      ),
    );

    // ملحق: صفحة فاصلة + المرفقات المصوَّرة (صور فقط)
    final imageAttachments = attachments.where((a) {
      final ext = (a['file_extension'] as String? ?? '').toLowerCase();
      return ext == 'jpg' || ext == 'jpeg' || ext == 'png' || ext == 'webp';
    }).toList();

    if (imageAttachments.isNotEmpty) {
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(28),
          build: (context) => _buildAttachmentsSeparator(declaration, imageAttachments.length),
        ),
      );

      for (var i = 0; i < imageAttachments.length; i++) {
        final att = imageAttachments[i];
        final filePath = att['file_path'] as String;
        final file = File(filePath);
        if (!await file.exists()) continue;
        final bytes = await file.readAsBytes();

        pdf.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            margin: const pw.EdgeInsets.all(20),
            build: (context) => pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 10),
                  decoration: pw.BoxDecoration(color: navy, borderRadius: pw.BorderRadius.circular(4)),
                  child: pw.Text(
                    'المرفق رقم ${i + 1}  -  ${_documentTypeLabel(att['document_type'] as String?)} (${att['file_name'] ?? ''})',
                    style: pw.TextStyle(color: PdfColors.white, fontSize: 11, fontWeight: pw.FontWeight.bold),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                pw.SizedBox(height: 10),
                pw.Expanded(
                  child: pw.Container(
                    decoration: pw.BoxDecoration(border: pw.Border.all(color: gold, width: 1)),
                    padding: const pw.EdgeInsets.all(6),
                    child: pw.Image(pw.MemoryImage(bytes), fit: pw.BoxFit.contain),
                  ),
                ),
              ],
            ),
          ),
        );
      }
    }

    return _saveAndGetFile(pdf, 'اقرار_${declaration['declaration_number'] ?? ''}.pdf');
  }

  static bool _hasDriverInfo(Map<String, dynamic> d) {
    return (d['driver_name'] as String?)?.isNotEmpty == true ||
        (d['plate_number'] as String?)?.isNotEmpty == true;
  }

  static String _documentTypeLabel(String? type) {
    const labels = {
      'invoice': 'الفاتورة',
      'bill_of_lading': 'بوليصة الشحن',
      'certificate_of_origin': 'شهادة المنشأ',
      'packing_list': 'قائمة التعبئة',
      'customs_declaration': 'البيان الجمركي',
      'other': 'أخرى',
    };
    return labels[type] ?? (type ?? 'مستند');
  }

  // ============ عناصر بناء أساسية ============

  static pw.Widget _sectionLabel(String title) {
    return pw.Row(
      children: [
        pw.Container(width: 4, height: 16, color: gold),
        pw.SizedBox(width: 8),
        pw.Text(title, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: navy)),
        pw.SizedBox(width: 8),
        pw.Expanded(child: pw.Container(height: 0.7, color: PdfColors.grey300)),
      ],
    );
  }

  static pw.Widget _boxedSection(String title, List<pw.Widget> children) {
    return pw.Container(
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: fieldBorder, width: 0.8),
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 8),
            decoration: const pw.BoxDecoration(color: navy),
            child: pw.Text(title, style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white)),
          ),
          ...children,
        ],
      ),
    );
  }

  /// حقل بيانات واحد (تسمية صغيرة + قيمة بارزة) بإطار خفيف، يُستخدم داخل شبكة.
  static pw.Widget _fieldBox(_F f) {
    return pw.Container(
      constraints: const pw.BoxConstraints(minHeight: 32),
      padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 7),
      decoration: const pw.BoxDecoration(
        border: pw.Border(right: pw.BorderSide(color: fieldBorder, width: 0.6), bottom: pw.BorderSide(color: fieldBorder, width: 0.6)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        mainAxisAlignment: pw.MainAxisAlignment.center,
        children: [
          pw.Text(f.label, style: pw.TextStyle(fontSize: 7.5, color: textGrey)),
          pw.SizedBox(height: 2),
          pw.Text('${f.value ?? '-'}', style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.black)),
        ],
      ),
    );
  }

  static pw.Widget _fieldGrid(int columns, List<_F> fields) {
    final rows = <pw.Widget>[];
    for (var i = 0; i < fields.length; i += columns) {
      final rowFields = fields.skip(i).take(columns).toList();
      while (rowFields.length < columns) {
        rowFields.add(_F('', ''));
      }
      rows.add(pw.Row(children: rowFields.map((f) => pw.Expanded(child: _fieldBox(f))).toList()));
    }
    return pw.Column(children: rows);
  }

  static pw.Widget _buildAttachmentsSeparator(Map<String, dynamic> declaration, int count) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      mainAxisAlignment: pw.MainAxisAlignment.center,
      children: [
        pw.Container(width: 70, height: 3, color: gold),
        pw.SizedBox(height: 18),
        pw.Text('مرفقات الإقرار الجمركي', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: navy)),
        pw.SizedBox(height: 18),
        pw.Container(width: 70, height: 3, color: gold),
        pw.SizedBox(height: 30),
        _sepRow('رقم البيان', declaration['statement_number'] as String?),
        _sepRow('رقم الفاتورة', declaration['invoice_number'] as String?),
        _sepRow('المستورد', declaration['importer_name'] as String?),
        _sepRow('عدد المرفقات', count.toString()),
      ],
    );
  }

  static pw.Widget _sepRow(String label, String? value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 5),
      child: pw.Text('$label: ${value ?? '-'}', style: const pw.TextStyle(fontSize: 13)),
    );
  }

  static pw.Widget _buildHeader(Map<String, dynamic> office, Map<String, dynamic> declaration) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      decoration: pw.BoxDecoration(
        color: navy,
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: gold, width: 1.2),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Expanded(
            flex: 3,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('رقم البيان: ${declaration['statement_number'] ?? '-'}', style: pw.TextStyle(fontSize: 9, color: goldLight)),
                pw.SizedBox(height: 3),
                pw.Text('التاريخ: ${declaration['statement_date'] ?? '-'}', style: pw.TextStyle(fontSize: 9, color: goldLight)),
              ],
            ),
          ),
          pw.Expanded(
            flex: 5,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Text(
                  office['office_name'] as String? ?? 'مكتب التخليص الجمركي',
                  style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                  textAlign: pw.TextAlign.center,
                ),
                pw.SizedBox(height: 4),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.center,
                  children: [
                    if ((office['license_number'] as String?)?.isNotEmpty == true)
                      pw.Text('ترخيص رقم: ${office['license_number']}    ', style: pw.TextStyle(fontSize: 8.5, color: goldLight)),
                    if ((office['phone'] as String?)?.isNotEmpty == true)
                      pw.Text('هاتف: ${office['phone']}', style: pw.TextStyle(fontSize: 8.5, color: goldLight)),
                  ],
                ),
              ],
            ),
          ),
          pw.Expanded(
            flex: 2,
            child: pw.Align(
              alignment: pw.Alignment.centerLeft,
              child: pw.Container(
                width: 46,
                height: 46,
                decoration: pw.BoxDecoration(shape: pw.BoxShape.circle, border: pw.Border.all(color: gold, width: 1.4)),
                alignment: pw.Alignment.center,
                child: pw.Text('DBK', style: pw.TextStyle(fontSize: 9, color: gold, fontWeight: pw.FontWeight.bold)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildItemsTable(List<Map<String, dynamic>> items) {
    return pw.TableHelper.fromTextArray(
      headers: ['#', 'HS Code', 'التسمية', 'المنشأ', 'نوع الطرد', 'عدد الطرود', 'وزن قائم', 'وزن صافي', 'القيمة', 'قاعدة الاحتساب'],
      data: items.asMap().entries.map((entry) {
        final i = entry.key + 1;
        final item = entry.value;
        return [
          i.toString(),
          item['hs_code'] ?? '',
          item['item_name'] ?? '',
          item['origin_country'] ?? '-',
          item['package_type'] ?? '-',
          (item['packages_count'] ?? '-').toString(),
          (item['gross_weight'] != null) ? currencyFormatter.format(item['gross_weight']) : '-',
          (item['net_weight'] != null) ? currencyFormatter.format(item['net_weight']) : '-',
          currencyFormatter.format((item['value'] as num?) ?? 0),
          (item['local_value'] != null) ? yerFormatter.format(item['local_value']) : '-',
        ];
      }).toList(),
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8, color: PdfColors.white),
      headerDecoration: const pw.BoxDecoration(color: navy),
      cellStyle: const pw.TextStyle(fontSize: 8),
      cellAlignment: pw.Alignment.center,
      oddRowDecoration: const pw.BoxDecoration(color: rowAlt),
      border: pw.TableBorder.all(width: 0.4, color: PdfColors.grey300),
      cellPadding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 3),
    );
  }

  static pw.Widget _buildFeesTable(Map<String, dynamic> breakdown) {
    final relativeFees = (breakdown['relativeFees'] as List?) ?? [];
    final fixedFees = (breakdown['fixedFees'] as List?) ?? [];
    final totalRelative = (breakdown['totalRelativeFees'] as num?) ?? 0;

    final rows = <List<String>>[];
    for (final fee in relativeFees) {
      rows.add([
        fee['code'] ?? '',
        fee['name'] ?? '',
        fee['calculationBase'] ?? '-',
        '${fee['rate']}%',
        yerFormatter.format((fee['amount'] as num?) ?? 0),
      ]);
    }

    final table = pw.TableHelper.fromTextArray(
      headers: ['الرمز', 'اسم الرسم', 'أساس الاحتساب', 'النسبة %', 'قيمة الرسم (ريال)'],
      data: rows,
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: PdfColors.white),
      headerDecoration: const pw.BoxDecoration(color: navy),
      cellStyle: const pw.TextStyle(fontSize: 9),
      cellAlignment: pw.Alignment.center,
      oddRowDecoration: const pw.BoxDecoration(color: rowAlt),
      border: pw.TableBorder.all(width: 0.4, color: PdfColors.grey300),
      cellPadding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 4),
    );

    final relativeTotalRow = pw.Container(
      decoration: const pw.BoxDecoration(color: lightTint, border: pw.Border(bottom: pw.BorderSide(color: fieldBorder, width: 0.4), left: pw.BorderSide(color: fieldBorder, width: 0.4), right: pw.BorderSide(color: fieldBorder, width: 0.4))),
      padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 10),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text('إجمالي الرسوم النسبية', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: navy)),
          pw.Text('${yerFormatter.format(totalRelative)} ر.ي', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: navy)),
        ],
      ),
    );

    if (fixedFees.isEmpty) {
      return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [table, relativeTotalRow]);
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        table,
        relativeTotalRow,
        pw.SizedBox(height: 10),
        _sectionLabel('الرسوم الثابتة للصنف'),
        pw.SizedBox(height: 6),
        pw.TableHelper.fromTextArray(
          headers: ['الرمز', 'اسم الرسم', 'القيمة (ريال)'],
          data: fixedFees.map((fee) => [fee['code'] ?? '', fee['name'] ?? '', yerFormatter.format((fee['amount'] as num?) ?? 0)]).toList(),
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: PdfColors.white),
          headerDecoration: const pw.BoxDecoration(color: navy),
          cellStyle: const pw.TextStyle(fontSize: 9),
          cellAlignment: pw.Alignment.center,
          oddRowDecoration: const pw.BoxDecoration(color: rowAlt),
          border: pw.TableBorder.all(width: 0.4, color: PdfColors.grey300),
          cellPadding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 4),
        ),
      ],
    );
  }

  static pw.Widget _buildTotals(Map<String, dynamic> breakdown, Map<String, dynamic> declaration) {
    final totalRelative = (breakdown['totalRelativeFees'] as num?) ?? 0;
    final totalFixed = (breakdown['totalFixedFees'] as num?) ?? 0;
    final penalties = (declaration['penalties_amount'] as num?) ?? 0;
    final grandTotal = ((breakdown['grandTotal'] as num?) ?? 0) + penalties;

    row(String label, num value, {bool bold = false, PdfColor? color}) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 3),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(label, style: pw.TextStyle(fontSize: 11, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal, color: color ?? PdfColors.black)),
              pw.Text('${yerFormatter.format(value)} ر.ي', style: pw.TextStyle(fontSize: 11, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal, color: color ?? PdfColors.black)),
            ],
          ),
        );

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 10, horizontal: 14),
      width: 270,
      decoration: pw.BoxDecoration(
        color: lightTint,
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: gold, width: 1),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          row('إجمالي الرسوم النسبية', totalRelative),
          row('إجمالي الرسوم الثابتة', totalFixed),
          if (penalties > 0) row('الغرامات', penalties, color: PdfColors.red800),
          pw.Container(margin: const pw.EdgeInsets.symmetric(vertical: 6), height: 1, color: gold),
          row('إجمالي المبلغ المستحق', grandTotal, bold: true, color: navy),
        ],
      ),
    );
  }

  static pw.Widget _buildSignature(Map<String, dynamic> office, String? representativeName, String? approvalDate) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(14),
      decoration: pw.BoxDecoration(
        color: lightTint,
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: navy, width: 1.2),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('مكتب التخليص: ${office['office_name'] ?? '-'}', style: const pw.TextStyle(fontSize: 10)),
              pw.Text('المندوب: ${representativeName ?? '-'}', style: const pw.TextStyle(fontSize: 10)),
              pw.Text('تاريخ الاعتماد: ${approvalDate ?? '-'}', style: const pw.TextStyle(fontSize: 10)),
            ],
          ),
          pw.Column(
            children: [
              pw.Container(
                width: 72,
                height: 72,
                decoration: pw.BoxDecoration(shape: pw.BoxShape.circle, border: pw.Border.all(color: navy, width: 1.6)),
                alignment: pw.Alignment.center,
                padding: const pw.EdgeInsets.all(6),
                child: pw.Text(
                  'تم التدقيق\nوالمصادقة',
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold, color: navy),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildFooter(pw.Context context) {
    return pw.Column(
      children: [
        pw.Container(height: 0.8, color: gold, margin: const pw.EdgeInsets.only(bottom: 6)),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text('صفحة ${context.pageNumber} من ${context.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: textGrey)),
            pw.Text('© يوسف عبدالله ناصر  -  للتواصل: 775477377', style: const pw.TextStyle(fontSize: 8, color: textGrey)),
          ],
        ),
      ],
    );
  }

  static Future<File> _saveAndGetFile(pw.Document pdf, String fileName) async {
    final output = await getTemporaryDirectory();
    final file = File('${output.path}/$fileName');
    await file.writeAsBytes(await pdf.save());
    return file;
  }
}

/// زوج تسمية/قيمة لحقل واحد في الشبكة.
class _F {
  final String label;
  final dynamic value;
  const _F(this.label, this.value);
}
