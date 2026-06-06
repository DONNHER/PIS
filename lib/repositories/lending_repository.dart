import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import '../models/lending_models.dart';
import '../models/interest_rate_history_model.dart';
import '../models/activity_log_model.dart';
import 'activity_log_repository.dart';

class LendingRepository {
  final SupabaseClient _client;
  final ActivityLogRepository _activityRepo;

  LendingRepository(this._client, this._activityRepo);

  Stream<List<Map<String, dynamic>>> getLoanRequestsStream() {
    return _client.from('loan_requests').stream(primaryKey: ['id']).order('created_at', ascending: false);
  }

  Future<void> _logLoanProcess(String action, String details, {String? shareholderId}) async {
    try {
      final user = _client.auth.currentUser;
      await _activityRepo.logActivity(ActivityLogModel(
        userId: user?.id,
        shareholderId: shareholderId,
        action: action,
        description: details,
        ipAddress: 'internal',
        createdAt: DateTime.now(),
      ));
    } catch (e) {
      debugPrint('Error logging loan process: $e');
    }
  }

  // --- Dashboard Real-Time Telemetry Metrics ---

  Future<List<LendingChartData>> getLendingChartMetrics(ChartFilter filter) async {
    try {
      final response = await _client
          .from('transactions')
          .select('date, type, amount')
          .order('date', ascending: true);

      final List<dynamic> rows = response as List;
      if (rows.isEmpty) return [];

      final Map<String, List<double>> groupedData = <String, List<double>>{};

      for (var row in rows) {
        final dateStr = row['date'] as String;
        final type = row['type'] as String;
        final amount = (row['amount'] as num?)?.toDouble() ?? 0.0;
        final date = DateTime.parse(dateStr);

        String key;
        if (filter == ChartFilter.week) {
          final weekNum = ((date.day - 1) / 7).floor() + 1;
          key = 'W$weekNum ${DateFormat('MMM yy').format(date)}';
        } else if (filter == ChartFilter.year) {
          key = date.year.toString();
        } else {
          key = DateFormat('MMM yy').format(date);
        }

        if (!groupedData.containsKey(key)) {
          groupedData[key] = [0.0, 0.0];
        }

        if (type == 'Capital Contribution') {
          groupedData[key]![0] += amount;
        } else if (type == 'Loan Disbursement') {
          groupedData[key]![1] += amount;
        }
      }

      return groupedData.entries.map<LendingChartData>((e) {
        return LendingChartData(
          period: e.key,
          shareCapital: e.value[0],
          totalDisbursed: e.value[1],
        );
      }).toList();

    } catch (e) {
      debugPrint('LendingRepo [getLendingChartMetrics] Error: $e');
      return [];
    }
  }

  // --- Loans ---

  Future<LoanModel?> getLoanById(String id) async {
    try {
      final numericId = int.tryParse(id);
      
      // 1. Try matching by ID column (primary key, supports both numeric and UUID)
      var response = await _client.from('loans').select('*')
          .eq('id', numericId ?? id)
          .maybeSingle();
      
      if (response != null) return LoanModel.fromJson(response);

      // 2. Fallback: Try matching by shareholder_id
      response = await _client.from('loans').select('*')
          .eq('shareholder_id', id)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      return response != null ? LoanModel.fromJson(response) : null;
    } catch (e) {
      debugPrint('LendingRepo [getLoanById] Error: $e');
      return null;
    }
  }

  Future<LoanModel?> getLoanByLoanRequestId(String requestId) async {
    try {
      final numericId = int.tryParse(requestId);
      final response = await _client
          .from('loans')
          .select('*')
          .eq('loan_request_id', numericId ?? requestId)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      return response != null ? LoanModel.fromJson(response) : null;
    } catch (e) {
      debugPrint('LendingRepo [getLoanByLoanRequestId] Error: $e');
      return null;
    }
  }

