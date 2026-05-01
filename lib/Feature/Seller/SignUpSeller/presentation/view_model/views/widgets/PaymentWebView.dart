import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:tawqalnajah/core/utiles/colors.dart';
import 'package:tawqalnajah/generated/l10n.dart';
import '../../../../../../Auth/presentation/login.dart';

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
  bool _showWebView = true;
  bool _isPaymentCompleted = false;

  @override
  void dispose() {
    _webViewController?.dispose();
    super.dispose();
  }

  // ✅ FIXED: Force clear all routes and navigate to SuccessPage
  void _handleSuccess() {
    if (_isPaymentCompleted) return;
    _isPaymentCompleted = true;

    if (mounted) {
      // Clear everything and go to SuccessPage
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const LoginScreen()),
            (Route<dynamic> route) => false, // Remove all routes
      );
    }
  }

  void _handleFailure() {
    if (_isPaymentCompleted) return;
    _isPaymentCompleted = true;
    if (mounted) {
     Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => LoginScreen()),
            (Route<dynamic> route) => false,
      );
    }
  }

  void _showCancelPaymentDialog() {
    if (_isPaymentCompleted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          S.of(context).confirm,
          style: const TextStyle(
            color: KprimaryText,
            fontWeight: FontWeight.bold,
          ),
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
              Navigator.pop(context); // Close dialog
              if (mounted) {
                _handleFailure();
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

  Widget _buildInAppWebView() {
    if (widget.checkoutUrl.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    return InAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(widget.checkoutUrl)),
      initialOptions: InAppWebViewGroupOptions(
        crossPlatform: InAppWebViewOptions(
          javaScriptEnabled: true,
          useOnLoadResource: true,
        ),
        android: AndroidInAppWebViewOptions(
          mixedContentMode: AndroidMixedContentMode.MIXED_CONTENT_ALWAYS_ALLOW,
        ),
      ),
      onWebViewCreated: (controller) => _webViewController = controller,
      onLoadStart: (controller, url) async {
        setState(() => _isProcessingPayment = true);
      },
      onLoadStop: (controller, url) async {
        if (mounted) {
          setState(() => _isProcessingPayment = false);
        }
      },
      shouldOverrideUrlLoading: (controller, navigationAction) async {
        final url = navigationAction.request.url.toString();
        final uri = Uri.parse(url);
        final path = uri.path.toLowerCase();

        bool isReturnUrl = path.contains('/payment-status') ||
            path.contains('/confirmedorders') ||
            path.contains('/paymentpage') ||
            path.contains('/success') ||
            path.contains('/fail') ||
            path.contains('/cancel') ||
            path.contains('/error') ||
            url.contains('return') ||
            url.contains('callback');

        if (isReturnUrl) {
          final isSuccess = path.contains('/success') ||
              uri.queryParameters['success'] == 'true' ||
              uri.queryParameters['status'] == 'success' ||
              uri.queryParameters['payment_status'] == 'completed' ||
              url.contains('success=true') ||
              url.contains('status=success');

          if (isSuccess) {
            // Small delay to ensure webview finishes
            Future.delayed(const Duration(milliseconds: 500), () {
              if (mounted) _handleSuccess();
            });
          } else {
            _handleFailure();
          }
          return NavigationActionPolicy.CANCEL;
        }

        return NavigationActionPolicy.ALLOW;
      },
      onLoadError: (controller, url, code, message) {
        print('=== WebView Error === Code: $code, Message: $message');
        setState(() => _isProcessingPayment = false);
        _handleFailure();
      },
      onReceivedHttpError: (controller, request, errorResponse) {
        final url = request.url.toString();

        // Ignore tracking errors
        if (url.contains('google-analytics') ||
            url.contains('doubleclick') ||
            url.contains('favicon.ico')) {
          return;
        }

        setState(() => _isProcessingPayment = false);
        _handleFailure();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;

    return WillPopScope(
      onWillPop: () async {
        if (_showWebView && !_isPaymentCompleted) {
          _showCancelPaymentDialog();
          return false;
        }
        return true;
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            S.of(context).securePayment,
            style: TextStyle(
              fontSize: screenWidth * 0.04,
              fontWeight: FontWeight.bold,
            ),
          ),
          backgroundColor: SecoundColor,
          leading: IconButton(
            icon: Icon(Icons.arrow_back, size: screenWidth * 0.06),
            onPressed: _showCancelPaymentDialog,
          ),
        ),
        body: Stack(
          children: [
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
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
