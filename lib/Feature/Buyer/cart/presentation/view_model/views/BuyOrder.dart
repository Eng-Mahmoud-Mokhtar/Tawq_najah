import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shimmer/shimmer.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'dart:async';
import '../../../../../../../Core/utiles/Colors.dart';
import '../../../../../../../generated/l10n.dart';
import '../../../../../../Core/Services/api_constants.dart';
import '../../../../../../Core/Widgets/AppBar.dart';

class ApiService {
  static final Dio dio = Dio(
    BaseOptions(
      baseUrl: ApiConstants.baseUrl,
      headers: {
        "Accept": "application/json",
        "Content-Type": "application/json",
      },
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 20),
    ),
  );

  static bool _isInterceptorAdded = false;

  static void addAuthInterceptor() {
    if (_isInterceptorAdded) return;

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          const storage = FlutterSecureStorage();
          final token = await storage.read(key: 'user_token');
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          return handler.next(options);
        },
        onError: (DioException e, handler) {
          return handler.next(e);
        },
      ),
    );
    _isInterceptorAdded = true;
  }
}

class BuyOrder extends StatefulWidget {
  final Map<String, dynamic> productData;
  const BuyOrder({super.key, required this.productData});

  @override
  _BuyOrderState createState() => _BuyOrderState();
}

class _BuyOrderState extends State<BuyOrder> {
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  bool _isDialogShowing = false;
  bool isCashSelected = true;
  bool isVisaSelected = false;
  bool _isLoading = false;
  bool _isDataLoading = true;
  bool _isProcessingPayment = false;
  bool _showWebView = false;
  String? _checkoutUrlDynamic;
  int? _currentCartId;
  InAppWebViewController? _webViewController;
  bool _isPaymentCompleted = false;
  bool _showVisaOption = true;

  void _checkVisaVisibility() {
    final items = widget.productData['items'] ?? [];

    for (var item in items) {
      final ownerType = item['owner_type'] ?? '';
      if (ownerType == 'customer') {
        setState(() {
          _showVisaOption = false;
          isCashSelected = true;
          isVisaSelected = false;
        });
        return;
      }
    }

    setState(() {
      _showVisaOption = true;
    });
  }

  @override
  void initState() {
    super.initState();
    _initializePaymentData();
    _checkVisaVisibility();
  }

  @override
  void dispose() {
    _isDialogShowing = false;
    _isPaymentCompleted = false;
    super.dispose();
  }

  Future<void> _initializePaymentData() async {
    await Future.delayed(const Duration(milliseconds: 1500));
    if (mounted) {
      setState(() {
        _isDataLoading = false;
      });
    }
  }

  void _togglePaymentMethod(bool isCash) {
    setState(() {
      if (isCash) {
        isCashSelected = true;
        isVisaSelected = false;
      } else {
        if (_showVisaOption) {
          isCashSelected = false;
          isVisaSelected = true;
        }
      }
    });
  }