  Future<List<LoanModel>> getLoans() async {
    try {
      final response = await _client
          .from('loans')
          .select('*')
          .order('release_date', ascending: false);

      return (response as List)
          .map((json) => LoanModel.fromJson(json))
          .toList();
    } catch (e) {
      debugPrint('Error getting loans: $e');
      return [];
    }
  }

  Future<List<LoanModel>> getLoansByShareholderId(String shareholderId) async {
    try {
      final response = await _client
          .from('loans')
          .select('*')
          .eq('shareholder_id', shareholderId)
          .order('created_at', ascending: false);

      return (response as List)
          .map((json) => LoanModel.fromJson(json as Map<String, dynamic>))
          .toList();
    } on PostgrestException catch (e) {
      debugPrint('LendingRepo ERROR: ${e.message}');
      return [];
    } catch (e) {
      debugPrint('LendingRepo Unexpected Error: $e');
      return [];
    }
  }

  Future<double> getTotalDisbursedLoans() async {
    try {
      final response = await _client.from('loans').select('principal_amount');
      final list = response as List;
      double total = 0.0;
      for (var item in list) {
        total += (item['principal_amount'] as num?)?.toDouble() ?? 0.0;
      }
      return total;
    } catch (e) {
      debugPrint('Error calculating total disbursed loans: $e');
      return 0.0;
    }
  }

  Future<double> getTotalShareholderCapital() async {
    try {
      final response = await _client.from('shareholders').select('total_share_capital');
      final list = response as List;
      double total = 0.0;
      for (var item in list) {
        total += (item['total_share_capital'] as num?)?.toDouble() ?? 0.0;
      }
      return total;
    } catch (e) {
      debugPrint('Error calculating total shareholder capital: $e');
      return 0.0;
    }
  }

  // --- Transactions ---

  Future<List<TransactionModel>> getRecentLoanTransactions({int limit = 5}) async {
    try {
      final response = await _client
          .from('transactions')
          .select('*, shareholders!shareholder_id(full_name)')
          .inFilter('type', ['Loan Disbursement', 'Loan Payment'])
          .order('date', ascending: false)
          .limit(limit);

      return (response as List).map((json) {
        final j = json as Map<String, dynamic>;
        final mapped = Map<String, dynamic>.from(j);
        if (j['shareholders'] != null) {
          mapped['client_name'] = j['shareholders']['full_name'];
        }
        return TransactionModel.fromJson(mapped);
      }).toList();
    } catch (e) {
      debugPrint('Error fetching recent loan transactions: $e');
      return [];
    }
  }

  // --- Loan Requests ---

  Future<LoanRequestModel?> getLoanRequestById(String id) async {
    try {
      final numericId = int.tryParse(id);
      
      // 1. Try matching by ID column (primary key)
      var response = await _client
          .from('loan_requests')
          .select('*, shareholders!shareholder_id(full_name)')
          .eq('id', numericId ?? id)
          .maybeSingle();

      if (response != null) return LoanRequestModel.fromJson(response);

      // 2. Fallback: Try matching by shareholder_id
      response = await _client
          .from('loan_requests')
          .select('*, shareholders!shareholder_id(full_name)')
          .eq('shareholder_id', id)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      return response != null ? LoanRequestModel.fromJson(response) : null;
    } catch (e) {
      debugPrint('LendingRepo [getLoanRequestById] Error: $e');
      return null;
    }
  }

