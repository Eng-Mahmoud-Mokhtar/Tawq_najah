import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shimmer/shimmer.dart';
import '../../../../../../../Core/Services/api_constants.dart';
import '../../../../../../../Core/Widgets/AppBar.dart';
import '../../../../../../../Core/utiles/Colors.dart';
import '../../../../../../../generated/l10n.dart';

class BankAccountPage extends StatefulWidget {
  const BankAccountPage({super.key});

  @override
  State<BankAccountPage> createState() => _BankAccountPageState();
}

class _BankAccountPageState extends State<BankAccountPage> {
  final TextEditingController _accountNumberController = TextEditingController();
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final FocusNode _focusNode = FocusNode();
  final Dio _dio = Dio();
  CancelToken _cancelToken = CancelToken();

  bool _isLoading = false;
  bool _isFetching = true;
  bool _isSaved = false;
  bool _isEditing = false;
  String? _savedAccountNumber;
  String? _originalAccountNumber;
  String? _errorMessage;
  bool _hasConnectionError = false;

  @override
  void initState() {
    super.initState();
    _fetchAccountDetails();
    _accountNumberController.addListener(_formatAccountNumber);
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _accountNumberController.removeListener(_formatAccountNumber);
    _accountNumberController.dispose();
    if (!_cancelToken.isCancelled) {
      _cancelToken.cancel("Disposed");
    }
    super.dispose();
  }

  // ================= FORMAT ACCOUNT NUMBER LIKE VISA CARD =================
  void _formatAccountNumber() {
    if (!_isEditing) return;

    String text = _accountNumberController.text.replaceAll(' ', '');
    if (text.length > 14) {
      text = text.substring(0, 14);
    }

    String formatted = '';
    for (int i = 0; i < text.length; i++) {
      if (i == 4 || i == 8 || i == 12) {
        formatted += ' ';
      }
      formatted += text[i];
    }

    if (_accountNumberController.text != formatted) {
      _accountNumberController.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
  }

  // ================= START EDIT =================
  void _startEdit() {
    setState(() {
      _isEditing = true;
      _originalAccountNumber = _savedAccountNumber;
      _accountNumberController.text = _savedAccountNumber != null
          ? _formatDisplayNumber(_savedAccountNumber!)
          : '';
      _errorMessage = null;
    });
    _focusNode.requestFocus();
  }

  // ================= CANCEL EDIT =================
  void _cancelEdit() {
    setState(() {
      _isEditing = false;
      _accountNumberController.text = _maskAccountNumber(_savedAccountNumber ?? '');
      _errorMessage = null;
    });
    _focusNode.unfocus();
  }

  // ================= TOKEN =================
  Future<String?> _getToken() async {
    try {
      String? token = await _storage.read(key: 'user_token');
      if (token == null || token.isEmpty) {
        token = await _storage.read(key: 'token');
      }
      if (token == null || token.isEmpty) {
        token = await _storage.read(key: 'access_token');
      }
      return token;
    } catch (e) {
      return null;
    }
  }

  // ================= FORMAT DISPLAY NUMBER =================
  String _formatDisplayNumber(String number) {
    if (number.isEmpty) return '';
    final cleanNumber = number.replaceAll(' ', '');
    if (cleanNumber.length != 14) return number;

    return '${cleanNumber.substring(0, 4)} ${cleanNumber.substring(4, 8)} ${cleanNumber.substring(8, 12)} ${cleanNumber.substring(12, 14)}';
  }

  // ================= MASK ACCOUNT NUMBER =================
  String _maskAccountNumber(String number) {
    if (number.isEmpty) return '';
    final cleanNumber = number.replaceAll(' ', '');
    if (cleanNumber.length != 14) return '';

    final masked = '**** **** **** ${cleanNumber.substring(12, 14)}';
    return masked;
  }

  // ================= VALIDATE ACCOUNT NUMBER =================
  String? _validateAccountNumber(String? value) {
    if (value == null || value.isEmpty) {
      return S.current.fieldRequired;
    }
    final trimmed = value.trim().replaceAll(' ', '');
    if (trimmed.length != 14) {
      return '${S.current.accountNumber} ${S.current.mustBe14Digits}';
    }
    if (!RegExp(r'^\d{14}$').hasMatch(trimmed)) {
      return '${S.current.accountNumber} ${S.current.mustContainNumbersOnly}';
    }
    return null;
  }

  // ================= GET CLEAN NUMBER =================
  String _getCleanNumber() {
    return _accountNumberController.text.trim().replaceAll(' ', '');
  }

  // ================= CHECK IF NUMBER CHANGED =================
  bool _hasNumberChanged() {
    if (_savedAccountNumber == null && _getCleanNumber().isNotEmpty) return true;
    if (_savedAccountNumber != null && _savedAccountNumber != _getCleanNumber()) return true;
    return false;
  }

  // ================= FETCH ACCOUNT DETAILS =================
  Future<void> _fetchAccountDetails() async {
    setState(() {
      _isFetching = true;
      _errorMessage = null;
      _hasConnectionError = false;
    });

    try {
      final token = await _getToken();
      if (token == null || token.isEmpty) {
        setState(() {
          _errorMessage = S.current.pleaseLoginFirst;
          _isFetching = false;
        });
        return;
      }

      if (!_cancelToken.isCancelled) _cancelToken.cancel('cancelling previous');
      _cancelToken = CancelToken();

      final response = await _dio.get(
        '${ApiConstants.baseUrl}/user/saller-show-account-details',
        options: Options(
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
          },
        ),
        cancelToken: _cancelToken,
      );

      if (response.statusCode == 200) {
        final data = response.data as Map<String, dynamic>;
        if (data['status'] == 200 && data['data'] != null) {
          final accountNumber = data['data']['account_number'];
          if (accountNumber != null && accountNumber.toString().isNotEmpty) {
            final fullNumber = accountNumber.toString().replaceAll(' ', '');
            setState(() {
              _savedAccountNumber = fullNumber;
              _accountNumberController.text = _maskAccountNumber(fullNumber);
              _isSaved = true;
              _isEditing = false;
              _isFetching = false;
            });
            return;
          }
        }
      }
      setState(() {
        _isSaved = false;
        _isFetching = false;
      });
    } catch (e) {
      if (e is DioException && e.type == DioExceptionType.cancel) return;
      setState(() {
        _isFetching = false;
        _hasConnectionError = true;
        _errorMessage = _getUserFriendlyErrorMessage(e.toString());
      });
    }
  }