  Future<Map<String, dynamic>?> sendOrderToBackend({
    required int cartId,
    required String paymentMethod,
  }) async {
    try {
      final token = await _storage.read(key: 'user_token');
      if (token == null || token.isEmpty) {
        if (mounted && !_isDialogShowing) {
          _showCustomDialog(
            message: S.of(context).pleaseLoginFirst,
            isSuccess: false,
          );
        }
        return null;
      }

      final response = await ApiService.dio.post(
        "/user/send-order",
        data: {
          "cart_id": cartId,
          "payment_methode": paymentMethod,
          "platform": "flutter",
        },
        options: Options(
          headers: {
            "Authorization": "Bearer $token",
            "Accept": "application/json",
            "Content-Type": "application/json",
          },
        ),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return response.data;
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  Future<void> _handlePaymentCallback(String url) async {
    if (_isPaymentCompleted) return;

    try {
      final uri = Uri.parse(url);

      if (uri.path.contains('/payment/response')) {
        _isPaymentCompleted = true;

        final success = uri.queryParameters['success'];

        if (success == 'true') {
          await _closeWebViewAndShowResult(true, S.of(context).paymentSuccess);
        } else {
          await _closeWebViewAndShowResult(false, S.of(context).paymentRejected);
        }
      }
    } catch (e) {
      if (mounted) {
        await _closeWebViewAndShowResult(false, S.of(context).errorOccurred);
      }
    }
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
                      : KprimaryColor.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  isSuccess ? '✓' : isPending ? '⏳' : '!',
                  style: TextStyle(
                    fontSize: 40,
                    color: isSuccess
                        ? Colors.green
                        : isPending
                        ? Colors.orange
                        : KprimaryColor,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                isSuccess
                    ? S.of(context).successTitle
                    : isPending
                    ? S.of(context).pending
                    : S.of(context).securePayment,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isSuccess
                      ? Colors.green
                      : isPending
                      ? Colors.orange
                      : KprimaryColor,
                ),
              ),
            ],
          ),
          content: Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: KprimaryText),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                _isDialogShowing = false;
              },
              style: TextButton.styleFrom(foregroundColor: KprimaryColor),
              child: Text(
                S.of(context).ok,
                style: const TextStyle(color: KprimaryColor),
              ),
            ),
          ],
        );
      },
    ).then((_) {
      _isDialogShowing = false;
    });
  }

  Future<void> _closeWebViewAndShowResult(
      bool isSuccess,
      String message, {
        bool isPending = false,
      }) async {
    if (mounted) {
      setState(() {
        _showWebView = false;
        _isProcessingPayment = false;
        _checkoutUrlDynamic = null;
      });

      await _showCustomDialog(
        message: message,
        isSuccess: isSuccess,
        isPending: isPending,
      );

      if (mounted) {
        Navigator.of(context).pop(isSuccess);
      }
    }
  }

  Widget _buildInAppWebView() {
    if (_checkoutUrlDynamic == null) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    return InAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(_checkoutUrlDynamic!)),
      initialOptions: InAppWebViewGroupOptions(
        crossPlatform: InAppWebViewOptions(
          javaScriptEnabled: true,
          userAgent: "Mozilla/5.0 (Linux; Android 10) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/100.0.4896.127 Mobile Safari/537.36",
          mediaPlaybackRequiresUserGesture: false,
          javaScriptCanOpenWindowsAutomatically: true,
          clearCache: false,
        ),
        android: AndroidInAppWebViewOptions(
          domStorageEnabled: true,
          databaseEnabled: true,
          supportMultipleWindows: true,
          builtInZoomControls: false,
          displayZoomControls: false,
          allowFileAccess: true,
          allowContentAccess: true,
          loadWithOverviewMode: true,
          useWideViewPort: true,
          mixedContentMode: AndroidMixedContentMode.MIXED_CONTENT_ALWAYS_ALLOW,
        ),
        ios: IOSInAppWebViewOptions(
          allowsInlineMediaPlayback: true,
          allowsBackForwardNavigationGestures: true,
        ),
      ),
      onWebViewCreated: (controller) {
        _webViewController = controller;
      },
      onLoadStart: (controller, url) async {
        if (!mounted) return;
        if (url != null) {
          await _handlePaymentCallback(url.toString());
        }
      },
      onLoadStop: (controller, url) async {
        if (!mounted) return;
        setState(() {
          _isProcessingPayment = false;
        });
        if (url != null) {
          await _handlePaymentCallback(url.toString());
        }
      },
      shouldOverrideUrlLoading: (controller, navigationAction) async {
        final url = navigationAction.request.url.toString();
        await _handlePaymentCallback(url);
        return NavigationActionPolicy.ALLOW;
      },
    );
  }

  Future<void> _placeOrder() async {
    if (_isLoading || _isProcessingPayment || _isDialogShowing) return;

    final cartId = widget.productData['cart_id'] ?? widget.productData['id'] ?? 0;
    _currentCartId = cartId;

    if (isCashSelected) {
      if (!mounted) return;
      setState(() {
        _isLoading = true;
      });
      try {
        final response = await sendOrderToBackend(
          cartId: cartId,
          paymentMethod: 'cash',
        );

        if (mounted) {
          setState(() {
            _isLoading = false;
          });

          if (response != null && (response['status'] == 'success' || response['data'] != null)) {
            await _showCustomDialog(
              message: S.of(context).orderSuccess,
              isSuccess: true,
            );
            if (mounted) {
              Navigator.of(context).pop(true);
            }
          } else {
            await _showCustomDialog(
              message: response?['message'] ?? S.of(context).paymentFailed,
              isSuccess: false,
            );
            if (mounted) {
              Navigator.of(context).pop(false);
            }
          }
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _isLoading = false;
          });
          await _showCustomDialog(
            message: S.of(context).errorOccurred,
            isSuccess: false,
          );
          if (mounted) {
            Navigator.of(context).pop(false);
          }
        }
      }
    }
    else {
      if (!mounted) return;
      setState(() {
        _isProcessingPayment = true;
        _isPaymentCompleted = false;
      });
      try {
        final response = await sendOrderToBackend(
          cartId: cartId,
          paymentMethod: 'visa',
        );
        if (mounted) {
          if (response != null && response['data'] != null) {
            final checkoutUrl = response['data']?['checkout_url'];
            if (checkoutUrl != null && checkoutUrl.toString().isNotEmpty) {
              setState(() {
                _showWebView = true;
                _checkoutUrlDynamic = checkoutUrl.toString();
                _isProcessingPayment = false;
              });
            } else {
              setState(() {
                _isProcessingPayment = false;
              });
              await _showCustomDialog(
                message: S.of(context).paymentFailed,
                isSuccess: false,
              );
              if (mounted) {
                Navigator.of(context).pop(false);
              }
            }
          } else {
            setState(() {
              _isProcessingPayment = false;
            });
            await _showCustomDialog(
              message: response?['message'] ?? S.of(context).paymentFailed,
              isSuccess: false,
            );
            if (mounted) {
              Navigator.of(context).pop(false);
            }
          }
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _isProcessingPayment = false;
          });
          await _showCustomDialog(
            message: S.of(context).errorOccurred,
            isSuccess: false,
          );
          if (mounted) {
            Navigator.of(context).pop(false);
          }
        }
      }
    }
  }

  void _showCancelPaymentDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          S.of(context).confirm,
          style: const TextStyle(color: KprimaryText, fontWeight: FontWeight.bold),
        ),
        content: Text(
          S.of(context).cancelPaymentConfirm,
          style: const TextStyle(color: KprimaryText),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              S.of(context).no,
              style: const TextStyle(color: KprimaryText),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              if (mounted) {
                setState(() {
                  _showWebView = false;
                  _isProcessingPayment = false;
                  _checkoutUrlDynamic = null;
                  _isPaymentCompleted = false;
                });
                _showCustomDialog(
                  message: S.of(context).paymentFailed,
                  isSuccess: false,
                ).then((_) {
                  if (mounted) {
                    Navigator.of(context).pop(false);
                  }
                });
              }
            },
            child: Text(
              S.of(context).yes,
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShimmerLoading(double screenWidth) {
    return Shimmer.fromColors(
      baseColor: Colors.grey[300]!,
      highlightColor: Colors.grey[100]!,
      child: SingleChildScrollView(
        padding: EdgeInsets.all(screenWidth * 0.04),
        child: Column(
          children: List.generate(
            6,
                (index) => Container(
              width: double.infinity,
              height: index == 0 ? screenWidth * 0.45 : screenWidth * 0.12,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              margin: EdgeInsets.only(bottom: screenWidth * 0.03),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOrderSummary(double screenWidth, List<dynamic> items, String currency) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(screenWidth * 0.04),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            spreadRadius: 1,
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            S.of(context).orderSummary,
            style: TextStyle(
              fontSize: screenWidth * 0.04,
              fontWeight: FontWeight.bold,
              color: KprimaryText,
            ),
          ),
          SizedBox(height: screenWidth * 0.02),
          if (items.isEmpty)
            Center(
              child: Padding(
                padding: EdgeInsets.all(screenWidth * 0.04),
                child: Text(
                  S.of(context).noItemsInOrder,
                  style: TextStyle(fontSize: screenWidth * 0.035, color: Colors.grey[600]),
                ),
              ),
            )
          else
            ...items.map((item) => _buildOrderItem(screenWidth, item, currency)).toList(),
        ],
      ),
    );
  }

  Widget _buildOrderItem(double screenWidth, dynamic item, String defaultCurrency) {
    final product = item['ad'] ?? {};
    final int quantity = item['quantity'] ?? 1;
    final double price = (product['price_after_discount'] ?? product['price'] ?? 0.0).toDouble();
    final double itemTotal = price * quantity;

    return Container(
      margin: EdgeInsets.only(bottom: screenWidth * 0.015),
      padding: EdgeInsets.all(screenWidth * 0.02),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade200),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Container(
            width: screenWidth * 0.15,
            height: screenWidth * 0.15,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              color: Colors.grey[100],
            ),
            child: product['images'] != null && (product['images'] as List).isNotEmpty
                ? ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(
                product['images'][0],
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Center(
                  child: Icon(Icons.shopping_bag, size: screenWidth * 0.08, color: Colors.grey[400]),
                ),
              ),
            )
                : Center(
              child: Icon(Icons.shopping_bag, size: screenWidth * 0.08, color: Colors.grey[400]),
            ),
          ),
          SizedBox(width: screenWidth * 0.03),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product['name'] ?? S.of(context).unknown,
                  style: TextStyle(fontSize: screenWidth * 0.035, fontWeight: FontWeight.bold),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Row(
                  children: [
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: screenWidth * 0.02, vertical: screenWidth * 0.008),
                      decoration: BoxDecoration(
                        color: KprimaryColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'x$quantity',
                        style: TextStyle(fontSize: screenWidth * 0.025, fontWeight: FontWeight.bold, color: KprimaryColor),
                      ),
                    ),
                    SizedBox(width: screenWidth * 0.02),
                    Text(
                      '$defaultCurrency ${itemTotal.toStringAsFixed(2)}',
                      style: TextStyle(fontSize: screenWidth * 0.03, color: const Color(0xffFF580E), fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentMethodSection(double screenWidth) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(screenWidth * 0.04),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            spreadRadius: 1,
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            S.of(context).paymentMethod,
            style: TextStyle(fontSize: screenWidth * 0.04, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: screenWidth * 0.02),
          _buildPaymentOption(
            screenWidth,
            isSelected: isCashSelected,
            title: S.of(context).cash,
            onTap: () => _togglePaymentMethod(true),
          ),
          if (_showVisaOption)
            _buildPaymentOption(
              screenWidth,
              isSelected: isVisaSelected,
              title: S.of(context).visa,
              onTap: () => _togglePaymentMethod(false),
            ),
        ],
      ),
    );
  }

  Widget _buildPaymentOption(double screenWidth, {
    required bool isSelected,
    required String title,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: screenWidth * 0.12,
        padding: EdgeInsets.all(screenWidth * 0.02),
        margin: EdgeInsets.only(bottom: screenWidth * 0.01),
        decoration: BoxDecoration(
          border: Border.all(
            color: isSelected ? KprimaryColor : Colors.grey.shade300,
            width: isSelected ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(12),
          color: isSelected ? KprimaryColor.withOpacity(0.05) : Colors.white,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: screenWidth * 0.035,
                fontWeight: FontWeight.w600,
                color: isSelected ? KprimaryColor : KprimaryText,
              ),
            ),
            Container(
              width: screenWidth * 0.06,
              height: screenWidth * 0.06,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: isSelected ? KprimaryColor : Colors.grey.shade400, width: 2),
              ),
              child: isSelected
                  ? Center(
                child: Container(
                  width: screenWidth * 0.03,
                  height: screenWidth * 0.03,
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: KprimaryColor),
                ),
              )
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPriceDetails(double screenWidth, double subtotal, double shipping, double total, String currency) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(screenWidth * 0.04),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            spreadRadius: 1,
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          _buildPriceRow(screenWidth, S.of(context).subtotal, '$currency ${subtotal.toStringAsFixed(2)}'),
          SizedBox(height: screenWidth * 0.015),
          _buildPriceRow(screenWidth, S.of(context).shippingCost, shipping > 0 ? '$currency ${shipping.toStringAsFixed(2)}' : S.of(context).free),
          SizedBox(height: screenWidth * 0.02),
          const Divider(height: 1),
          SizedBox(height: screenWidth * 0.02),
          _buildPriceRow(screenWidth, S.of(context).total, '$currency ${total.toStringAsFixed(2)}', isTotal: true),
        ],
      ),
    );
  }

  Widget _buildPriceRow(double screenWidth, String label, String value, {bool isTotal = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: isTotal ? screenWidth * 0.04 : screenWidth * 0.035,
            fontWeight: isTotal ? FontWeight.bold : FontWeight.normal,
            color: isTotal ? KprimaryText : Colors.grey.shade700,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: isTotal ? screenWidth * 0.04 : screenWidth * 0.035,
            fontWeight: isTotal ? FontWeight.bold : FontWeight.w600,
            color: isTotal ? const Color(0xffFF580E) : KprimaryText,
          ),
        ),
      ],
    );
  }

  Widget _buildInfoNote(double screenWidth) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(screenWidth * 0.03),
      decoration: BoxDecoration(
        color: KprimaryColor.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: KprimaryColor),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, color: KprimaryColor, size: screenWidth * 0.05),
          SizedBox(width: screenWidth * 0.02),
          Expanded(
            child: Text(
              isCashSelected ? S.of(context).cashDeliveryNote : S.of(context).securePaymentNote,
              style: TextStyle(fontSize: screenWidth * 0.03, color: KprimaryColor),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPurchaseButton(double screenWidth, double screenHeight) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: (_isLoading || _isProcessingPayment || _isDialogShowing) ? null : _placeOrder,
        style: ElevatedButton.styleFrom(
          backgroundColor: (_isLoading || _isProcessingPayment || _isDialogShowing) ? Colors.grey : KprimaryColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          padding: EdgeInsets.symmetric(vertical: screenHeight * 0.015),
          elevation: 3,
        ),
        child: Text(
          _getButtonText(),
          style: TextStyle(fontSize: screenWidth * 0.03, fontWeight: FontWeight.bold, color: Colors.white),
        ),
      ),
    );
  }

  String _getButtonText() {
    if (_isLoading) return S.of(context).processing;
    if (_isProcessingPayment) return S.of(context).loadingPaymentPage;
    return S.of(context).completePurchase;
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    final textDirection = Localizations.localeOf(context).languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr;
    final List<dynamic> items = widget.productData['items'] ?? [];
    final double subtotal = widget.productData['subtotal']?.toDouble() ?? 0.0;
    final double shipping = widget.productData['shippingCost']?.toDouble() ?? 0.0;
    final double total = widget.productData['total']?.toDouble() ?? subtotal + shipping;
    final String mainCurrency = widget.productData['currency'] ?? S.of(context).SYP;

    return WillPopScope(
      onWillPop: () async {
        if (_showWebView) {
          _showCancelPaymentDialog();
          return false;
        }
        return true;
      },
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        backgroundColor: const Color(0xfffafafa),
        appBar: CustomAppBar(title: S.of(context).orderDetails),
        body: Stack(
          children: [
            if (!_showWebView)
              _isDataLoading
                  ? _buildShimmerLoading(screenWidth)
                  : Directionality(
                textDirection: textDirection,
                child: SingleChildScrollView(
                  child: Padding(
                    padding: EdgeInsets.all(screenWidth * 0.04),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildOrderSummary(screenWidth, items, mainCurrency),
                        SizedBox(height: screenWidth * 0.03),
                        _buildPaymentMethodSection(screenWidth),
                        SizedBox(height: screenWidth * 0.03),
                        _buildPriceDetails(screenWidth, subtotal, shipping, total, mainCurrency),
                        SizedBox(height: screenWidth * 0.04),
                        _buildInfoNote(screenWidth),
                        SizedBox(height: screenWidth * 0.04),
                        _buildPurchaseButton(screenWidth, screenHeight),
                        SizedBox(height: screenWidth * 0.04),
                      ],
                    ),
                  ),
                ),
              ),
            if (_showWebView)
              Container(
                color: Colors.white,
                child: Column(
                  children: [
                    Expanded(
                      child: Stack(
                        children: [
                          _buildInAppWebView(),
                          if (_isProcessingPayment)
                            Container(
                              color: Colors.black.withOpacity(0.3),
                              child: Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const CircularProgressIndicator(
                                      valueColor: AlwaysStoppedAnimation<Color>(KprimaryColor),
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      S.of(context).loadingPaymentPage,
                                      style: TextStyle(color: Colors.white, fontSize: screenWidth * 0.04),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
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