  Future<List<LoanRequestModel>> getLoanRequests({
    int offset = 0,
    int limit = 10,
    String? status,
    String? shareholderId,
    String orderColumn = 'created_at',
    bool ascending = false,
  }) async {
    try {
      var query = _client
          .from('loan_requests')
          .select('''
            *, 
            shareholders!shareholder_id(full_name)
          ''');

      if (shareholderId != null && shareholderId.isNotEmpty) {
        query = query.eq('shareholder_id', shareholderId);
      }

      if (status != null && status.isNotEmpty && status.toLowerCase() != 'all') {
        if (status.trim().toLowerCase() == 'active') {
          query = query.inFilter('status', ['pending', 'approved', 'released']);
        } else {
          final dbStatus = _loanRequestStatusForDb(status);
          if (dbStatus != null) {
            query = query.eq('status', dbStatus);
          }
        }
      }

      final column = orderColumn == 'requested_amount' ? 'requested_amount' : 'created_at';

      final response = await query
          .order(column, ascending: ascending)
          .range(offset, offset + limit - 1);

      return (response as List)
          .map((json) => LoanRequestModel.fromJson(json))
          .toList();
    } on PostgrestException catch (e) {
      debugPrint('Postgrest error: ${e.message}');
      throw Exception('Failed to fetch loan requests: ${e.message}');
    }
  }

  Future<int> getLoanRequestsCount({String? status, String? shareholderId}) async {
    try {
      var query = _client.from('loan_requests').select('id');

      if (shareholderId != null && shareholderId.isNotEmpty) {
        query = query.eq('shareholder_id', shareholderId);
      }

      if (status != null && status.isNotEmpty && status.toLowerCase() != 'all') {
        if (status.trim().toLowerCase() == 'active') {
          query = query.inFilter('status', ['pending', 'approved', 'released']);
        } else {
          final dbStatus = _loanRequestStatusForDb(status);
          if (dbStatus != null) {
            query = query.eq('status', dbStatus);
          }
        }
      }

      final response = await query.count(CountOption.exact);
      return response.count;
    } catch (e) {
      debugPrint('Error getting count: $e');
      return 0;
    }
  }

  Future<String?> checkLoanEligibility(String shareholderId) async {
    try {
      final pendingRequests = await _client.from('loan_requests').select('id').eq('shareholder_id', shareholderId).inFilter('status', ['pending', 'approved']).limit(1).maybeSingle();
      if (pendingRequests != null) return 'You already have an active loan application.';
      final activeLoans = await _client.from('loans').select('id, remaining_balance').eq('shareholder_id', shareholderId).gt('remaining_balance', 0).limit(1).maybeSingle();
      if (activeLoans != null) return 'You have an outstanding loan balance.';
      return null;
    } catch (e) { return 'Could not verify eligibility.'; }
  }

  Future<String> createLoanRequest(LoanRequestModel request, List<String> comakerShareholderIds) async {
    final eligibilityError = await checkLoanEligibility(request.shareholderId);
    if (eligibilityError != null) throw Exception(eligibilityError);

    final loanData = request.toJson();
    loanData['loan_comakers'] = comakerShareholderIds;
    loanData['comaker_decisions'] = {for (final id in comakerShareholderIds) id: ComakerStatus.pending.name};

    final response = await _client.from('loan_requests').insert(loanData).select('id').single();
    final loanId = response['id'].toString();

    await _notifyBorrowerUser(
        borrowerShareholderId: request.shareholderId,
        loanRequestId: loanId,
        title: 'Loan Request Submitted',
        content: 'Your request for ₱${request.requestedAmount.toStringAsFixed(2)} has been submitted.',
        type: 'loan_status'
    );

    for (final comakerId in comakerShareholderIds) {
      try {
        final comakerData = await _client.from('shareholders').select('user_id').eq('id', comakerId).single();
        if (comakerData['user_id'] != null) {
          await _client.from('notifications').insert({
            'user_id': comakerData['user_id'],
            'shareholder_id': comakerId,
            'title': 'Co-maker approval required',
            'content': '${request.shareholderName} listed you as a co-maker.',
            'category': 'transaction',
            'type': 'comaker_request',
            'is_unread': true,
            'metadata': {'loan_request_id': loanId, 'requester_name': request.shareholderName},
          });
        }
      } catch (e) {}
    }

    await _logLoanProcess('LOAN_APPLICATION', 'Request $loanId submitted.', shareholderId: request.shareholderId);
    return loanId;
  }

