import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/database/database_helper.dart';
import '../../../../core/utils/hs_code_fee_engine.dart';

class HsCodeManagementScreen extends StatefulWidget {
  const HsCodeManagementScreen({super.key});

  @override
  State<HsCodeManagementScreen> createState() => _HsCodeManagementScreenState();
}

class _HsCodeManagementScreenState extends State<HsCodeManagementScreen>
    with SingleTickerProviderStateMixin {
  final _dbHelper = DatabaseHelper();
  late HsCodeFeeEngine _engine;
  late TabController _tabController;

  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _rules = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _initEngine();
  }

  Future<void> _initEngine() async {
    final db = await _dbHelper.database;
    _engine = HsCodeFeeEngine(db);
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    _categories = await _engine.getHsCodeCategories();
    _rules = await _engine.getHsCodeRules();
    setState(() => _isLoading = false);
  }

  // ============ حوار إضافة/تعديل تصنيف ============
  Future<void> _showCategoryDialog({Map<String, dynamic>? category}) async {
    final codeController = TextEditingController(
      text: category?['category_code'] as String? ?? '',
    );
    final nameController = TextEditingController(
      text: category?['category_name'] as String? ?? '',
    );
    final descController = TextEditingController(
      text: category?['description'] as String? ?? '',
    );

    // رسوم نسبية وثابتة قابلة للتحرير للتصنيف
    List<_RelativeFeeRow> relativeRows = [];
    List<_FixedFeeRow> fixedRows = [];

    if (category != null) {
      final relativeJson = category['default_relative_fees_json'] as String? ?? '[]';
      final fixedJson = category['default_fixed_fees_json'] as String? ?? '[]';
      relativeRows = _parseJson(relativeJson).map((f) => _RelativeFeeRow.fromMap(f as Map<String, dynamic>)).toList();
      fixedRows = _parseJson(fixedJson).map((f) => _FixedFeeRow.fromMap(f as Map<String, dynamic>)).toList();
    } else {
      // تصنيف جديد: نبدأ بقائمة فارغة يضيف إليها المستخدم رسومه الخاصة بهذا التصنيف
      relativeRows = [];
      fixedRows = [];
    }

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: Text(
              category != null ? 'تعديل تصنيف HS Code' : 'تصنيف HS Code جديد',
              style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // كود التصنيف
                  TextField(
                    controller: codeController,
                    decoration: InputDecoration(
                      labelText: 'كود التصنيف *',
                      hintText: 'أول 4 أرقام (مثال: 8471)',
                      helperText: 'مثال: 8471 لأجهزة الكمبيوتر',
                      helperStyle: GoogleFonts.cairo(fontSize: 11),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // اسم التصنيف
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'اسم التصنيف *',
                      hintText: 'مثال: أجهزة كمبيوتر وملحقاتها',
                    ),
                  ),
                  const SizedBox(height: 12),

                  // الوصف
                  TextField(
                    controller: descController,
                    decoration: const InputDecoration(
                      labelText: 'الوصف',
                      hintText: 'وصف مختصر للتصنيف',
                    ),
                    maxLines: 2,
                  ),

                  const SizedBox(height: 20),
                  _buildFeeEditorSection(
                    title: 'رسوم التصنيف',
                    relativeRows: relativeRows,
                    fixedRows: fixedRows,
                    setDialogState: setDialogState,
                  ),
                  const SizedBox(height: 12),

                  // ملاحظة
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.info.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.info.withOpacity(0.3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline, color: AppColors.info, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'هذه الرسوم تُطبَّق على كل HS Code يبدأ بهذا الكود،\n'
                            'إلا إذا كان له قاعدة خاصة في تبويب "القواعد الخاصة".',
                            style: GoogleFonts.cairo(fontSize: 12, color: AppColors.textSecondary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              // حذف (للتعديل فقط)
              if (category != null)
                TextButton(
                  onPressed: () => Navigator.pop(context, {'action': 'delete'}),
                  child: const Text('حذف', style: TextStyle(color: AppColors.error)),
                ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () {
                  if (codeController.text.trim().isEmpty ||
                      nameController.text.trim().isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('الكود والاسم مطلوبان')),
                    );
                    return;
                  }
                  Navigator.pop(context, {
                    'action': category != null ? 'edit' : 'add',
                    'category_code': codeController.text.trim(),
                    'category_name': nameController.text.trim(),
                    'description': descController.text.trim(),
                    'relative_fees': jsonEncode(relativeRows.map((r) => r.toFeeItem().toJson()).toList()),
                    'fixed_fees': jsonEncode(fixedRows.map((r) => r.toFeeItem().toJson()).toList()),
                  });
                },
                child: Text(category != null ? 'تحديث' : 'حفظ'),
              ),
            ],
          );
        },
      ),
    );

    if (result == null) return;

    if (result['action'] == 'delete' && category != null) {
      await _deleteCategory(category['category_code'] as String);
      return;
    }

    // حفظ التصنيف
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();
    
    final data = {
      'category_code': result['category_code'] as String,
      'category_name': result['category_name'] as String,
      'description': result['description'] as String? ?? '',
      'default_relative_fees_json': result['relative_fees'] as String,
      'default_fixed_fees_json': result['fixed_fees'] as String,
      'is_active': 1,
      'created_at': now,
    };

    if (result['action'] == 'edit' && category != null) {
      await db.update(
        'hs_code_categories',
        data,
        where: 'category_code = ?',
        whereArgs: [category['category_code']],
      );
    } else {
      await db.insert('hs_code_categories', {
        ...data,
        'id': 'hscat-${result['category_code']}',
      });
    }
    
    _loadData();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result['action'] == 'edit' ? 'تم تحديث التصنيف' : 'تم إضافة التصنيف'),
          backgroundColor: AppColors.success,
        ),
      );
    }
  }

  // ============ حوار إضافة/تعديل قاعدة خاصة ============
  Future<void> _showRuleDialog({Map<String, dynamic>? rule}) async {
    final hsCodeController = TextEditingController(
      text: rule?['hs_code'] as String? ?? '',
    );
    final categoryController = TextEditingController(
      text: rule?['hs_code_category'] as String? ?? '',
    );
    final typeController = TextEditingController(
      text: rule?['item_type'] as String? ?? '',
    );

    // رسوم القاعدة الخاصة: من القاعدة المحفوظة إن وُجدت، وإلا من الرسوم العامة كنقطة بداية قابلة للتعديل بالكامل
    List<_RelativeFeeRow> relativeRows;
    List<_FixedFeeRow> fixedRows;

    if (rule != null) {
      final relativeJson = rule['relative_fees_json'] as String? ?? '[]';
      final fixedJson = rule['fixed_fees_json'] as String? ?? '[]';
      relativeRows = _parseJson(relativeJson).map((f) => _RelativeFeeRow.fromMap(f as Map<String, dynamic>)).toList();
      fixedRows = _parseJson(fixedJson).map((f) => _FixedFeeRow.fromMap(f as Map<String, dynamic>)).toList();
    } else {
      final db = await _dbHelper.database;
      final generalRelative = await db.query('relative_fees', where: 'is_active = 1', orderBy: 'execution_order ASC');
      final generalFixed = await db.query('fixed_fees', where: 'is_active = 1');
      relativeRows = generalRelative.map((f) => _RelativeFeeRow(
            code: f['code'] as String,
            name: f['name'] as String,
            rate: (f['rate'] as num).toString(),
            calculationBase: f['calculation_base'] as String? ?? 'invoice_value',
          )).toList();
      fixedRows = generalFixed.map((f) => _FixedFeeRow(
            code: f['code'] as String,
            name: f['name'] as String,
            amount: (f['amount'] as num).toString(),
          )).toList();
    }

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: Text(
              rule != null ? 'تعديل قاعدة خاصة' : 'قاعدة HS Code خاصة',
              style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: hsCodeController,
                    decoration: const InputDecoration(
                      labelText: 'HS Code كامل *',
                      hintText: 'مثال: 8471.30.00',
                    ),
                  ),
                  const SizedBox(height: 12),

                  // اختيار التصنيف
                  DropdownButtonFormField<String>(
                    value: categoryController.text.isEmpty ? null : categoryController.text,
                    decoration: const InputDecoration(labelText: 'التصنيف (اختياري)'),
                    items: [
                      const DropdownMenuItem<String>(
                        value: null,
                        child: Text('بدون تصنيف'),
                      ),
                      ..._categories.map((c) => DropdownMenuItem<String>(
                        value: c['category_code'] as String,
                        child: Text(
                          '${c['category_code']} - ${c['category_name']}',
                          style: GoogleFonts.cairo(fontSize: 13),
                        ),
                      )),
                    ],
                    onChanged: (v) {
                      categoryController.text = v ?? '';
                      setDialogState(() {});
                    },
                  ),
                  const SizedBox(height: 12),

                  TextField(
                    controller: typeController,
                    decoration: const InputDecoration(
                      labelText: 'نوع الصنف',
                      hintText: 'مثال: أجهزة إلكترونية، مواد غذائية',
                    ),
                  ),

                  const SizedBox(height: 20),
                  _buildFeeEditorSection(
                    title: 'رسوم هذا الصنف',
                    relativeRows: relativeRows,
                    fixedRows: fixedRows,
                    setDialogState: setDialogState,
                  ),
                  const SizedBox(height: 12),
                  
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.warning.withOpacity(0.3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.lightbulb_outline, color: AppColors.warning, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'هذه القاعدة ستطبق على HS Code هذا تحديداً بالنسب المُدخلة أعلاه.\n'
                            'إذا لم تُضِف قاعدة خاصة، سيُستخدم التصنيف العام بدلاً منها.',
                            style: GoogleFonts.cairo(fontSize: 12, color: AppColors.textSecondary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              if (rule != null)
                TextButton(
                  onPressed: () => Navigator.pop(context, {'action': 'delete'}),
                  child: const Text('حذف', style: TextStyle(color: AppColors.error)),
                ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () {
                  if (hsCodeController.text.trim().isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('HS Code مطلوب')),
                    );
                    return;
                  }
                  Navigator.pop(context, {
                    'action': rule != null ? 'edit' : 'add',
                    'hs_code': hsCodeController.text.trim(),
                    'hs_code_category': categoryController.text.trim(),
                    'item_type': typeController.text.trim(),
                  });
                },
                child: Text(rule != null ? 'تحديث' : 'حفظ'),
              ),
            ],
          );
        },
      ),
    );

    if (result == null) return;

    if (result['action'] == 'delete' && rule != null) {
      await _deleteRule(rule['hs_code'] as String);
      return;
    }

    // حفظ القاعدة بالرسوم التي أدخلها المستخدم فعليًا (وليس نسخًا من الإعدادات العامة)
    await _engine.saveHsCodeRule(
      hsCode: result['hs_code'] as String,
      hsCodeCategory: result['hs_code_category'] as String,
      itemType: result['item_type'] as String,
      relativeFees: relativeRows
          .where((r) => r.codeController.text.trim().isNotEmpty)
          .map((r) => r.toFeeItem())
          .toList(),
      fixedFees: fixedRows
          .where((r) => r.codeController.text.trim().isNotEmpty)
          .map((r) => r.toFeeItem())
          .toList(),
    );
    
    _loadData();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result['action'] == 'edit' ? 'تم تحديث القاعدة' : 'تم إضافة القاعدة'),
          backgroundColor: AppColors.success,
        ),
      );
    }
  }

  Future<void> _deleteCategory(String categoryCode) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف التصنيف'),
        content: Text('هل أنت متأكد من حذف التصنيف $categoryCode؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('حذف'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final db = await _dbHelper.database;
      await db.update(
        'hs_code_categories',
        {'is_active': 0},
        where: 'category_code = ?',
        whereArgs: [categoryCode],
      );
      _loadData();
    }
  }

  Future<void> _deleteRule(String hsCode) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف القاعدة'),
        content: Text('هل أنت متأكد من حذف القاعدة الخاصة بـ $hsCode؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('حذف'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final db = await _dbHelper.database;
      await db.update(
        'hs_code_fee_rules',
        {'is_active': 0},
        where: 'hs_code = ?',
        whereArgs: [hsCode],
      );
      _loadData();
    }
  }

  List<dynamic> _parseJson(String json) {
    try {
      if (json.isEmpty) return [];
      return jsonDecode(json) as List;
    } catch (_) {
      return [];
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة رسوم HS Code'),
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: AppColors.accent,
          tabs: const [
            Tab(text: 'التصنيفات'),
            Tab(text: 'القواعد الخاصة'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildCategoriesTab(),
                _buildRulesTab(),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          if (_tabController.index == 0) {
            _showCategoryDialog();
          } else {
            _showRuleDialog();
          }
        },
        icon: const Icon(Icons.add),
        label: Text(
          _tabController.index == 0 ? 'تصنيف جديد' : 'قاعدة جديدة',
          style: GoogleFonts.cairo(),
        ),
        backgroundColor: AppColors.primary,
      ),
    );
  }

  // ============ تبويب التصنيفات ============
  Widget _buildCategoriesTab() {
    if (_categories.isEmpty) {
      return _buildEmptyState(
        icon: Icons.category_outlined,
        title: 'لا توجد تصنيفات',
        subtitle: 'أضف تصنيفات HS Code لتنظيم الرسوم الجمركية\nحسب فئات البضائع المختلفة',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _categories.length,
      itemBuilder: (context, index) {
        final cat = _categories[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: InkWell(
            onTap: () => _showCategoryDialog(category: cat),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  // كود التصنيف
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: Text(
                        cat['category_code'] as String? ?? '',
                        style: GoogleFonts.cairo(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  
                  // المعلومات
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          cat['category_name'] as String? ?? '',
                          style: GoogleFonts.cairo(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (cat['description'] != null && (cat['description'] as String).isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              cat['description'] as String,
                              style: GoogleFonts.cairo(
                                fontSize: 13,
                                color: AppColors.textSecondary,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                    ),
                  ),
                  
                  // أزرار
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit, size: 20, color: AppColors.primary),
                        onPressed: () => _showCategoryDialog(category: cat),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, size: 20, color: AppColors.error),
                        onPressed: () => _deleteCategory(cat['category_code'] as String),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ============ تبويب القواعد الخاصة ============
  Widget _buildRulesTab() {
    if (_rules.isEmpty) {
      return _buildEmptyState(
        icon: Icons.rule_outlined,
        title: 'لا توجد قواعد خاصة',
        subtitle: 'أضف قواعد رسوم مخصصة لأصناف محددة\nحسب HS Code الكامل',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _rules.length,
      itemBuilder: (context, index) {
        final rule = _rules[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: InkWell(
            onTap: () => _showRuleDialog(rule: rule),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  // HS Code
                  Container(
                    width: 80,
                    height: 50,
                    decoration: BoxDecoration(
                      color: AppColors.accent.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Center(
                      child: Text(
                        rule['hs_code'] as String? ?? '',
                        style: GoogleFonts.cairo(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: AppColors.accentDark,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  
                  // المعلومات
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (rule['hs_code_category'] != null && (rule['hs_code_category'] as String).isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            margin: const EdgeInsets.only(bottom: 6),
                            decoration: BoxDecoration(
                              color: AppColors.info.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'تصنيف: ${rule['hs_code_category']}',
                              style: GoogleFonts.cairo(fontSize: 11, color: AppColors.info),
                            ),
                          ),
                        if (rule['item_type'] != null && (rule['item_type'] as String).isNotEmpty)
                          Text(
                            'النوع: ${rule['item_type']}',
                            style: GoogleFonts.cairo(fontSize: 13, color: AppColors.textSecondary),
                          ),
                      ],
                    ),
                  ),
                  
                  // أزرار
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit, size: 20, color: AppColors.primary),
                        onPressed: () => _showRuleDialog(rule: rule),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, size: 20, color: AppColors.error),
                        onPressed: () => _deleteRule(rule['hs_code'] as String),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 100, color: Colors.grey.shade300),
          const SizedBox(height: 20),
          Text(
            title,
            style: GoogleFonts.cairo(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            subtitle,
            style: GoogleFonts.cairo(
              fontSize: 14,
              color: AppColors.textHint,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 30),
          ElevatedButton.icon(
            onPressed: () {
              if (_tabController.index == 0) {
                _showCategoryDialog();
              } else {
                _showRuleDialog();
              }
            },
            icon: const Icon(Icons.add),
            label: Text(
              _tabController.index == 0 ? 'إضافة تصنيف' : 'إضافة قاعدة',
              style: GoogleFonts.cairo(),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }
}

/// صف قابل للتحرير لرسم نسبي واحد (مرتبط بمتحكمات نصية تبقى حية طوال عمر الحوار).
class _RelativeFeeRow {
  final TextEditingController codeController;
  final TextEditingController nameController;
  final TextEditingController rateController;
  String calculationBase;

  _RelativeFeeRow({
    String code = '',
    String name = '',
    String rate = '',
    this.calculationBase = 'invoice_value',
  })  : codeController = TextEditingController(text: code),
        nameController = TextEditingController(text: name),
        rateController = TextEditingController(text: rate);

  factory _RelativeFeeRow.fromMap(Map<String, dynamic> map) {
    return _RelativeFeeRow(
      code: map['code']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      rate: (map['rate'] ?? '').toString(),
      calculationBase: map['calculationBase']?.toString() ?? map['calculation_base']?.toString() ?? 'invoice_value',
    );
  }

  FeeItem toFeeItem() => FeeItem(
        code: codeController.text.trim(),
        name: nameController.text.trim(),
        type: 'relative',
        rate: double.tryParse(rateController.text.trim()) ?? 0,
        amount: 0,
        calculationBase: calculationBase,
      );
}

/// صف قابل للتحرير لرسم ثابت واحد.
class _FixedFeeRow {
  final TextEditingController codeController;
  final TextEditingController nameController;
  final TextEditingController amountController;

  _FixedFeeRow({String code = '', String name = '', String amount = ''})
      : codeController = TextEditingController(text: code),
        nameController = TextEditingController(text: name),
        amountController = TextEditingController(text: amount);

  factory _FixedFeeRow.fromMap(Map<String, dynamic> map) {
    return _FixedFeeRow(
      code: map['code']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      amount: (map['amount'] ?? '').toString(),
    );
  }

  FeeItem toFeeItem() => FeeItem(
        code: codeController.text.trim(),
        name: nameController.text.trim(),
        type: 'fixed',
        rate: 0,
        amount: double.tryParse(amountController.text.trim()) ?? 0,
        calculationBase: 'fixed',
      );
}

const Map<String, String> _calculationBaseLabels = {
  'invoice_value': 'قيمة الفاتورة',
  'after_duty': 'بعد الرسم الجمركي',
  'after_st': 'بعد ضريبة المبيعات',
};

/// يبني قسم تحرير الرسوم النسبية والثابتة (يُستخدم في حواري التصنيف والقاعدة الخاصة معًا).
Widget _buildFeeEditorSection({
  required String title,
  required List<_RelativeFeeRow> relativeRows,
  required List<_FixedFeeRow> fixedRows,
  required void Function(void Function()) setDialogState,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 8),
      Text('الرسوم النسبية', style: GoogleFonts.cairo(fontWeight: FontWeight.bold, fontSize: 13)),
      const SizedBox(height: 6),
      ...relativeRows.asMap().entries.map((entry) {
        final row = entry.value;
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              SizedBox(
                width: 55,
                child: TextField(
                  controller: row.codeController,
                  decoration: const InputDecoration(labelText: 'الرمز', isDense: true),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: row.nameController,
                  decoration: const InputDecoration(labelText: 'الاسم', isDense: true),
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 60,
                child: TextField(
                  controller: row.rateController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: '%', isDense: true),
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 110,
                child: DropdownButtonFormField<String>(
                  value: row.calculationBase,
                  isDense: true,
                  decoration: const InputDecoration(isDense: true),
                  items: _calculationBaseLabels.entries
                      .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value, style: const TextStyle(fontSize: 11))))
                      .toList(),
                  onChanged: (v) => setDialogState(() => row.calculationBase = v ?? 'invoice_value'),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.remove_circle_outline, color: AppColors.error, size: 20),
                onPressed: () => setDialogState(() => relativeRows.removeAt(entry.key)),
              ),
            ],
          ),
        );
      }),
      TextButton.icon(
        onPressed: () => setDialogState(() => relativeRows.add(_RelativeFeeRow())),
        icon: const Icon(Icons.add, size: 18),
        label: const Text('إضافة رسم نسبي'),
      ),
      const Divider(),
      Text('الرسوم الثابتة', style: GoogleFonts.cairo(fontWeight: FontWeight.bold, fontSize: 13)),
      const SizedBox(height: 6),
      ...fixedRows.asMap().entries.map((entry) {
        final row = entry.value;
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              SizedBox(
                width: 70,
                child: TextField(
                  controller: row.codeController,
                  decoration: const InputDecoration(labelText: 'الرمز', isDense: true),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: row.nameController,
                  decoration: const InputDecoration(labelText: 'الاسم', isDense: true),
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 90,
                child: TextField(
                  controller: row.amountController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'المبلغ', isDense: true),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.remove_circle_outline, color: AppColors.error, size: 20),
                onPressed: () => setDialogState(() => fixedRows.removeAt(entry.key)),
              ),
            ],
          ),
        );
      }),
      TextButton.icon(
        onPressed: () => setDialogState(() => fixedRows.add(_FixedFeeRow())),
        icon: const Icon(Icons.add, size: 18),
        label: const Text('إضافة رسم ثابت'),
      ),
    ],
  );
}
