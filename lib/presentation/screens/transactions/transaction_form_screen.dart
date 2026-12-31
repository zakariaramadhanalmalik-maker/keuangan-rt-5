import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/theme/design_tokens.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_wib_formatter.dart';
import '../../../core/utils/input_validators.dart';
import '../../../data/models/category.dart';
import '../../../data/models/finance_transaction.dart';
import '../../../data/repositories/finance_repository.dart';
import '../../../state/app_providers.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/section_card.dart';

class TransactionFormScreen extends ConsumerStatefulWidget {
  const TransactionFormScreen({
    super.key,
    required this.initialType,
    this.correctionTarget,
  });

  final TransactionType initialType;
  final FinanceTransaction? correctionTarget;

  bool get isCorrection => correctionTarget != null;

  @override
  ConsumerState<TransactionFormScreen> createState() =>
      _TransactionFormScreenState();
}

class _TransactionFormScreenState extends ConsumerState<TransactionFormScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late TransactionType _selectedType;
  int? _selectedCategoryId;
  late String _txDate;
  late TextEditingController _amountCtrl;
  late TextEditingController _descCtrl;
  late TextEditingController _reasonCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final FinanceTransaction? target = widget.correctionTarget;
    _selectedType = target?.type ?? widget.initialType;
    _selectedCategoryId = target?.categoryId;
    _txDate = target?.txDate ?? DateWibFormatter.todayStorageDateWib();
    _amountCtrl = TextEditingController(
      text: target == null
          ? ''
          : CurrencyFormatter.formatThousands(target.amountIdr),
    );
    _descCtrl = TextEditingController(text: target?.description ?? '');
    _reasonCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _descCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final List<String> parts = _txDate.split('-');
    final DateTime initial = DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      locale: const Locale('id', 'ID'),
    );
    if (picked != null && mounted) {
      setState(() {
        _txDate = DateWibFormatter.formatStorageDate(picked);
      });
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    if (_selectedCategoryId == null) {
      showAppSnackBar(context, 'Pilih kategori transaksi terlebih dahulu.', isError: true);
      return;
    }

    final int amountIdr;
    try {
      amountIdr = InputValidators.validateAmountIdr(_amountCtrl.text);
    } on ValidationException catch (e) {
      showAppSnackBar(context, e.message, isError: true);
      return;
    }

    setState(() => _saving = true);

    try {
      final FinanceRepository repo =
          await ref.read(financeRepositoryProvider.future);

      if (widget.isCorrection) {
        await repo.correctTransaction(
          originalTxId: widget.correctionTarget!.id,
          type: _selectedType,
          categoryId: _selectedCategoryId!,
          txDate: _txDate,
          description: _descCtrl.text,
          amountIdr: amountIdr,
          reason: _reasonCtrl.text,
        );
      } else {
        await repo.createTransaction(
          type: _selectedType,
          categoryId: _selectedCategoryId!,
          txDate: _txDate,
          description: _descCtrl.text,
          amountIdr: amountIdr,
        );
      }

      notifyFinanceDataChanged(ref);
      if (mounted) {
        showAppSnackBar(
          context,
          widget.isCorrection
              ? 'Jurnal koreksi berhasil disimpan secara atomik.'
              : '${_selectedType.label} berhasil dicatat.',
        );
        Navigator.of(context).pop(true);
      }
    } on AppException catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showAppSnackBar(context, e.message, isError: true);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        showAppSnackBar(
          context,
          'Terjadi kesalahan saat menyimpan transaksi ke database terenkripsi.',
          isError: true,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isIncome = _selectedType == TransactionType.income;
    final AsyncValue<List<CategoryItem>> categoriesAsync =
        ref.watch(categoriesByTypeProvider(_selectedType));

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.isCorrection
              ? 'Koreksi Transaksi'
              : 'Catat ${_selectedType.label}',
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(DesignTokens.space16),
          children: <Widget>[
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (widget.isCorrection) ...<Widget>[
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: DesignTokens.warningSoftBg,
                        borderRadius:
                            BorderRadius.circular(DesignTokens.radiusSmall),
                      ),
                      child: const Text(
                        'Koreksi tidak menghapus data lama. Transaksi asal akan ditandai Dibatalkan dan transaksi pengganti dicatat dalam satu transaksi atomik.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: DesignTokens.warningAmber,
                        ),
                      ),
                    ),
                  ],
                  const Text(
                    'Jenis Transaksi',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<TransactionType>(
                    segments: const <ButtonSegment<TransactionType>>[
                      ButtonSegment<TransactionType>(
                        value: TransactionType.income,
                        label: Text('Uang Masuk'),
                        icon: Icon(Icons.arrow_downward_rounded),
                      ),
                      ButtonSegment<TransactionType>(
                        value: TransactionType.expense,
                        label: Text('Uang Keluar'),
                        icon: Icon(Icons.arrow_upward_rounded),
                      ),
                    ],
                    selected: <TransactionType>{_selectedType},
                    onSelectionChanged: (Set<TransactionType> value) {
                      setState(() {
                        _selectedType = value.first;
                        _selectedCategoryId = null;
                      });
                    },
                  ),
                  const SizedBox(height: 16),

                  // Kategori
                  const Text(
                    'Kategori',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  categoriesAsync.when(
                    loading: () => const LinearProgressIndicator(),
                    error: (Object err, _) => Text(
                      'Gagal memuat kategori: $err',
                      style: const TextStyle(color: DesignTokens.expenseRed),
                    ),
                    data: (List<CategoryItem> categories) {
                      final int? effectiveSelected =
                          categories.any((CategoryItem c) => c.id == _selectedCategoryId)
                              ? _selectedCategoryId
                              : (categories.isNotEmpty ? categories.first.id : null);
                      if (effectiveSelected != _selectedCategoryId &&
                          effectiveSelected != null) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted && _selectedCategoryId == null) {
                            setState(() => _selectedCategoryId = effectiveSelected);
                          }
                        });
                      }
                      return DropdownButtonFormField<int>(
                        value: effectiveSelected,
                        items: categories
                            .map(
                              (CategoryItem c) => DropdownMenuItem<int>(
                                value: c.id,
                                child: Text(c.name),
                              ),
                            )
                            .toList(),
                        onChanged: (int? value) {
                          setState(() => _selectedCategoryId = value);
                        },
                        decoration: const InputDecoration(
                          hintText: 'Pilih kategori',
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 16),

                  // Tanggal transaksi
                  const Text(
                    'Tanggal Transaksi (WIB)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  InkWell(
                    onTap: _pickDate,
                    borderRadius:
                        BorderRadius.circular(DesignTokens.radiusMedium),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        suffixIcon: Icon(Icons.calendar_today_outlined, size: 18),
                      ),
                      child: Text(
                        DateWibFormatter.formatDisplayDate(_txDate),
                        style: DesignTokens.bodyText,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Nominal Rupiah bilangan bulat
                  const Text(
                    'Nominal (Rupiah penuh)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _amountCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    decoration: const InputDecoration(
                      prefixText: 'Rp ',
                      hintText: 'Contoh: 150.000',
                    ),
                    validator: (String? value) {
                      try {
                        InputValidators.validateAmountIdr(value ?? '');
                        return null;
                      } on ValidationException catch (e) {
                        return e.message;
                      }
                    },
                  ),
                  const SizedBox(height: 16),

                  // Keterangan transaksi
                  const Text(
                    'Keterangan Transaksi',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _descCtrl,
                    maxLines: 3,
                    maxLength: AppConstants.maxDescriptionLength,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText: 'Contoh: Dana jumputan warga bulan Desember',
                    ),
                    validator: (String? value) {
                      try {
                        InputValidators.validateDescription(value ?? '');
                        return null;
                      } on ValidationException catch (e) {
                        return e.message;
                      }
                    },
                  ),

                  if (widget.isCorrection) ...<Widget>[
                    const SizedBox(height: 12),
                    const Text(
                      'Alasan Koreksi (wajib dicatat di audit log)',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _reasonCtrl,
                      maxLines: 2,
                      maxLength: AppConstants.maxVoidReasonLength,
                      decoration: const InputDecoration(
                        hintText: 'Contoh: Salah ketik nominal dari nota asli',
                      ),
                      validator: (String? value) {
                        try {
                          InputValidators.validateVoidReason(value ?? '');
                          return null;
                        } on ValidationException catch (e) {
                          return e.message;
                        }
                      },
                    ),
                  ],

                  const SizedBox(height: 20),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isIncome
                          ? DesignTokens.brandGreen
                          : DesignTokens.expenseRed,
                    ),
                    onPressed: _saving ? null : _submit,
                    child: _saving
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            widget.isCorrection
                                ? 'Simpan Koreksi Transaksi'
                                : 'Simpan ${_selectedType.label}',
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