  Future<void> updateLoanRequestStatus(String id, LoanStatus status, {LoanRequestModel? request}) async {
    try {
      // Fetch latest status to prevent race conditions (double approval)
      if (status == LoanStatus.approved) {
        final current = await _client.from('loan_requests').select('status').eq('id', id).single();
        if (current['status'] != 'pending') {
          throw Exception('Loan request is no longer pending and cannot be approved.');
        }
      }

      if (status == LoanStatus.approved && request != null) {
        final block = request.comakerApprovalBlockReason;
        if (block != null) throw Exception(block);
      }

      await _client.from('loan_requests').update({'status': status.name}).eq('id', id);

      final borrowerId = request?.shareholderId;
      if (borrowerId != null) {
        String title = '';
        String content = '';
        if (status == LoanStatus.approved) {
          title = 'Loan Approved';
          content = 'Your loan request for ₱${request?.requestedAmount.toStringAsFixed(2)} was approved.';
        } else if (status == LoanStatus.rejected) {
          title = 'Loan Rejected';
          content = 'Your loan request has been rejected.';
        } else if (status == LoanStatus.cancelled) {
          title = 'Loan Request Cancelled';
          content = 'Your loan request was successfully cancelled.';
        } else if (status == LoanStatus.released) {
          title = 'Loan Disbursed';
          content = 'Your loan has been released and disbursed.';
        }

        if (title.isNotEmpty) {
          await _notifyBorrowerUser(
            borrowerShareholderId: borrowerId,
            loanRequestId: id,
            title: title,
            content: content,
            type: 'loan_status',
          );
        }
      }
      await _logLoanProcess('LOAN_STATUS_UPDATE', 'Request $id updated to ${status.name}.', shareholderId: borrowerId);
    } on PostgrestException catch (e) {
      throw Exception(e.message);
    }
  }

  Future<void> disburseLoan(LoanModel loan) async {
    // Check if already disbursed to prevent duplicates
    final existing = await _client.from('loans').select('id').eq('loan_request_id', loan.loanRequestId).maybeSingle();
    if (existing != null) {
      throw Exception('Loan has already been disbursed for this request.');
    }

    final loanData = loan.toJson();
    if (loanData['id'] == null || loanData['id'].toString().startsWith('L-')) loanData.remove('id');
    await _client.from('loans').insert(loanData);

    final request = LoanRequestModel(
        id: loan.loanRequestId,
        shareholderId: loan.shareholderId,
        shareholderName: '',
        requestedAmount: loan.principalAmount,
        interestRate: loan.interestRate,
        tenureMonths: loan.tenureMonths,
        purpose: '',
        status: LoanStatus.released,
        createdAt: DateTime.now()
    );

    await updateLoanRequestStatus(loan.loanRequestId, LoanStatus.released, request: request);
    await _logLoanProcess('LOAN_DISBURSED', 'Loan disbursed for request ${loan.loanRequestId}.', shareholderId: loan.shareholderId);
  }

  Future<void> recordLoanPayment({required String loanId, required double amount, required String method}) async {
    final loan = await getLoanById(loanId);
    if (loan == null) throw Exception('Loan not found');
    final newBalance = (loan.remainingBalance - amount).clamp(0.0, double.infinity);
    await _client.from('loans').update({'remaining_balance': newBalance, if (newBalance <= 0) 'status': 'fullyPaid'}).eq('id', loanId);
    await _client.from('transactions').insert({'reference_id': loanId, 'type': 'Loan Payment', 'method': method, 'amount': amount, 'status': 'Successful', 'shareholder_id': loan.shareholderId, 'date': DateTime.now().toIso8601String()});

    await _logLoanProcess('LOAN_PAYMENT', 'Payment of ₱$amount for loan $loanId.', shareholderId: loan.shareholderId);
  }

