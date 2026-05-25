import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:percent_indicator/linear_percent_indicator.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shimmer/shimmer.dart';
import '../../../../../../../Core/Services/api_constants.dart';
import '../../../../../../../Core/Widgets/AppBar.dart';
import '../../../../../../../Core/utiles/Colors.dart';
import '../../../../../../../generated/l10n.dart';

class AccountInfoSeller extends StatefulWidget {
  const AccountInfoSeller({super.key});

  @override
  State<AccountInfoSeller> createState() => _AccountInfoSellerState();
}

class _AccountInfoSellerState extends State<AccountInfoSeller>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // API client
  final _api = _AccountInfoApi();

  // Plan details state
  bool _loadingPlan = true;
  String? _planError;
  String? _planStartDate;
  String? _planEndDate;

  // Renewal states
  bool _showPeriodSelector = false;
  String? _selectedPeriod;
  bool _isSubmittingRenew = false;

  // Ratings state
  bool _loadingRates = true;
  String? _ratesError;
  double _overallRating = 0.0;
  List<double> _ratesDistribution = [0, 0, 0, 0, 0];

  // Error state
  bool _hasConnectionError = false;
  String? _globalErrorMessage;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);

    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        Future.microtask(() {
          if (mounted) setState(() {});
        });
      }
    });

    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loadingPlan = true;
      _planError = null;
      _loadingRates = true;
      _ratesError = null;
      _hasConnectionError = false;
      _globalErrorMessage = null;
      _showPeriodSelector = false;
      _selectedPeriod = null;
    });

    try {
      final plan = await _api.getSellerPlanDetails();
      setState(() {
        _planStartDate = _formatDisplayDate(plan.startDate);
        _planEndDate = _formatDisplayDate(plan.endDate);
        _loadingPlan = false;
      });
    } catch (e) {
      setState(() {
        _planError = e.toString();
        _loadingPlan = false;
        _hasConnectionError = _hasConnectionError || _isNetworkError(e);
        _globalErrorMessage = _getUserFriendlyErrorMessage(e.toString());
      });
    }

    try {
      final rates = await _api.getSellerRates();
      final normalized = _normalizeDistribution(rates.distribution);
      setState(() {
        _overallRating = rates.overall;
        _ratesDistribution = normalized;
        _loadingRates = false;
      });
    } catch (e) {
      setState(() {
        _ratesError = e.toString();
        _loadingRates = false;
        _hasConnectionError = _hasConnectionError || _isNetworkError(e);
        _globalErrorMessage ??= _getUserFriendlyErrorMessage(e.toString());
      });
    }
  }

  bool _isNetworkError(dynamic error) {
    final errorString = error.toString().toLowerCase();
    return errorString.contains('timeout') ||
        errorString.contains('network') ||
        errorString.contains('socket') ||
        errorString.contains('connection') ||
        errorString.contains('dio') ||
        (error is DioException && error.type != DioExceptionType.cancel);
  }

  String _getUserFriendlyErrorMessage(String technicalMessage) {
    final s = S.of(context);
    final lowerMessage = technicalMessage.toLowerCase();

    if (lowerMessage.contains('timeout') || lowerMessage.contains('timed out')) {
      return s.timeoutError;
    } else if (lowerMessage.contains('no internet') || lowerMessage.contains('network')) {
      return s.networkError;
    } else if (lowerMessage.contains('server') || lowerMessage.contains('500') || lowerMessage.contains('502')) {
      return s.serverError;
    } else if (lowerMessage.contains('unauthorized') || lowerMessage.contains('401')) {
      return s.sessionExpired;
    } else if (lowerMessage.contains('token') || lowerMessage.contains('login')) {
      return s.pleaseLoginFirst;
    }

    return s.defaultError;
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  List<double> _normalizeDistribution(List<double> raw) {
    if (raw.isEmpty) return [0, 0, 0, 0, 0];

    final sum = raw.fold<double>(0, (p, c) => p + c);
    if (sum <= 0) {
      return raw.length == 5
          ? raw.map((e) => e > 1 ? (e / 100).clamp(0.0, 1.0) : e.clamp(0.0, 1.0)).toList()
          : [0, 0, 0, 0, 0];
    }
    final percents = raw.map((c) => (c / sum)).toList();
    if (percents.length == 5) return percents;
    if (percents.length > 5) return percents.take(5).toList();
    return [...percents, ...List<double>.filled(5 - percents.length, 0)];
  }

  String _formatDisplayDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '--/--/----';
    final s = raw.trim();

    final iso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s);
    if (iso != null) {
      final y = int.tryParse(iso.group(1)!);
      final m = int.tryParse(iso.group(2)!);
      final d = int.tryParse(iso.group(3)!);
      if (y != null && m != null && d != null) return '$d/$m/$y';
    }

    final dmy = RegExp(r'^(\d{1,2})[\/\-](\d{1,2})[\/\-](\d{4})$').firstMatch(s);
    if (dmy != null) {
      final d = dmy.group(1)!;
      final m = dmy.group(2)!;
      final y = dmy.group(3)!;
      return '$d/$m/$y';
    }

    final pickIso = RegExp(r'(\d{4})-(\d{2})-(\d{2})').firstMatch(s);
    if (pickIso != null) {
      final y = int.tryParse(pickIso.group(1)!);
      final m = int.tryParse(pickIso.group(2)!);
      final d = int.tryParse(pickIso.group(3)!);
      if (y != null && m != null && d != null) return '$d/$m/$y';
    }

    return s;
  }

  void _showErrorDialog(String message) {
    final s = S.of(context);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Column(
          children: [
            const Icon(Icons.error, color: Colors.red, size: 50),
            const SizedBox(height: 10),
            Text(s.failedTitle, style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(message, textAlign: TextAlign.center),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: KprimaryColor),
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.ok, style: const TextStyle(color: Colors.white)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    final s = S.of(context);

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: SizedBox(
        height: screenHeight * 0.8,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(height: screenHeight * 0.04),
            Icon(
              Icons.network_check,
              color: Colors.grey,
              size: screenWidth * 0.15,
            ),
            SizedBox(height: screenHeight * 0.02),
            Text(
              s.timeoutError,
              style: TextStyle(
                fontSize: screenWidth * 0.035,
                color: Colors.grey,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: screenHeight * 0.04),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: screenWidth * 0.1),
              child: ElevatedButton(
                onPressed: _loadAll,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xffFF580E),
                  minimumSize: Size(screenWidth * 0.04, screenHeight * 0.04),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: Text(
                  s.tryAgain,
                  style: TextStyle(
                    fontSize: screenWidth * 0.035,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            SizedBox(height: screenHeight * 0.02),
          ],
        ),
      ),
    );
  }

  Widget _shimmerWrapper({required Widget child}) {
    return Shimmer.fromColors(
      baseColor: Colors.grey.shade300,
      highlightColor: Colors.grey.shade100,
      child: child,
    );
  }

  Widget _shimmerLine({double width = double.infinity, double height = 14, double radius = 8}) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.grey.shade300,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }

  Widget _shimmerCircle({double size = 48}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.grey.shade300,
        shape: BoxShape.circle,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    final s = S.of(context);

    if (_hasConnectionError && (_loadingPlan || _loadingRates)) {
      return Scaffold(
        backgroundColor: SecoundColor,
        appBar: CustomAppBar(title: s.AccountInfo),
        body: _buildErrorState(context),
      );
    }

    return Scaffold(
      backgroundColor: SecoundColor,
      appBar: CustomAppBar(title: s.AccountInfo),
      body: Column(
        children: [
          TabBar(
            controller: _tabController,
            labelColor: KprimaryColor,
            unselectedLabelColor: Colors.grey.shade600,
            labelStyle: TextStyle(
              fontSize: screenWidth * 0.035,
              fontWeight: FontWeight.bold,
              fontFamily: 'Tajawal',
            ),
            unselectedLabelStyle: TextStyle(
              fontSize: screenWidth * 0.035,
              fontWeight: FontWeight.w400,
              fontFamily: 'Tajawal',
            ),
            indicatorColor: KprimaryColor,
            indicatorWeight: 2.5,
            indicatorSize: TabBarIndicatorSize.tab,
            tabs: [
              Tab(text: s.contract_history),
              Tab(text: s.ratings),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _buildContractTab(context, screenWidth, screenHeight),
                _buildRatingsTab(context, screenWidth, screenHeight),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContractTab(
      BuildContext context,
      double screenWidth,
      double screenHeight,
      ) {
    if (_planError != null && _isNetworkError(_planError)) {
      return _buildErrorState(context);
    }
    final s = S.of(context);

    return RefreshIndicator(
      onRefresh: _loadAll,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Padding(
          padding: EdgeInsets.all(screenWidth * 0.04),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(
                  horizontal: screenWidth * 0.05,
                  vertical: screenHeight * 0.02,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(screenWidth * 0.04),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _loadingPlan
                        ? _shimmerWrapper(child: _shimmerLine(width: screenWidth * 0.25, height: 18))
                        : Text(
                      s.start_date,
                      style: TextStyle(
                        fontSize: screenWidth * 0.035,
                        fontWeight: FontWeight.bold,
                        color: KprimaryText,
                      ),
                    ),
                    _loadingPlan
                        ? _shimmerWrapper(child: _shimmerLine(width: screenWidth * 0.3, height: 16))
                        : Text(
                      _planError != null ? s.error : (_planStartDate ?? '--/--/----'),
                      style: TextStyle(
                        fontSize: screenWidth * 0.035,
                        color: _planError != null ? Colors.red : Colors.grey[700],
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: screenHeight * 0.02),

              Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(
                  horizontal: screenWidth * 0.04,
                  vertical: screenHeight * 0.02,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(screenWidth * 0.03),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _loadingPlan
                        ? _shimmerWrapper(child: _shimmerLine(width: screenWidth * 0.25, height: 18))
                        : Text(
                      s.end_date,
                      style: TextStyle(
                        fontSize: screenWidth * 0.035,
                        fontWeight: FontWeight.bold,
                        color: KprimaryText,
                      ),
                    ),
                    _loadingPlan
                        ? _shimmerWrapper(child: _shimmerLine(width: screenWidth * 0.3, height: 16))
                        : Text(
                      _planError != null ? s.error : (_planEndDate ?? '--/--/----'),
                      style: TextStyle(
                        fontSize: screenWidth * 0.035,
                        color: _planError != null ? Colors.red : Colors.grey[700],
                      ),
                    ),
                  ],
                ),
              ),

              SizedBox(height: screenHeight * 0.02),

              Row(
                children: [
                  Checkbox(
                    value: _showPeriodSelector,
                    activeColor: KprimaryColor,
                    onChanged: (v) {
                      setState(() {
                        _showPeriodSelector = v ?? false;
                        if (!_showPeriodSelector) {
                          _selectedPeriod = null;
                        }
                      });
                    },
                  ),
                  Text(
                    s.renew_contract,
                    style: TextStyle(
                      fontSize: screenWidth * 0.035,
                      fontWeight: FontWeight.w500,
                      color: KprimaryText,
                    ),
                  ),
                ],
              ),

              if (_showPeriodSelector) ...[
                SizedBox(height: screenHeight * 0.015),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: screenWidth * 0.03),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedPeriod,
                      hint: Text(
                        s.duration,
                        style: TextStyle(
                          fontSize: screenWidth * 0.03,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      isExpanded: true,
                      icon: Icon(Icons.keyboard_arrow_down, color: Colors.grey.shade600),
                      dropdownColor: Colors.white,
                      style: TextStyle(
                        fontSize: screenWidth * 0.03,
                        color: KprimaryText,
                        fontWeight: FontWeight.w500,
                      ),
                      items: [
                        DropdownMenuItem(value: '3', child: Text(s.threeMonths)),
                        DropdownMenuItem(value: '6', child: Text(s.sixMonths)),
                        DropdownMenuItem(value: '12', child: Text(s.oneYear)),
                      ],
                      onChanged: (v) {
                        setState(() {
                          _selectedPeriod = v;
                        });
                      },
                    ),
                  ),
                ),
              ],

              SizedBox(height: screenHeight * 0.03),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: (_selectedPeriod == null || _isSubmittingRenew)
                      ? null
                      : () async {
                    setState(() {
                      _isSubmittingRenew = true;
                    });

                    try {
                      final paymentData = await _api.renewPlan(_selectedPeriod!);

                      if (paymentData['checkout_url'] == null || paymentData['checkout_url']!.isEmpty) {
                        throw Exception(s.invalidData);
                      }

                      if (!mounted) return;

                      final result = await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PaymentWebView(
                            checkoutUrl: paymentData['checkout_url']!,
                            clientSecret: paymentData['client_secret']!,
                            publicKey: paymentData['public_key']!,
                          ),
                        ),
                      );

                    } catch (e) {
                      if (mounted) _showErrorDialog(e.toString());
                    } finally {
                      if (mounted) {
                        setState(() {
                          _isSubmittingRenew = false;
                        });
                      }
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: (_selectedPeriod == null)
                        ? Colors.grey.shade400
                        : const Color(0xff1D3A77),
                    minimumSize: Size(double.infinity, screenHeight * 0.065),
                    padding: EdgeInsets.symmetric(vertical: screenHeight * 0.015),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(screenWidth * 0.03),
                    ),
                  ),
                  child: _isSubmittingRenew
                      ? SizedBox(
                    height: screenHeight * 0.025,
                    width: screenHeight * 0.025,
                    child: const CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                      : Text(
                    s.renew_contract,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRatingsTab(
      BuildContext context,
      double screenWidth,
      double screenHeight,
      ) {
    if (_ratesError != null && _isNetworkError(_ratesError)) {
      return _buildErrorState(context);
    }
    final s = S.of(context);
    final starPercents = _ratesDistribution.length == 5 ? _ratesDistribution : [0, 0, 0, 0, 0];

    return RefreshIndicator(
      onRefresh: _loadAll,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Padding(
          padding: EdgeInsets.all(screenWidth * 0.05),
          child: Container(
            width: double.infinity,
            padding: EdgeInsets.all(screenWidth * 0.04),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(screenWidth * 0.03),
              boxShadow: [
                BoxShadow(
                  color: Colors.black12,
                  blurRadius: 5,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _loadingRates
                        ? _shimmerWrapper(child: _shimmerLine(width: screenWidth * 0.35, height: 18))
                        : Text(
                      s.overall_rating,
                      style: TextStyle(
                        fontSize: screenWidth * 0.035,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Row(
                      children: [
                        if (_loadingRates) ...[
                          _shimmerWrapper(child: _shimmerLine(width: screenWidth * 0.15, height: 18)),
                          SizedBox(width: screenWidth * 0.02),
                          _shimmerWrapper(child: _shimmerCircle(size: screenWidth * 0.05)),
                        ] else ...[
                          Text(
                            (_overallRating).toStringAsFixed(1),
                            style: TextStyle(
                              fontSize: screenWidth * 0.035,
                              fontWeight: FontWeight.bold,
                              color: KprimaryColor,
                            ),
                          ),
                          SizedBox(width: screenWidth * 0.02),
                          Icon(Icons.star, color: Colors.amber, size: screenWidth * 0.05),
                        ],
                      ],
                    ),
                  ],
                ),

                if (_ratesError != null && !_loadingRates) ...[
                  SizedBox(height: screenHeight * 0.02),
                  Text(
                    s.error,
                    style: TextStyle(color: Colors.red, fontSize: screenWidth * 0.03),
                  ),
                ],

                SizedBox(height: screenHeight * 0.02),

                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: 5,
                  itemBuilder: (context, index) {
                    final stars = 5 - index;
                    final percent = _loadingRates ? 0.0 : (starPercents[index].clamp(0.0, 1.0)).toDouble();
                    return Padding(
                      padding: EdgeInsets.symmetric(vertical: screenHeight * 0.008),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          SizedBox(
                            width: screenWidth * 0.18,
                            child: _loadingRates
                                ? _shimmerWrapper(
                              child: Row(
                                children: [
                                  _shimmerLine(width: 22, height: 18),
                                  SizedBox(width: 6),
                                  _shimmerCircle(size: screenWidth * 0.045),
                                ],
                              ),
                            )
                                : Row(
                              children: [
                                Text(
                                  "$stars ",
                                  style: TextStyle(
                                    fontSize: screenWidth * 0.035,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Icon(Icons.star, color: Colors.amber, size: screenWidth * 0.045),
                              ],
                            ),
                          ),
                          Expanded(
                            child: _loadingRates
                                ? _shimmerWrapper(child: _shimmerLine(height: 10, radius: 8))
                                : LinearPercentIndicator(
                              lineHeight: 8.0,
                              percent: percent,
                              backgroundColor: Colors.grey[300],
                              progressColor: KprimaryColor,
                              barRadius: const Radius.circular(8),
                            ),
                          ),
                          SizedBox(width: screenWidth * 0.03),
                          _loadingRates
                              ? _shimmerWrapper(child: _shimmerLine(width: 40, height: 14))
                              : Text(
                            "${(percent * 100).toStringAsFixed(0)}%",
                            style: TextStyle(
                              fontSize: screenWidth * 0.03,
                              color: Colors.grey[700],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================== API layer ==============================

class PaymentWebView extends StatefulWidget {
  final String checkoutUrl;
  final String clientSecret;
  final String publicKey;

  const PaymentWebView({
    super.key,
    required this.checkoutUrl,
    required this.clientSecret,
    required this.publicKey,
  });

  @override
  State<PaymentWebView> createState() => _PaymentWebViewState();
}

class _PaymentWebViewState extends State<PaymentWebView> {
  InAppWebViewController? _webViewController;

  bool _isProcessingPayment = false;
  bool _isPaymentCompleted = false;
  bool _isDialogShowing = false;

  @override
  void dispose() {
    _webViewController?.dispose();
    super.dispose();
  }

  Future<void> _showCustomDialog({
    required String message,
    required bool isSuccess,
    bool isPending = false,
  }) async {
    if (_isDialogShowing || !mounted) return;

    _isDialogShowing = true;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          title: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(30),
                decoration: BoxDecoration(
                  color: isSuccess
                      ? Colors.green.withOpacity(0.1)
                      : isPending
                      ? Colors.orange.withOpacity(0.1)
                      : Colors.red.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  isSuccess
                      ? '✓'
                      : isPending
                      ? '⏳'
                      : '✗',
                  style: TextStyle(
                    fontSize: 40,
                    color: isSuccess
                        ? Colors.green
                        : isPending
                        ? Colors.orange
                        : Colors.red,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                isSuccess
                    ? S.of(context).successTitle
                    : isPending
                    ? S.of(context).pending
                    : S.of(context).failedTitle,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isSuccess
                      ? Colors.green
                      : isPending
                      ? Colors.orange
                      : Colors.red,
                ),
              ),
            ],
          ),
          content: Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: KprimaryText,
            ),
          ),
          actions: [
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                },
                child: Text(
                  S.of(context).ok,
                  style: const TextStyle(
                    color: KprimaryColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );

    _isDialogShowing = false;

    if (mounted) {
      Navigator.of(context).pop(isSuccess);
    }
  }

  Future<void> _handleSuccess() async {
    if (_isPaymentCompleted) return;

    _isPaymentCompleted = true;

    await _showCustomDialog(
      message: S.of(context).paymentSuccess,
      isSuccess: true,
    );
  }

  Future<void> _handleFailure() async {
    if (_isPaymentCompleted) return;

    _isPaymentCompleted = true;

    await _showCustomDialog(
      message: S.of(context).paymentFailed,
      isSuccess: false,
    );
  }

  Future<void> _handlePending() async {
    if (_isPaymentCompleted) return;

    _isPaymentCompleted = true;

    await _showCustomDialog(
      message: S.of(context).pending,
      isSuccess: false,
      isPending: true,
    );
  }

  Widget _buildInAppWebView() {
    if (widget.checkoutUrl.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    return InAppWebView(
      initialUrlRequest: URLRequest(
        url: WebUri(widget.checkoutUrl),
      ),

      initialOptions: InAppWebViewGroupOptions(
        crossPlatform: InAppWebViewOptions(
          javaScriptEnabled: true,
          useOnLoadResource: true,
          clearCache: true,
        ),
        android: AndroidInAppWebViewOptions(
          mixedContentMode:
          AndroidMixedContentMode.MIXED_CONTENT_ALWAYS_ALLOW,
        ),
      ),

      onWebViewCreated: (controller) {
        _webViewController = controller;
      },

      onLoadStart: (controller, url) async {
        if (mounted) {
          setState(() {
            _isProcessingPayment = true;
          });
        }

        if (url != null && !_isPaymentCompleted) {
          final currentUrl = url.toString();
          await _checkPaymentStatus(currentUrl);
        }
      },

      onLoadStop: (controller, url) async {
        if (mounted) {
          setState(() {
            _isProcessingPayment = false;
          });
        }

        if (url != null && !_isPaymentCompleted) {
          final currentUrl = url.toString();
          await _checkPaymentStatus(currentUrl);
        }
      },

      shouldOverrideUrlLoading:
          (controller, navigationAction) async {
        final currentUrl = navigationAction.request.url.toString();

        final handled = await _checkPaymentStatus(currentUrl);

        if (handled) {
          return NavigationActionPolicy.CANCEL;
        }

        return NavigationActionPolicy.ALLOW;
      },

      onLoadError: (controller, url, code, message) async {
        if (mounted) {
          setState(() {
            _isProcessingPayment = false;
          });
        }

        // تجاهل الأخطاء الوهمية
        if (code == -999 ||
            message.toLowerCase().contains("cancelled")) {
          return;
        }

        await _handleFailure();
      },

      onReceivedHttpError:
          (controller, request, errorResponse) async {
        final url = request.url.toString();

        // تجاهل الروابط الثانوية
        if (url.contains('google-analytics') ||
            url.contains('doubleclick') ||
            url.contains('favicon.ico')) {
          return;
        }

        if (mounted) {
          setState(() {
            _isProcessingPayment = false;
          });
        }

        await _handleFailure();
      },
    );
  }

  Future<bool> _checkPaymentStatus(String url) async {
    if (_isPaymentCompleted) return true;

    final uri = Uri.tryParse(url);
    if (uri == null) return false;

    final path = uri.path.toLowerCase();
    final query = uri.queryParameters;
    final fullUrl = url.toLowerCase();

    // ======================
    // ✅ SUCCESS CHECK
    // ======================
    final isSuccess =
        query['status'] == 'success' ||
            query['success'] == 'true' ||
            path.contains('success') ||
            fullUrl.contains('approved') ||
            fullUrl.contains('txn_response_code=approved');

    // ======================
    // ❌ FAILED CHECK
    // ======================
    final isFailed =
        query['status'] == 'failed' ||
            query['success'] == 'false' ||
            path.contains('fail') ||
            path.contains('error') ||
            path.contains('cancel') ||
            fullUrl.contains('declined');

    // ======================
    // ⏳ PENDING CHECK
    // ======================
    final isPending =
        query['status'] == 'pending' ||
            fullUrl.contains('pending');

    // ======================
    // 🔔 CALLBACK SUPPORT
    // ======================
    final isCallback =
        path.contains('callback') ||
            fullUrl.contains('callback');

    // ======================
    // ACTIONS
    // ======================

    if ((isSuccess || isCallback && query['status'] == 'success') &&
        !_isPaymentCompleted) {
      Future.microtask(() => _handleSuccess());
      return true;
    }

    if (isPending && !_isPaymentCompleted) {
      Future.microtask(() => _handlePending());
      return true;
    }

    if (isFailed && !_isPaymentCompleted) {
      Future.microtask(() => _handleFailure());
      return true;
    }

    return false;
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;

    return WillPopScope(
      onWillPop: () async {
        if (_isPaymentCompleted) {
          return true;
        }

        await _handleFailure();
        return false;
      },

      child: Scaffold(
        appBar: AppBar(
          backgroundColor: SecoundColor,
          title: Text(
            S.of(context).securePayment,
            style: TextStyle(
              fontSize: screenWidth * 0.04,
              fontWeight: FontWeight.bold,
            ),
          ),
          leading: IconButton(
            icon: Icon(
              Icons.arrow_back,
              size: screenWidth * 0.06,
            ),
            onPressed: () async {
              await _handleFailure();
            },
          ),
        ),
        body: Stack(
          children: [
            Container(
              color: Colors.white,
              child: _buildInAppWebView(),
            ),
            if (_isProcessingPayment)
              Container(
                color: Colors.black.withOpacity(0.3),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation<Color>(
                          KprimaryColor,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        S.of(context).loadingPaymentPage,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: screenWidth * 0.04,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AccountInfoApi {
  _AccountInfoApi({
    Dio? dio,
    FlutterSecureStorage? storage,
  })  : _dio = dio ?? Dio(),
        _storage = storage ?? const FlutterSecureStorage();

  final Dio _dio;
  final FlutterSecureStorage _storage;

  static const String baseUrl = ApiConstants.baseUrl;
  static const String ratesEndpoint = '$baseUrl/user/saller-rates';
  static const String planDetailsEndpoint = '$baseUrl/user/auth/saller-plan-details';
  static const String renewPlanEndpoint = '$baseUrl/user/auth/saller-renew-plan';

  Future<String?> _getToken() async {
    final token = await _storage.read(key: 'user_token');
    return token;
  }

  Options _buildOptions(String token) {
    return Options(
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      },
    );
  }

  Future<_SellerPlanDetails> getSellerPlanDetails() async {
    final token = await _getToken();
    if (token == null || token.isEmpty) {
      throw Exception('Token is missing. Please login.');
    }

    final res = await _dio.get(
      planDetailsEndpoint,
      options: _buildOptions(token),
    );

    if (res.statusCode != null && res.statusCode! >= 200 && res.statusCode! < 300) {
      final model = _SellerPlanDetails.fromAny(res.data);
      return model;
    }

    final errorMsg = _extractErrorMessage(res.data);
    throw Exception(errorMsg ?? 'Failed to load plan details: ${res.statusCode}');
  }

  Future<_SellerRates> getSellerRates() async {
    final token = await _getToken();
    if (token == null || token.isEmpty) {
      throw Exception('Token is missing. Please login.');
    }

    final res = await _dio.get(
      ratesEndpoint,
      options: _buildOptions(token),
    );

    if (res.statusCode != null && res.statusCode! >= 200 && res.statusCode! < 300) {
      final model = _SellerRates.fromAny(res.data);
      return model;
    }

    final errorMsg = _extractErrorMessage(res.data);
    throw Exception(errorMsg ?? 'Failed to load rates: ${res.statusCode}');
  }

  Future<Map<String, String>> renewPlan(String period) async {
    final token = await _getToken();
    if (token == null || token.isEmpty) {
      throw Exception('Token is missing. Please login.');
    }

    final formData = FormData.fromMap({
      'period': period,
      'platform': 'flutter',
    });

    try {
      final res = await _dio.post(
        renewPlanEndpoint,
        data: formData,
        options: _buildOptions(token),
      );

      if (res.statusCode != null && res.statusCode! >= 200 && res.statusCode! < 300) {
        final data = res.data;

        if (data is Map) {
          if (data['status'] == 200 && data['data'] != null) {
            final paymentData = data['data'] as Map;
            return {
              'client_secret': paymentData['client_secret']?.toString() ?? '',
              'public_key': paymentData['public_key']?.toString() ?? '',
              'checkout_url': paymentData['checkout_url']?.toString() ?? '',
            };
          }

          if (data['checkout_url'] != null) {
            return {
              'client_secret': data['client_secret']?.toString() ?? '',
              'public_key': data['public_key']?.toString() ?? '',
              'checkout_url': data['checkout_url']?.toString() ?? '',
            };
          }
        }

        throw Exception('Invalid response format from server');
      }

      final errorMsg = _extractErrorMessage(res.data);
      throw Exception(errorMsg ?? 'Failed to renew plan: ${res.statusCode}');

    } on DioException catch (e) {
      if (e.response != null) {
        final errorMsg = _extractErrorMessage(e.response?.data);
        throw Exception(errorMsg ?? 'Network error: ${e.message}');
      }
      throw Exception('Connection error: ${e.message}');
    }
  }

  String? _extractErrorMessage(dynamic data) {
    if (data is Map) {
      if (data['message'] != null && data['message'].toString().isNotEmpty) {
        return data['message'].toString();
      }
      if (data['error'] != null && data['error'].toString().isNotEmpty) {
        return data['error'].toString();
      }
      if (data['errors'] != null && data['errors'] is Map) {
        final errors = data['errors'] as Map;
        if (errors.isNotEmpty) {
          return errors.values.first.toString();
        }
      }
    }
    return null;
  }
}

class _SellerPlanDetails {
  final String? startDate;
  final String? endDate;

  _SellerPlanDetails({this.startDate, this.endDate});

  static _SellerPlanDetails fromAny(dynamic data) {
    Map<String, dynamic>? map;

    if (data is Map<String, dynamic>) {
      map = data;
    } else if (data is List && data.isNotEmpty && data.first is Map<String, dynamic>) {
      map = data.first as Map<String, dynamic>;
    }

    if (map != null && map['data'] is Map<String, dynamic>) {
      map = map['data'] as Map<String, dynamic>;
    }

    String? pickString(Map<String, dynamic>? src, List<String> keys) {
      if (src == null) return null;
      for (final k in keys) {
        final v = src[k];
        if (v != null) {
          final s = v.toString().trim();
          if (s.isNotEmpty) return s;
        }
      }
      return null;
    }

    final start = pickString(map, ['start_date', 'startDate', 'contract_start', 'begin_date', 'start']);
    final end = pickString(map, ['end_date', 'endDate', 'contract_end', 'finish_date', 'end']);

    return _SellerPlanDetails(startDate: start, endDate: end);
  }
}

class _SellerRates {
  final double overall;
  final List<double> distribution;

  _SellerRates({
    required this.overall,
    required this.distribution,
  });

  static _SellerRates fromAny(dynamic data) {
    Map<String, dynamic>? map;
    if (data is Map<String, dynamic>) {
      map = data;
    }

    if (map != null && map['data'] is List) {
      final list = (map['data'] as List).whereType<Map>().toList();

      final bucketsCount = <int, double>{1: 0, 2: 0, 3: 0, 4: 0, 5: 0};
      final bucketsPercent = <int, double>{1: 0, 2: 0, 3: 0, 4: 0, 5: 0};

      bool anyCount = false;
      bool anyPercent = false;

      for (final item in list) {
        final rateRaw = item['rate'] ?? item['stars'] ?? item['star'] ?? item['rating'];
        int? star;
        if (rateRaw is num) star = rateRaw.toInt();
        if (rateRaw is String) star = int.tryParse(rateRaw);
        if (star == null || star < 1 || star > 5) continue;

        final countRaw = item['count'];
        if (countRaw != null) {
          double c = 0;
          if (countRaw is num) c = countRaw.toDouble();
          if (countRaw is String) c = double.tryParse(countRaw) ?? 0;
          bucketsCount[star] = (bucketsCount[star] ?? 0) + c;
          if (c > 0) anyCount = true;
        }

        final percRaw = item['percentage'] ?? item['percent'];
        if (percRaw != null) {
          double p = 0;
          if (percRaw is String) {
            final cleaned = percRaw.replaceAll('%', '').trim();
            final val = double.tryParse(cleaned);
            if (val != null) p = val / 100.0;
          } else if (percRaw is num) {
            p = percRaw > 1 ? (percRaw.toDouble() / 100.0) : percRaw.toDouble();
          }
          bucketsPercent[star] = p;
          if (p > 0) anyPercent = true;
        }
      }

      List<double> distribution;
      double overall;

      if (anyCount) {
        final total = bucketsCount.values.fold<double>(0, (p, c) => p + c);
        if (total > 0) {
          distribution = [
            (bucketsCount[5] ?? 0) / total,
            (bucketsCount[4] ?? 0) / total,
            (bucketsCount[3] ?? 0) / total,
            (bucketsCount[2] ?? 0) / total,
            (bucketsCount[1] ?? 0) / total,
          ];
          overall = ((bucketsCount[5] ?? 0) * 5 +
              (bucketsCount[4] ?? 0) * 4 +
              (bucketsCount[3] ?? 0) * 3 +
              (bucketsCount[2] ?? 0) * 2 +
              (bucketsCount[1] ?? 0) * 1) /
              total;
        } else {
          distribution = [0, 0, 0, 0, 0];
          overall = 0;
        }
      } else if (anyPercent) {
        distribution = [
          (bucketsPercent[5] ?? 0),
          (bucketsPercent[4] ?? 0),
          (bucketsPercent[3] ?? 0),
          (bucketsPercent[2] ?? 0),
          (bucketsPercent[1] ?? 0),
        ];
        final sumPerc = distribution.fold<double>(0, (p, c) => p + c);
        overall = sumPerc > 0
            ? ((bucketsPercent[5] ?? 0) * 5 +
            (bucketsPercent[4] ?? 0) * 4 +
            (bucketsPercent[3] ?? 0) * 3 +
            (bucketsPercent[2] ?? 0) * 2 +
            (bucketsPercent[1] ?? 0) * 1) /
            sumPerc
            : 0;
      } else {
        distribution = [0, 0, 0, 0, 0];
        overall = 0;
      }

      return _SellerRates(overall: overall, distribution: distribution);
    }

    if (map != null && map['data'] is Map<String, dynamic>) {
      map = map['data'] as Map<String, dynamic>;
    }

    double pickDouble(Map<String, dynamic>? src, List<String> keys, {double defaultValue = 0.0}) {
      if (src == null) return defaultValue;
      for (final k in keys) {
        final v = src[k];
        if (v is num) return v.toDouble();
        if (v is String) {
          final p = double.tryParse(v);
          if (p != null) return p;
        }
      }
      return defaultValue;
    }

    final overall = pickDouble(map, [
      'overall',
      'average',
      'rating',
      'rate',
      'overall_rating',
      'avg_rating',
    ], defaultValue: 0.0).clamp(0.0, 5.0);

    List<double> dist = [];
    dynamic distRaw;
    if (map != null) {
      distRaw = map['distribution'] ??
          map['stars_distribution'] ??
          map['histogram'] ??
          map['stars'] ??
          map['rates'];
    }

    if (distRaw is List) {
      if (distRaw.isNotEmpty && distRaw.first is num) {
        dist = distRaw.map<double>((e) => (e as num).toDouble()).toList();
      } else if (distRaw.isNotEmpty && distRaw.first is Map) {
        final buckets = <int, double>{};
        for (final item in distRaw) {
          if (item is Map) {
            final s = item['stars'] ?? item['star'] ?? item['rating'] ?? item['grade'];
            final c = item['count'] ?? item['value'] ?? item['percent'];
            int? star;
            double? val;
            if (s is num) star = s.toInt();
            if (s is String) star = int.tryParse(s);
            if (c is num) val = c.toDouble();
            if (c is String) {
              final cleaned = c.replaceAll('%', '').trim();
              final parsed = double.tryParse(cleaned);
              if (parsed != null) val = parsed > 1 ? parsed / 100.0 : parsed;
            }
            if (star != null && val != null) {
              buckets[star] = (buckets[star] ?? 0) + val;
            }
          }
        }
        dist = [
          buckets[5] ?? 0,
          buckets[4] ?? 0,
          buckets[3] ?? 0,
          buckets[2] ?? 0,
          buckets[1] ?? 0,
        ];
      }
    } else if (distRaw is Map) {
      final m = distRaw;
      double getVal(dynamic k) {
        final v = m[k];
        if (v is num) return v.toDouble();
        if (v is String) {
          final cleaned = v.replaceAll('%', '').trim();
          final parsed = double.tryParse(cleaned);
          if (parsed != null) return parsed > 1 ? parsed / 100.0 : parsed;
        }
        return 0.0;
      }

      dist = [
        getVal('5') + getVal(5),
        getVal('4') + getVal(4),
        getVal('3') + getVal(3),
        getVal('2') + getVal(2),
        getVal('1') + getVal(1),
      ];
    }

    if (dist.length < 5) {
      dist = [...dist, ...List<double>.filled(5 - dist.length, 0)];
    } else if (dist.length > 5) {
      dist = dist.take(5).toList();
    }

    return _SellerRates(overall: overall, distribution: dist);
  }
}