  String _getUserFriendlyErrorMessage(String technicalMessage) {
    final lowerMessage = technicalMessage.toLowerCase();

    if (lowerMessage.contains('timeout') || lowerMessage.contains('timed out')) {
      return S.current.connectionTimeout;
    } else if (lowerMessage.contains('no internet') || lowerMessage.contains('network')) {
      return S.current.connectionError;
    } else if (lowerMessage.contains('server') || lowerMessage.contains('500') || lowerMessage.contains('502')) {
      return S.current.serverError;
    } else if (lowerMessage.contains('unauthorized') || lowerMessage.contains('401')) {
      return S.current.sessionExpired;
    } else if (lowerMessage.contains('token') || lowerMessage.contains('login')) {
      return S.current.pleaseLoginFirst;
    }

    return S.current.defaultError;
  }

  // ================= UPDATE ACCOUNT NUMBER =================
  Future<void> _updateAccountNumber() async {
    // التحقق من تغيير الرقم
    if (!_hasNumberChanged()) {
      setState(() {
        _errorMessage = S.current.noChangesDetected;
        _isEditing = false;
        _accountNumberController.text = _maskAccountNumber(_savedAccountNumber ?? '');
      });
      _focusNode.unfocus();
      return;
    }

    final accountNumber = _getCleanNumber();
    final validationError = _validateAccountNumber(accountNumber);
    if (validationError != null) {
      setState(() {
        _errorMessage = validationError;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final token = await _getToken();
      if (token == null || token.isEmpty) {
        setState(() {
          _errorMessage = S.current.pleaseLoginFirst;
          _isLoading = false;
        });
        return;
      }

      final response = await _dio.post(
        '${ApiConstants.baseUrl}/user/saller-edit-account-details',
        data: {'account_number': accountNumber},
        options: Options(
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
            'Content-Type': 'application/x-www-form-urlencoded',
          },
        ),
      );

      final data = response.data as Map<String, dynamic>;

      if (response.statusCode == 200 && data['status'] == 200) {
        setState(() {
          _savedAccountNumber = accountNumber;
          _accountNumberController.text = _maskAccountNumber(accountNumber);
          _isSaved = true;
          _isEditing = false;
          _errorMessage = null;
          _isLoading = false;
        });

        // ✅ التعديل رقم 1: إضافة debugPrint واستخدام الرسالة المترجمة في الـ Dialog
        debugPrint('API Success Message: ${data['message']}');
        _showSuccessDialog(S.current.visaUpdated);
      } else {
        // ✅ التعديل رقم 2: إضافة debugPrint للخطأ
        String errorMessage = _handleApiError(data);
        debugPrint('API Error Message: ${data['message']}');
        setState(() {
          _errorMessage = errorMessage;
          _isLoading = false;
        });
        _showErrorDialog(errorMessage);
      }
    } on DioException catch (e) {
      String errorMessage = _handleDioError(e);
      setState(() {
        _errorMessage = errorMessage;
        _isLoading = false;
      });
      _showErrorDialog(errorMessage);
    } catch (e) {
      setState(() {
        _errorMessage = S.current.serverError;
        _isLoading = false;
      });
      _showErrorDialog(S.current.serverError);
    }
  }

  // ================= SAVE NEW ACCOUNT NUMBER =================
  Future<void> _saveAccountNumber() async {
    final accountNumber = _getCleanNumber();
    final validationError = _validateAccountNumber(accountNumber);
    if (validationError != null) {
      setState(() {
        _errorMessage = validationError;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final token = await _getToken();
      if (token == null || token.isEmpty) {
        setState(() {
          _errorMessage = S.current.pleaseLoginFirst;
          _isLoading = false;
        });
        return;
      }

      final response = await _dio.post(
        '${ApiConstants.baseUrl}/user/saller-add-account-details',
        data: {'account_number': accountNumber},
        options: Options(
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
            'Content-Type': 'application/x-www-form-urlencoded',
          },
        ),
      );

      final data = response.data as Map<String, dynamic>;

      if (response.statusCode == 200 && data['status'] == 200) {
        setState(() {
          _savedAccountNumber = accountNumber;
          _accountNumberController.text = _maskAccountNumber(accountNumber);
          _isSaved = true;
          _isEditing = false;
          _errorMessage = null;
          _isLoading = false;
        });

        // ✅ التعديل رقم 3: إضافة debugPrint واستخدام الرسالة المترجمة في الـ Dialog
        debugPrint('API Success Message: ${data['message']}');
        _showSuccessDialog(S.current.visaUpdated);
      } else {
        // ✅ التعديل رقم 4: إضافة debugPrint للخطأ
        String errorMessage = _handleApiError(data);
        debugPrint('API Error Message: ${data['message']}');
        setState(() {
          _errorMessage = errorMessage;
          _isLoading = false;
        });
        _showErrorDialog(errorMessage);
      }
    } on DioException catch (e) {
      String errorMessage = _handleDioError(e);
      setState(() {
        _errorMessage = errorMessage;
        _isLoading = false;
      });
      _showErrorDialog(errorMessage);
    } catch (e) {
      setState(() {
        _errorMessage = S.current.serverError;
        _isLoading = false;
      });
      _showErrorDialog(S.current.serverError);
    }
  }

  // ================= HANDLE API ERRORS =================
  String _handleApiError(Map<String, dynamic> data) {
    // التحقق من وجود رسالة خطأ محددة من السيرفر
    if (data['message'] != null) {
      String message = data['message'].toString();

      // ترجمة رسائل الخطأ الشائعة من السيرفر
      if (message.contains('validation.digits')) {
        return '${S.current.accountNumber} ${S.current.mustBe14Digits}';
      }
      if (message.contains('already exists') || message.contains('موجود')) {
        return S.current.accountAlreadyExists;
      }
      if (message.contains('No changes') || message.contains('نفس')) {
        return S.current.noChangesDetected;
      }
      if (message.contains('required') || message.contains('مطلوب')) {
        return S.current.fieldRequired;
      }

      return message;
    }

    // التحقق من وجود أخطاء في الحقول
    if (data['errors'] != null) {
      if (data['errors']['account_number'] != null) {
        String error = data['errors']['account_number'][0];
        if (error == 'validation.digits') {
          return '${S.current.accountNumber} ${S.current.mustBe14Digits}';
        }
        return error;
      }
    }

    return S.current.defaultError;
  }

  String _handleDioError(DioException e) {
    if (e.response != null) {
      // محاولة استخراج رسالة الخطأ من استجابة السيرفر
      try {
        final data = e.response?.data as Map<String, dynamic>;
        if (data['message'] != null) {
          return data['message'].toString();
        }
        if (data['errors'] != null) {
          return S.current.validationError;
        }
      } catch (_) {}

      // أخطاء HTTP
      switch (e.response?.statusCode) {
        case 400:
          return S.current.invalidData;
        case 401:
          return S.current.sessionExpired;
        case 403:
          return S.current.forbidden;
        case 404:
          return S.current.accountNotFound;
        case 500:
        case 502:
        case 503:
          return S.current.serverError;
        default:
          return S.current.defaultError;
      }
    } else if (e.type == DioExceptionType.connectionTimeout) {
      return S.current.connectionTimeout;
    } else if (e.type == DioExceptionType.receiveTimeout) {
      return S.current.connectionTimeout;
    } else if (e.type == DioExceptionType.connectionError) {
      return S.current.connectionError;
    } else if (e.type == DioExceptionType.cancel) {
      return S.current.requestCancelled;
    }

    return S.current.defaultError;
  }

  // ================= SHOW SUCCESS DIALOG =================
  void _showSuccessDialog(String message) {
    final screenWidth = MediaQuery.of(context).size.width;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(screenWidth * 0.03),
        ),
        title: Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green, size: screenWidth * 0.06),
            SizedBox(width: screenWidth * 0.02),
            Text(
              S.current.successTitle,
              style: TextStyle(
                fontSize: screenWidth * 0.04,
                fontWeight: FontWeight.bold,
                color: KprimaryText,
              ),
            ),
          ],
        ),
        content: Text(
          message,
          style: TextStyle(fontSize: screenWidth * 0.035),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              S.current.ok,
              style: TextStyle(color: KprimaryColor, fontSize: screenWidth * 0.035),
            ),
          ),
        ],
      ),
    );
  }

  // ================= SHOW ERROR DIALOG =================
  void _showErrorDialog(String message) {
    final screenWidth = MediaQuery.of(context).size.width;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(screenWidth * 0.03),
        ),
        title: Row(
          children: [
            Icon(Icons.error_outline, color: Colors.red, size: screenWidth * 0.06),
            SizedBox(width: screenWidth * 0.02),
            Text(
              S.current.error,
              style: TextStyle(
                fontSize: screenWidth * 0.04,
                fontWeight: FontWeight.bold,
                color: Colors.red,
              ),
            ),
          ],
        ),
        content: Text(
          message,
          style: TextStyle(fontSize: screenWidth * 0.035),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              S.current.ok,
              style: TextStyle(color: KprimaryColor, fontSize: screenWidth * 0.035),
            ),
          ),
        ],
      ),
    );
  }

  // ================= BUILD ERROR STATE =================
  Widget _buildErrorState(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: SizedBox(
        height: screenHeight * 0.8,
        child: Center(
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
                S.current.connectionTimeout,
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
                  onPressed: _fetchAccountDetails,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xffFF580E),
                    minimumSize: Size(screenWidth * 0.4, screenHeight * 0.04),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Text(
                    S.current.tryAgain,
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
      ),
    );
  }

  // ================= BUILD SHIMMER LOADING =================
  Widget _buildShimmerLoading(double screenWidth) {
    return Padding(
      padding: EdgeInsets.only(top: screenWidth * 0.1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Shimmer.fromColors(
            baseColor: Colors.grey[300]!,
            highlightColor: Colors.grey[100]!,
            child: Container(
              width: screenWidth * 0.5,
              height: screenWidth * 0.06,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(screenWidth * 0.02),
              ),
            ),
          ),
          SizedBox(height: screenWidth * 0.06),
          Shimmer.fromColors(
            baseColor: Colors.grey[300]!,
            highlightColor: Colors.grey[100]!,
            child: Container(
              width: double.infinity,
              height: screenWidth * 0.15,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(screenWidth * 0.02),
              ),
            ),
          ),
          SizedBox(height: screenWidth * 0.06),
          Shimmer.fromColors(
            baseColor: Colors.grey[300]!,
            highlightColor: Colors.grey[100]!,
            child: Container(
              width: double.infinity,
              height: screenWidth * 0.12,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(screenWidth * 0.02),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    double screenHeight = MediaQuery.of(context).size.height;
    double screenWidth = MediaQuery.of(context).size.width;

    if (_hasConnectionError && _isFetching) {
      return Scaffold(
        backgroundColor: SecoundColor,
        appBar: CustomAppBar(title: S.current.bankAccount),
        body: _buildErrorState(context),
      );
    }

    return Scaffold(
      backgroundColor: SecoundColor,
      appBar: CustomAppBar(title: S.current.bankAccount),
      body: Padding(
        padding: EdgeInsets.all(screenWidth * 0.04),
        child: _isFetching
            ? _buildShimmerLoading(screenWidth)
            : Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            /// عنوان الصفحة
            Text(
              S.current.accountNumber,
              style: TextStyle(
                color: KprimaryText,
                fontSize: screenWidth * 0.04,
                fontWeight: FontWeight.bold,
              ),
            ),

            SizedBox(height: screenHeight * 0.02),

            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xffFAFAFA),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _errorMessage != null ? const Color(0xffDD0C0C) : const Color(0xffE9E9E9),
                      width: 1.5,
                    ),
                  ),
                  child: TextField(
                    textDirection: TextDirection.ltr,

                    controller: _accountNumberController,
                    focusNode: _focusNode,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(14),
                    ],
                    maxLength: 19, // 14 digits + 4 spaces
                    textAlign: TextAlign.left,
                    enabled: _isEditing || (!_isSaved),
                    style: TextStyle(
                      fontSize: screenWidth * 0.04,
                      color: KprimaryText,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.5,
                    ),
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: '1234 5678 9012 34',
                      hintStyle: TextStyle(
                        fontSize: screenWidth * 0.035,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey.shade600,
                      ),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: screenWidth * 0.04,
                        vertical: screenWidth * 0.035,
                      ),
                    ),
                  ),
                ),

                if (_errorMessage != null && !_isLoading && !_isFetching)
                  Padding(
                    padding: EdgeInsets.only(
                      top: screenHeight * 0.01,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.error_outline,
                          color: const Color(0xffDD0C0C),
                          size: screenWidth * 0.04,
                        ),
                        SizedBox(width: screenWidth * 0.02),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: TextStyle(
                              color: const Color(0xffDD0C0C),
                              fontSize: screenWidth * 0.03,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),

            SizedBox(height: screenHeight * 0.02),
            if (_isLoading)
              Center(
                child: CircularProgressIndicator(
                  color: KprimaryColor,
                  strokeWidth: 3,
                ),
              )
            else if (_isSaved && !_isEditing)
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: screenHeight * 0.05,
                      child: ElevatedButton(
                        onPressed: _startEdit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: KprimaryColor,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: Text(
                          S.current.edit,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: screenWidth * 0.035,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              )
            else if (_isEditing && _isSaved)
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: screenHeight * 0.05,
                        child: ElevatedButton(
                          onPressed: _updateAccountNumber,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: KprimaryColor,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: Text(
                            S.current.save,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: screenWidth * 0.035,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: screenWidth * 0.02),
                    Expanded(
                      child: SizedBox(
                        height: screenHeight * 0.05,
                        child: ElevatedButton(
                          onPressed: _cancelEdit,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: SecoundColor,
                            side: const BorderSide(color: Color(0xffE72929)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: Text(
                            S.current.cancel,
                            style: TextStyle(
                              color: const Color(0xffE72929),
                              fontSize: screenWidth * 0.035,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              else if (!_isSaved)
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: screenHeight * 0.05,
                          child: ElevatedButton(
                            onPressed: _saveAccountNumber,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: KprimaryColor,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            child: Text(
                              S.current.save,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: screenWidth * 0.035,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
          ],
        ),
      ),
    );
  }
}