  Future<void> _notifyBorrowerUser({
    required String borrowerShareholderId,
    required String loanRequestId,
    required String title,
    required String content,
    required String type,
    Map<String, dynamic>? metadata
  }) async {
    if (borrowerShareholderId.isEmpty) return;
    try {
      final borrower = await _client.from('shareholders').select('user_id').eq('id', borrowerShareholderId).maybeSingle();
      if (borrower == null || borrower['user_id'] == null) return;
      await _client.from('notifications').insert({
        'user_id': borrower['user_id'],
        'shareholder_id': borrowerShareholderId,
        'title': title,
        'content': content,
        'category': 'transaction',
        'type': type,
        'is_unread': true,
        'metadata': metadata ?? {'loan_request_id': loanRequestId},
      });
    } catch (e) {
      debugPrint('Notification failed: $e');
    }
  }

  Future<void> setComakerDecision({
    required String loanRequestId,
    required String comakerShareholderId,
    required ComakerStatus status,
  }) async {
    try {
      final row = await _client
          .from('loan_requests')
          .select('comaker_decisions, shareholder_id, loan_comakers, requested_amount')
          .eq('id', loanRequestId)
          .single();

      final borrowerShareholderId = row['shareholder_id']?.toString() ?? '';
      final rawMap = row['comaker_decisions'];
      final Map<String, dynamic> map = rawMap is Map
          ? Map<String, dynamic>.from(rawMap)
          : <String, dynamic>{};

      map[comakerShareholderId] = status.name;
      await _client.from('loan_requests').update({'comaker_decisions': map}).eq('id', loanRequestId);

      if (status == ComakerStatus.rejected && borrowerShareholderId.isNotEmpty) {
        await _notifyBorrowerUser(
          borrowerShareholderId: borrowerShareholderId,
          loanRequestId: loanRequestId,
          title: 'Co-maker rejected loan request',
          content: 'A co-maker rejected your loan request.',
          type: 'comaker_rejected',
        );
      }
    } catch (e) {
      throw Exception('Failed to save co-maker response: $e');
    }
  }

  Future<int> getActiveLoansCount() async {
    try {
      final response = await _client
          .from('loans')
          .select('id')
          .neq('status', 'fullyPaid')
          .count(CountOption.exact);
      return response.count;
    } catch (e) {
      return 0;
    }
  }

  Future<List<InterestRateHistoryModel>> getInterestRateHistory() async {
    try {
      final response = await _client
          .from('interest_rate_history')
          .select('*')
          .order('created_at', ascending: false);

      return (response as List)
          .map((json) => InterestRateHistoryModel.fromJson(json))
          .toList();
    } catch (e) {
      debugPrint('Error fetching interest rate history: $e');
      return [];
    }
  }

  Future<void> updateInterestRate(InterestRateHistoryModel history) async {
    try {
      await _client.from('interest_rate_history').insert(history.toJson());
      await _client.from('interest_settings').upsert({
        'id': 'current_rate',
        'rate': history.newRate,
        'is_active': true,
        'updated_at': DateTime.now().toIso8601String(),
      });
    } on PostgrestException catch (e) {
      throw Exception('Failed to update rate: ${e.message}');
    }
  }

  Future<double> getCurrentInterestRate() async {
    try {
      final response = await _client
          .from('interest_settings')
          .select('rate')
          .eq('is_active', true)
          .maybeSingle();

      if (response == null) return 0.032;
      return (response['rate'] as num).toDouble();
    } catch (e) {
      return 0.032;
    }
  }

  Future<void> deleteLoanRequest(String id) async {
    try {
      await _client.from('loan_requests').delete().eq('id', id);
      await _logLoanProcess('LOAN_CANCELED', 'Loan request $id was canceled.');
    } on PostgrestException catch (e) {
      throw Exception('Failed to delete loan request: ${e.message}');
    }
  }

  String? _loanRequestStatusForDb(String label) {
    final l = label.toLowerCase().trim();
    if (l == 'pending') return 'pending';
    if (l == 'approved') return 'approved';
    if (l == 'rejected') return 'rejected';
    if (l == 'released' || l == 'disbursed') return 'released';
    return null;
  }
}
