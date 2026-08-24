import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/database/database_helper.dart';

/// دليل التعرفة الجمركية المرجعي: بحث في أكثر من 13 ألف بند HS Code
/// (مستورد من مصدر مرجعي خارجي). القيم الرقمية هنا "مرجعية" فقط وغير
/// موثّقة - لا تُستخدم تلقائيًا في حساب الرسوم الفعلي للإقرار؛ ذلك يبقى
/// عبر "إعدادات رسوم HS Code" التي يُدخلها المستخدم يدويًا بنفسه.
///
/// إن مُرِّر [pickMode] بـ true، يعمل كنافذة اختيار: النقر على نتيجة يُعيد
/// خريطة {'hs_code', 'description_ar'} عبر Navigator.pop بدل فتح التفاصيل.
class TariffReferenceScreen extends StatefulWidget {
  final bool pickMode;
  const TariffReferenceScreen({super.key, this.pickMode = false});

  @override
  State<TariffReferenceScreen> createState() => _TariffReferenceScreenState();
}

class _TariffReferenceScreenState extends State<TariffReferenceScreen> {
  final _dbHelper = DatabaseHelper();
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _results = [];
  bool _isLoading = true;
  bool _isImporting = false;
  int _totalCount = 0;
  static const _resultLimit = 50;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    setState(() => _isImporting = true);
    final imported = await _dbHelper.importTariffReferenceIfNeeded();
    if (mounted && imported > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم تحميل دليل التعرفة (${NumberFormat('#,##0').format(imported)} بند) لأول مرة')),
      );
    }
    if (mounted) setState(() => _isImporting = false);
    await _loadCount();
    await _search('');
  }

  Future<void> _loadCount() async {
    final db = await _dbHelper.database;
    final result = await db.rawQuery('SELECT COUNT(*) as c FROM tariff_reference WHERE is_active = 1');
    if (mounted) setState(() => _totalCount = (result.first['c'] as int?) ?? 0);
  }

  Future<void> _search(String query) async {
    setState(() => _isLoading = true);
    final db = await _dbHelper.database;
    final trimmed = query.trim();

    List<Map<String, dynamic>> results;
    if (trimmed.isEmpty) {
      results = await db.query(
        'tariff_reference',
        where: 'is_active = 1',
        orderBy: 'hs_code ASC',
        limit: _resultLimit,
      );
    } else {
      results = await db.query(
        'tariff_reference',
        where: 'is_active = 1 AND (hs_code LIKE ? OR old_code LIKE ? OR description_ar LIKE ?)',
        whereArgs: ['$trimmed%', '$trimmed%', '%$trimmed%'],
        orderBy: 'hs_code ASC',
        limit: _resultLimit,
      );
    }

    if (mounted) {
      setState(() {
        _results = results;
        _isLoading = false;
      });
    }
  }

  void _showDetails(Map<String, dynamic> item) {
    final rate = item['reference_rate'] as num?;
    final verified = (item['rate_verified'] as int?) == 1;
    final rateController = TextEditingController(text: rate?.toString() ?? '');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) {
          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(context).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item['hs_code'] as String, style: GoogleFonts.cairo(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.primary)),
                  if ((item['old_code'] as String?)?.isNotEmpty == true)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('الكود القديم: ${item['old_code']}', style: GoogleFonts.cairo(fontSize: 12, color: AppColors.textSecondary)),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    (item['description_ar'] as String?)?.isNotEmpty == true ? item['description_ar'] as String : 'بدون وصف',
                    style: GoogleFonts.cairo(fontSize: 15),
                  ),
                  const SizedBox(height: 16),
                  if ((item['import_status'] as String?)?.isNotEmpty == true)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: AppColors.info.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
                      child: Text('حالة الاستيراد: ${item['import_status']}', style: GoogleFonts.cairo(fontSize: 12, color: AppColors.info)),
                    ),
                  const SizedBox(height: 14),
                  Text('قيمة التعرفة', style: GoogleFonts.cairo(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.primary)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: rateController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            hintText: 'مثال: 5.01',
                            suffixText: '%',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton(
                        onPressed: () async {
                          final newRate = double.tryParse(rateController.text.trim());
                          if (rateController.text.trim().isNotEmpty && newRate == null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('قيمة غير صالحة'), backgroundColor: AppColors.error),
                            );
                            return;
                          }
                          final db = await _dbHelper.database;
                          await db.update(
                            'tariff_reference',
                            {
                              'reference_rate': newRate,
                              'rate_verified': newRate != null ? 1 : 0,
                              'updated_at': DateTime.now().toIso8601String(),
                            },
                            where: 'hs_code = ?',
                            whereArgs: [item['hs_code']],
                          );
                          item['reference_rate'] = newRate;
                          item['rate_verified'] = newRate != null ? 1 : 0;
                          setSheetState(() {});
                          await _search(_searchController.text);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('تم حفظ قيمة التعرفة'), backgroundColor: AppColors.success),
                            );
                          }
                        },
                        child: const Text('حفظ'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: AppColors.warning.withOpacity(0.08), borderRadius: BorderRadius.circular(10)),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline, color: AppColors.warning, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            (item['reference_rate'] as num?) != null
                                ? 'قيمة التعرفة (${(item['rate_verified'] as int?) == 1 ? "موثّقة - أدخلتها بنفسك" : "غير موثّقة"}): ${item['reference_rate']}%\nلا تُطبَّق تلقائيًا على الإقرار.'
                                : 'قيمة التعرفة: غير محددة',
                            style: GoogleFonts.cairo(fontSize: 12, color: AppColors.textSecondary),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (widget.pickMode)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(context, {
                          'hs_code': item['hs_code'],
                          'description_ar': item['description_ar'] ?? '',
                        }),
                        child: const Text('استخدام هذا الكود'),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('دليل التعرفة الجمركية'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchController,
              onChanged: _search,
              decoration: InputDecoration(
                hintText: 'ابحث برقم HS Code أو اسم الصنف...',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          _search('');
                        },
                      )
                    : null,
              ),
            ),
          ),
          if (_totalCount > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  '${NumberFormat('#,##0').format(_totalCount)} بند في الدليل — تُعرض أول $_resultLimit نتيجة مطابقة',
                  style: GoogleFonts.cairo(fontSize: 11, color: AppColors.textSecondary),
                ),
              ),
            ),
          const SizedBox(height: 8),
          Expanded(
            child: _isImporting
                ? const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 12),
                        Text('جاري تحميل دليل التعرفة لأول مرة...'),
                      ],
                    ),
                  )
                : _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : _results.isEmpty
                        ? Center(child: Text('لا توجد نتائج مطابقة', style: GoogleFonts.cairo(color: AppColors.textSecondary)))
                        : ListView.builder(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            itemCount: _results.length,
                            itemBuilder: (context, index) {
                              final item = _results[index];
                              final rate = item['reference_rate'] as num?;
                              return Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: ListTile(
                                  title: Text(item['hs_code'] as String, style: GoogleFonts.cairo(fontWeight: FontWeight.bold)),
                                  subtitle: Text(
                                    (item['description_ar'] as String?)?.isNotEmpty == true ? item['description_ar'] as String : 'بدون وصف',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing: Text(
                                    rate != null ? '${rate.toString()}%' : 'غير محددة',
                                    style: GoogleFonts.cairo(
                                      fontSize: 12,
                                      color: rate != null ? AppColors.textSecondary : AppColors.warning,
                                    ),
                                  ),
                                  onTap: () => widget.pickMode ? _showDetails(item) : _showDetails(item),
                                ),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }
}
