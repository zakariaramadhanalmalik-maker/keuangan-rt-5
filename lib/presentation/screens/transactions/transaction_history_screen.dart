import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/design_tokens.dart';
import '../../../data/models/finance_transaction.dart';
import '../../../data/repositories/finance_repository.dart';
import '../../../state/app_providers.dart';
import '../../widgets/empty_state_card.dart';
import '../../widgets/section_card.dart';
import '../../widgets/transaction_list_tile.dart';
import 'transaction_detail_screen.dart';
import 'transaction_form_screen.dart';

class TransactionHistoryScreen extends ConsumerStatefulWidget {
  const TransactionHistoryScreen({super.key});

  @override
  ConsumerState<TransactionHistoryScreen> createState() =>
      _TransactionHistoryScreenState();
}

class _TransactionHistoryScreenState
    extends ConsumerState<TransactionHistoryScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  TransactionType? _filterType;
  bool _includeVoided = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final SessionState session = ref.watch(sessionControllerProvider);
    ref.watch(dataRefreshTickProvider);

    final TransactionFilter filter = TransactionFilter(
      type: _filterType,
      searchQuery: _searchCtrl.text,
      includeVoided: _includeVoided,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Riwayat Transaksi'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Tampilkan transaksi dibatalkan',
            onPressed: () => setState(() => _includeVoided = !_includeVoided),
            icon: Icon(
              _includeVoided
                  ? Icons.visibility_rounded
                  : Icons.visibility_off_outlined,
              color: _includeVoided
                  ? DesignTokens.brandGreen
                  : DesignTokens.textMuted,
            ),
          ),
        ],
      ),
      floatingActionButton: session.roleMode.canWrite
          ? FloatingActionButton.extended(
              backgroundColor: DesignTokens.brandGreen,
              foregroundColor: Colors.white,
              onPressed: () {
                Navigator.of(context).push<bool>(
                  MaterialPageRoute<bool>(
                    builder: (_) => const TransactionFormScreen(
                      initialType: TransactionType.income,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Catat'),
            )
          : null,
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              children: <Widget>[
                TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Cari keterangan atau kategori...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _searchCtrl.text.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() {});
                            },
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      _filterChip('Semua', _filterType == null, () {
                        setState(() => _filterType = null);
                      }),
                      const SizedBox(width: 8),
                      _filterChip(
                        'Uang Masuk',
                        _filterType == TransactionType.income,
                        () => setState(() => _filterType = TransactionType.income),
                      ),
                      const SizedBox(width: 8),
                      _filterChip(
                        'Uang Keluar',
                        _filterType == TransactionType.expense,
                        () => setState(() => _filterType = TransactionType.expense),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        label: const Text('Termasuk Batal'),
                        selected: _includeVoided,
                        onSelected: (bool v) =>
                            setState(() => _includeVoided = v),
                        selectedColor: DesignTokens.infoSoftBg,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<FinanceTransaction>>(
              future: ref.read(financeRepositoryProvider.future).then(
                    (FinanceRepository r) => r.listTransactions(filter: filter),
                  ),
              builder: (
                BuildContext context,
                AsyncSnapshot<List<FinanceTransaction>> snap,
              ) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(
                      color: DesignTokens.brandGreen,
                    ),
                  );
                }
                if (snap.hasError) {
                  return Center(
                    child: Text(
                      'Gagal memuat riwayat: ${snap.error}',
                      style: const TextStyle(color: DesignTokens.expenseRed),
                    ),
                  );
                }
                final List<FinanceTransaction> items =
                    snap.data ?? <FinanceTransaction>[];
                if (items.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: SectionCard(
                      child: EmptyStateCard(
                        icon: Icons.receipt_long_outlined,
                        message: 'Belum ada transaksi yang sesuai.',
                        subtitle:
                            'Transaksi yang dicatat akan tampil lengkap di sini.',
                      ),
                    ),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (BuildContext context, int i) {
                    final FinanceTransaction tx = items[i];
                    return SectionCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      borderRadius: DesignTokens.radiusMedium,
                      child: TransactionListTile(
                        transaction: tx,
                        onTap: () {
                          Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  TransactionDetailScreen(transactionId: tx.id),
                            ),
                          );
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String label, bool selected, VoidCallback onTap) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: DesignTokens.greenSoftBg,
      labelStyle: TextStyle(
        color: selected ? DesignTokens.brandGreen : DesignTokens.textSecondary,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
    );
  }
}
