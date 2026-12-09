
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'transaction_detail_page.dart';
import '../models/transaction.dart';
import '../core/app_session.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';

class TransactionPage extends StatefulWidget {
  const TransactionPage({super.key});

  @override
  State<TransactionPage> createState() => _TransactionPageState();
}

class _TransactionPageState extends State<TransactionPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  final List<Map<String, String>> statusFilters = [
    {'label': 'All', 'value': 'all'},
    {'label': 'Pending', 'value': 'pending'},
    {'label': 'Processing', 'value': 'processing'},
    {'label': 'Completed', 'value': 'completed'},
    {'label': 'Cancelled', 'value': 'cancelled'},
  ];

  String selectedBoughtStatus = 'all';
  String selectedSoldStatus = 'all';
  final Map<String, Future<List<Transaction>>> _transactionRequests = {};

  String _requestKey(String type, String status) => '$type-$status';

  Future<void> _refreshTransactions(String type, String status) async {
    final key = _requestKey(type, status);
    final request = fetchTransactions(type, status);
    setState(() => _transactionRequests[key] = request);
    try {
      await request;
    } catch (_) {
      // The error state below remains visible and can be refreshed again.
    }
  }

  Future<List<Transaction>> fetchTransactions(
    String type,
    String status,
  ) async {
    final authorization = AppSessionScope.of(context).authorizationHeader;
    final response = await http.get(
      Uri.parse(
        '${ApiService.baseUrl}/transactions/api/history/?type=$type&status=$status',
      ),
      headers: {
        'Content-Type': 'application/json',
        if (authorization != null) 'Authorization': authorization,
      },
    );

    if (response.statusCode == 200) {
      final Map<String, dynamic> data = jsonDecode(response.body);
      final List<dynamic> results = data['results'];

      return results
          .map((json) => Transaction.fromJson(json))
          .toList();
    } else if (response.statusCode == 401 ||
        response.statusCode == 403) {
      throw Exception(
        'Your session is invalid. Please sign in again.',
      );
    } else {
      throw Exception(
        'Could not load transactions: ${response.statusCode}',
      );
    }
  }

  String formatRupiah(double amount) {
    return 'Rp${amount.toStringAsFixed(0)}';
  }

  Color getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'completed':
        return Colors.green;
      case 'cancelled':
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  Widget statusFilter({
    required String selectedStatus,
    required Function(String) onSelected,
  }) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 12,
      ),
      child: Row(
        children: statusFilters.map((filter) {
          final isSelected = selectedStatus == filter['value'];

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(filter['label']!),
              selected: isSelected,
              selectedColor: AppColors.violet,
              labelStyle: TextStyle(
                color: isSelected ? AppColors.text : AppColors.violet,
                fontWeight: FontWeight.w500,
              ),
              onSelected: (_) {
                onSelected(filter['value']!);
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget transactionList({
    required String type,
    required String status,
  }) {
    return FutureBuilder<List<Transaction>>(
      key: ValueKey('$type-$status'),
      future: _transactionRequests.putIfAbsent(
        _requestKey(type, status),
        () => fetchTransactions(type, status),
      ),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: const [
              SizedBox(
                height: 240,
                child: Center(child: CircularProgressIndicator()),
              ),
            ],
          );
        }

        if (snapshot.hasError) {
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              SizedBox(
                height: 240,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      snapshot.error.toString(),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ],
          );
        }

        final transactions = snapshot.data ?? [];

        if (transactions.isEmpty) {
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              SizedBox(
                height: 240,
                child: Center(
                  child: Text(
                    status == 'all'
                        ? type == 'bought'
                            ? 'You have no purchases yet.'
                            : 'You have no sales yet.'
                        : 'No transactions with ${status.toUpperCase()} status.',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ],
          );
        }

        return ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          itemCount: transactions.length,
          separatorBuilder: (context, index) =>
              const SizedBox(height: 12),
          itemBuilder: (context, index) {
            return transactionCard(transactions[index]);
          },
        );
      },
    );
  }

  Widget transactionCard(Transaction transaction) {
    final statusColor = getStatusColor(
      transaction.transactionStatus,
    );

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => TransactionDetailPage(
                transaction: transaction,
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                transaction.itemName,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text('Transaction ID: ${transaction.orderId}'),
              Text('Quantity: ${transaction.quantity}'),
              Text('Total: ${formatRupiah(transaction.totalAmount)}'),
              Text('Payment: ${transaction.paymentMethod}'),
              const SizedBox(height: 8),
              Text(
                transaction.transactionStatus,
                style: TextStyle(
                  color: statusColor,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    'View details',
                    style: TextStyle(
                      color: AppColors.violet,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(width: 4),
                  Icon(
                    Icons.arrow_forward_ios,
                    size: 14,
                    color: AppColors.violet,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget buildBoughtTab() {
    return Column(
      children: [
        statusFilter(
          selectedStatus: selectedBoughtStatus,
          onSelected: (status) {
            setState(() {
              selectedBoughtStatus = status;
            });
          },
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () =>
                _refreshTransactions('bought', selectedBoughtStatus),
            child: transactionList(
              type: 'bought',
              status: selectedBoughtStatus,
            ),
          ),
        ),
      ],
    );
  }

  Widget buildSoldTab() {
    return Column(
      children: [
        statusFilter(
          selectedStatus: selectedSoldStatus,
          onSelected: (status) {
            setState(() {
              selectedSoldStatus = status;
            });
          },
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () =>
                _refreshTransactions('sold', selectedSoldStatus),
            child: transactionList(
              type: 'sold',
              status: selectedSoldStatus,
            ),
          ),
        ),
      ],
    );
  }

  @override
  void initState() {
    super.initState();

    _tabController = TabController(
      length: 2,
      vsync: this,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Transactions'),
        backgroundColor: AppColors.violet,
        foregroundColor: AppColors.text,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.text,
          labelColor: AppColors.text,
          unselectedLabelColor: AppColors.textHover,
          tabs: const [
            Tab(
              icon: Icon(Icons.shopping_bag_outlined),
              text: 'Purchases',
            ),
            Tab(
              icon: Icon(Icons.storefront_outlined),
              text: 'Sales',
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          buildBoughtTab(),
          buildSoldTab(),
        ],
      ),
    );
  }
}
