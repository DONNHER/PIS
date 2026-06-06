import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/lending_models.dart';
import '../models/shareholder_model.dart';
import '../repositories/lending_repository.dart';
import '../repositories/shareholder_repository.dart';

class AddLoanViewModel extends ChangeNotifier {
  final LendingRepository _lendingRepo;
  final ShareholderRepository _shareholderRepo;
  final SupabaseClient _supabase = Supabase.instance.client;

  double _amount = 2000.0;
  int _months = 6;
  double _interestRate = 0.023;
  String _purpose = 'Educational';

  ShareholderModel? _selectedBorrower;
  ShareholderModel? _currentLoggedInShareholder;
  final List<ShareholderModel> _selectedCoMakers = [];
  List<ShareholderModel> _availableShareholders = [];

  String _borrowerSearchQuery = '';
  String _coMakerSearchQuery = '';

  bool _isLoading = false;
  String? _errorMessage;
  String? _eligibilityMessage;

  final List<int> durationOptions = [1, 3, 6, 12];

  AddLoanViewModel(this._lendingRepo, this._shareholderRepo) {
    _init();
  }

  Future<void> _init() async {
    _isLoading = true;
    notifyListeners();

    try {
      // 1. Resolve current logged-in shareholder profile
      final authId = _supabase.auth.currentUser?.id;
      if (authId != null) {
        _currentLoggedInShareholder = await _shareholderRepo.getShareholderByUserId(authId);
        // Pre-select the current user as the borrower by default
        if (_currentLoggedInShareholder != null) {
          _selectedBorrower = _currentLoggedInShareholder;
          
          // Check for loan eligibility based on the "One Active Loan/Request" rule
          _eligibilityMessage = await _lendingRepo.checkLoanEligibility(_currentLoggedInShareholder!.id);
        }
      }

      await Future.wait([
        _loadShareholders(),
        _fetchLiveInterestRate(),
      ]);
    } catch (e) {
      debugPrint('Initialization error: $e');
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> _fetchLiveInterestRate() async {
    try {
      final liveRate = await _lendingRepo.getCurrentInterestRate();
      _interestRate = liveRate;
    } catch (e) {
      debugPrint('Error fetching live interest rate: $e');
    }
  }

  // Calculations
  double get totalInterest => _amount * _interestRate * _months;
  double get totalLoanAmount => _amount + totalInterest;
  double get totalRepayment => totalLoanAmount;
  double get monthlyAmortization => totalRepayment / _months;
  double get processingFee => _amount * 0.05;
  double get netAmountToReceive => _amount - processingFee;

  Future<void> _loadShareholders() async {
    try {
      _availableShareholders = await _shareholderRepo.getShareholders(limit: 100);
    } catch (e) {
      debugPrint('Error loading shareholders: $e');
    }
  }

  // Getters
  double get amount => _amount;
  int get months => _months;
  double get interestRate => _interestRate;
  String get purpose => _purpose;
  ShareholderModel? get selectedBorrower => _selectedBorrower;
  List<ShareholderModel> get selectedCoMakers => _selectedCoMakers;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String? get eligibilityMessage => _eligibilityMessage;
  bool get isEligible => _eligibilityMessage == null;

  /// STRICTURE: Only ever returns the current user in search results
  List<ShareholderModel> get borrowerSearchResults {
    if (_borrowerSearchQuery.isEmpty) return [];
    if (_currentLoggedInShareholder == null) return [];
    
    final query = _borrowerSearchQuery.toLowerCase();
    // Only return the current user if their name matches the search
    if (_currentLoggedInShareholder!.fullName.toLowerCase().contains(query)) {
      return [_currentLoggedInShareholder!];
    }
    return [];
  }

  /// Co-makers can be anyone EXCEPT the current borrower (self) AND the logged-in user
  List<ShareholderModel> get coMakerSearchResults {
    if (_coMakerSearchQuery.isEmpty) return [];
    final query = _coMakerSearchQuery.toLowerCase();
    return _availableShareholders.where((s) {
      if (_selectedBorrower?.id == s.id) return false;
      if (_currentLoggedInShareholder?.id == s.id) return false;
      if (_selectedCoMakers.any((cm) => cm.id == s.id)) return false;
      return s.fullName.toLowerCase().contains(query);
    }).toList();
  }

  void setBorrowerSearchQuery(String query) => { _borrowerSearchQuery = query, notifyListeners() };
  void setCoMakerSearchQuery(String query) => { _coMakerSearchQuery = query, notifyListeners() };

  void setBorrower(ShareholderModel? borrower) {
    // Only allow selecting self
    if (borrower != null && borrower.id != _currentLoggedInShareholder?.id) return;
    
    _selectedBorrower = borrower;
    _borrowerSearchQuery = '';
    if (borrower != null) {
      _selectedCoMakers.removeWhere((cm) => cm.id == borrower.id);
    }
    notifyListeners();
  }

  void setAmount(double value) { _amount = value; notifyListeners(); }
  void setMonths(int value) { _months = value; notifyListeners(); }
  void setPurpose(String value) { _purpose = value; notifyListeners(); }

  void toggleCoMaker(ShareholderModel shareholder) {
    if (_selectedCoMakers.any((s) => s.id == shareholder.id)) {
      _selectedCoMakers.removeWhere((s) => s.id == shareholder.id);
    } else if (_selectedCoMakers.length < 2) {
      _selectedCoMakers.add(shareholder);
      _coMakerSearchQuery = '';
    }
    notifyListeners();
  }

  Future<bool> submitLoanRequest() async {
    if (_selectedBorrower == null || _selectedCoMakers.length < 2) {
      _errorMessage = 'Missing borrower or comakers';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final comakerIds = _selectedCoMakers.map((c) => c.id).toList();

      final request = LoanRequestModel(
        id: '',
        shareholderId: _selectedBorrower!.id,
        shareholderName: _selectedBorrower!.fullName,
        requestedAmount: _amount,
        interestRate: _interestRate,
        tenureMonths: _months,
        purpose: _purpose,
        status: LoanStatus.pending,
        createdAt: DateTime.now(),
        loanComakers: comakerIds,
      );

      await _lendingRepo.createLoanRequest(request, comakerIds);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
