import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../../../../../Core/Widgets/AppBar.dart';
import '../../../../../../Core/utiles/Colors.dart';
import '../../../../../../generated/l10n.dart';
import '../../../../../../Core/Services/api_constants.dart';

class TermsConditions extends StatefulWidget {
  const TermsConditions({super.key});

  @override
  State<TermsConditions> createState() => _TermsConditionsState();
}

class _TermsConditionsState extends State<TermsConditions> {
  final Dio _dio = Dio();
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();

  bool _isLoading = true;
  bool _hasError = false;
  String _errorMessage = '';
  String _termsHtml = '';

  @override
  void initState() {
    super.initState();
    _loadTermsConditions();
  }

  Future<String?> _getToken() async {
    try {
      final token = await _secureStorage.read(key: 'user_token');
      if (token != null && token.isNotEmpty) {
        if (token.startsWith('Bearer ')) {
          return token;
        }
        return 'Bearer $token';
      }
      return null;
    } catch (e) {
      print('❌ Error reading token: $e');
      return null;
    }
  }

  Future<void> _loadTermsConditions() async {
    print('=== Loading Terms & Conditions ===');

    setState(() {
      _isLoading = true;
      _hasError = false;
      _errorMessage = '';
    });

    try {
      final token = await _getToken();

      _dio.options.headers = {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };

      if (token != null && token.isNotEmpty) {
        _dio.options.headers['Authorization'] = token;
      }

      _dio.options.connectTimeout = const Duration(seconds: 30);
      _dio.options.receiveTimeout = const Duration(seconds: 30);

      final response = await _dio.get(
        '${ApiConstants.baseUrl}/termAndCon',
      );

      print('✅ Terms & Conditions API Response received');
      print('Status Code: ${response.statusCode}');

      if (response.statusCode == 200) {
        final data = response.data;

        if (data['status'] == 200) {
          final termsData = data['data'];
          final htmlContent = termsData['value'] ?? '';

          print('✅ Terms & Conditions loaded successfully');

          setState(() {
            _termsHtml = htmlContent;
            _isLoading = false;
          });
        } else {
          print('❌ API returned error: ${data['message']}');
          setState(() {
            _hasError = true;
            _errorMessage = data['message'] ?? S.of(context).failedToLoadData;
            _isLoading = false;
          });
        }
      } else {
        print('❌ HTTP Error: ${response.statusCode}');
        setState(() {
          _hasError = true;
          _errorMessage = '${S.of(context).connectionError}: ${response.statusCode}';
          _isLoading = false;
        });
      }
    } on DioException catch (e) {
      print('❌ DioException: ${e.message}');
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.sendTimeout) {
        setState(() {
          _hasError = true;
          _errorMessage = S.of(context).connectionTimeout;
          _isLoading = false;
        });
      } else if (e.type == DioExceptionType.connectionError) {
        setState(() {
          _hasError = true;
          _errorMessage = S.of(context).cannotConnectToServer;
          _isLoading = false;
        });
      } else {
        setState(() {
          _hasError = true;
          _errorMessage = '${S.of(context).connectionError}: ${e.message}';
          _isLoading = false;
        });
      }
    } catch (e) {
      print('❌ Unexpected error: $e');
      setState(() {
        _hasError = true;
        _errorMessage = '${S.of(context).connectionError}: $e';
        _isLoading = false;
      });
    }
  }

  List<Widget> _parseHtmlContent(String htmlContent, double screenWidth) {
    List<Widget> widgets = [];

    // تنظيف النص من المسافات الزائدة
    String content = htmlContent.trim();

    // تقسيم المحتوى حسب العلامات الرئيسية
    List<String> parts = [];
    StringBuffer currentPart = StringBuffer();
    bool inTag = false;
    String currentTag = '';

    for (int i = 0; i < content.length; i++) {
      String char = content[i];

      if (char == '<') {
        inTag = true;
        currentTag = '';
      } else if (char == '>') {
        inTag = false;

        // معالجة العلامة
        if (currentTag.startsWith('/')) {
          // علامة إغلاق
          String tagName = currentTag.substring(1);
          if (tagName == 'h1' || tagName == 'h2' || tagName == 'h3' || tagName == 'p' || tagName == 'ul' || tagName == 'li') {
            if (currentPart.toString().trim().isNotEmpty) {
              widgets.addAll(_parseTextWithFormatting(currentPart.toString().trim(), screenWidth, tagName));
              currentPart.clear();
            }
          }
        } else {
          // علامة فتح
          String tagName = currentTag.split(' ')[0];
          if (tagName == 'h1' || tagName == 'h2' || tagName == 'h3' || tagName == 'p' || tagName == 'ul' || tagName == 'li' || tagName == 'strong') {
            // نضيف مسافة قبل العلامة الجديدة
            if (currentPart.toString().trim().isNotEmpty) {
              widgets.addAll(_parseTextWithFormatting(currentPart.toString().trim(), screenWidth, 'text'));
              currentPart.clear();
            }
          }
        }
        currentTag = '';
      } else if (inTag) {
        currentTag += char;
      } else {
        currentPart.write(char);
      }
    }

    // إضافة ما تبقى
    if (currentPart.toString().trim().isNotEmpty) {
      widgets.addAll(_parseTextWithFormatting(currentPart.toString().trim(), screenWidth, 'text'));
    }

    // إضافة حقوق النشر في النهاية
    widgets.add(SizedBox(height: screenWidth * 0.06));
    widgets.add(Center(
      child: Text(
        'حقوق النشر © 2025 موقع وتطبيق طوق النجاة - جميع الحقوق محفوظة',
        style: TextStyle(
          fontSize: screenWidth * 0.03,
          color: Colors.black54,
          fontFamily: 'Tajawal',
        ),
        textAlign: TextAlign.center,
      ),
    ));

    return widgets;
  }

  List<Widget> _parseTextWithFormatting(String text, double screenWidth, String context) {
    List<Widget> widgets = [];

    // تنظيف النص
    text = text
        .replaceAll('&quot;', '"')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&nbsp;', ' ')
        .trim();

    if (text.isEmpty) return widgets;

    // معالجة القوائم
    List<String> lines = text.split('\n');
    bool isBulletList = false;
    List<String> bullets = [];

    for (String line in lines) {
      String trimmed = line.trim();
      if (trimmed.startsWith('•') || trimmed.startsWith('-') || trimmed.startsWith('✅') ||
          (trimmed.startsWith('*') && trimmed.length > 1)) {
        isBulletList = true;
        String bulletText = trimmed.substring(1).trim();
        if (bulletText.isNotEmpty) {
          bullets.add(bulletText);
        }
      } else if (trimmed.isNotEmpty && !trimmed.startsWith('<') && !trimmed.contains('</')) {
        if (trimmed.endsWith(':') || trimmed.startsWith('للباقة') || trimmed.startsWith('وتشمل') ||
            trimmed.startsWith('تشمل') || trimmed.startsWith('مثل') || trimmed.startsWith('وتتولى') ||
            trimmed.startsWith('ويتم') || trimmed.startsWith('المواد') || trimmed.startsWith('الملابس') ||
            trimmed.startsWith('الأجهزة') || trimmed.startsWith('سداد') || trimmed.startsWith('الإيجارات') ||
            trimmed.startsWith('الأثاث') || trimmed.startsWith('الخدمات') || trimmed.startsWith('المساعدات')) {
          bullets.add(trimmed);
          isBulletList = true;
        } else if (!trimmed.contains('للباقة') && trimmed.isNotEmpty) {
          // نص عادي
          if (bullets.isNotEmpty) {
            widgets.add(_buildBulletList(bullets, screenWidth));
            bullets.clear();
            isBulletList = false;
          }
        }
      }
    }

    if (bullets.isNotEmpty) {
      widgets.add(_buildBulletList(bullets, screenWidth));
      bullets.clear();
      isBulletList = false;
    }

    // معالجة النصوص العادية مع التنسيق
    TextStyle baseStyle = TextStyle(
      fontSize: screenWidth * 0.03,
      color: Colors.black87,
      height: 1.6,
      fontFamily: 'Tajawal',
    );

    TextStyle boldStyle = TextStyle(
      fontSize: screenWidth * 0.03,
      fontWeight: FontWeight.bold,
      color: KprimaryColor,
      height: 1.6,
      fontFamily: 'Tajawal',
    );

    TextStyle heading1Style = TextStyle(
      fontSize: screenWidth * 0.045,
      fontWeight: FontWeight.bold,
      color: KprimaryColor,
      height: 1.6,
      fontFamily: 'Tajawal',
    );

    TextStyle heading2Style = TextStyle(
      fontSize: screenWidth * 0.04,
      fontWeight: FontWeight.bold,
      color: KprimaryColor,
      height: 1.6,
      fontFamily: 'Tajawal',
    );

    TextStyle heading3Style = TextStyle(
      fontSize: screenWidth * 0.035,
      fontWeight: FontWeight.bold,
      color: KprimaryColor,
      height: 1.6,
      fontFamily: 'Tajawal',
    );

    // البحث عن النصوص العريضة
    if (text.contains('**') || (text.contains('<strong>') && text.contains('</strong>'))) {
      List<TextSpan> spans = [];
      String remaining = text
          .replaceAll('<strong>', '**')
          .replaceAll('</strong>', '**');

      List<String> parts = remaining.split('**');

      for (int i = 0; i < parts.length; i++) {
        if (i % 2 == 1) {
          // نص عريض
          spans.add(TextSpan(text: parts[i], style: boldStyle));
        } else {
          // نص عادي
          spans.add(TextSpan(text: parts[i], style: baseStyle));
        }
      }

      widgets.add(Padding(
        padding: EdgeInsets.only(bottom: screenWidth * 0.02),
        child: RichText(
          textAlign: TextAlign.justify,
          text: TextSpan(children: spans),
        ),
      ));
    }
    // عناوين H1
    else if (context == 'h1' || text.startsWith('شروط وأحكام')) {
      widgets.add(Padding(
        padding: EdgeInsets.only(top: screenWidth * 0.02, bottom: screenWidth * 0.02),
        child: Text(
          text.replaceAll('<h1>', '').replaceAll('</h1>', ''),
          style: heading1Style,
          textAlign: TextAlign.center,
        ),
      ));
    }
    // عناوين H2
    else if (context == 'h2' || (text.contains('التعريفات') || text.contains('أولاً') || text.contains('ثانياً') ||
        text.contains('ثالثاً') || text.contains('رابعاً') || text.contains('خامساً') ||
        text.contains('سادساً') || text.contains('سابعاً') || text.contains('ثامناً') ||
        text.contains('سياسة الباقات') || text.contains('قبول الشروط') || text.contains('التسجيل والحساب') ||
        text.contains('استخدام المنصة') || text.contains('المنتجات والمعاملات') || text.contains('الشحن والتوصيل') ||
        text.contains('الإلغاء والاسترجاع') || text.contains('حقوق الملكية الفكرية') ||
        text.contains('التعديلات') || text.contains('تحديد المسؤولية') || text.contains('القانون المطابق') ||
        text.contains('تنظيم الدعم العيني') || text.contains('إخلاء المسؤولية'))) {
      widgets.add(Padding(
        padding: EdgeInsets.only(top: screenWidth * 0.03, bottom: screenWidth * 0.01),
        child: Text(
          text.replaceAll('<h2>', '').replaceAll('</h2>', ''),
          style: heading2Style,
          textAlign: TextAlign.justify,
        ),
      ));
    }
    // عناوين H3
    else if (context == 'h3') {
      widgets.add(Padding(
        padding: EdgeInsets.only(top: screenWidth * 0.025, bottom: screenWidth * 0.01),
        child: Text(
          text,
          style: heading3Style,
          textAlign: TextAlign.justify,
        ),
      ));
    }
    // نص عادي مع مسافات
    else if (text.trim().isNotEmpty && !isBulletList) {
      // إضافة مسافة قبل الفقرات الجديدة
      EdgeInsets padding = EdgeInsets.only(bottom: screenWidth * 0.015);

      // إذا كان النص يبدأ برقم أو نقطة
      if (text.startsWith(RegExp(r'^\d+\.')) || text.startsWith('•') || text.startsWith('-')) {
        padding = EdgeInsets.only(bottom: screenWidth * 0.01, left: screenWidth * 0.02);
      }

      widgets.add(Padding(
        padding: padding,
        child: Text(
          text,
          style: baseStyle,
          textAlign: TextAlign.justify,
        ),
      ));
    }

    return widgets;
  }

  Widget _buildBulletList(List<String> items, double screenWidth) {
    return Padding(
      padding: EdgeInsets.only(bottom: screenWidth * 0.02, left: screenWidth * 0.02),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: items.map((item) {
          String cleanItem = item
              .replaceAll('<p>', '')
              .replaceAll('</p>', '')
              .replaceAll('<strong>', '')
              .replaceAll('</strong>', '')
              .trim();

          return Padding(
            padding: EdgeInsets.symmetric(vertical: screenWidth * 0.008),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '• ',
                  style: TextStyle(
                    fontSize: screenWidth * 0.03,
                    fontWeight: FontWeight.bold,
                    color: KprimaryColor,
                    height: 1.6,
                    fontFamily: 'Tajawal',
                  ),
                ),
                Expanded(
                  child: Text(
                    cleanItem,
                    style: TextStyle(
                      fontSize: screenWidth * 0.03,
                      color: Colors.black87,
                      height: 1.6,
                      fontFamily: 'Tajawal',
                    ),
                    textAlign: TextAlign.justify,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildShimmerLoading() {
    final screenWidth = MediaQuery.of(context).size.width;

    return ListView.builder(
      padding: EdgeInsets.all(screenWidth * 0.04),
      itemCount: 10,
      itemBuilder: (context, index) {
        return Padding(
          padding: EdgeInsets.only(bottom: screenWidth * 0.03),
          child: Container(
            width: double.infinity,
            height: screenWidth * 0.12,
            decoration: BoxDecoration(
              color: Colors.grey.shade300,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        );
      },
    );
  }

  Widget _buildErrorWidget() {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;

    return Center(
      child: Padding(
        padding: EdgeInsets.all(screenWidth * 0.04),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: screenWidth * 0.15,
              color: Colors.red.shade300,
            ),
            SizedBox(height: screenHeight * 0.02),
            Text(
              _errorMessage,
              style: TextStyle(
                fontSize: screenWidth * 0.04,
                color: Colors.grey.shade700,
                fontFamily: 'Tajawal',
              ),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: screenHeight * 0.03),
            ElevatedButton(
              onPressed: _loadTermsConditions,
              style: ElevatedButton.styleFrom(
                backgroundColor: KprimaryColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: screenWidth * 0.08,
                  vertical: screenHeight * 0.015,
                ),
              ),
              child: Text(
                S.of(context).tryAgain,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: screenWidth * 0.035,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Tajawal',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;

    return Scaffold(
      backgroundColor: const Color(0xfffafafa),
      appBar: CustomAppBar(title: S.of(context).TermsandConditions),
      body: _isLoading
          ? _buildShimmerLoading()
          : _hasError
          ? _buildErrorWidget()
          : SingleChildScrollView(
        padding: EdgeInsets.all(screenWidth * 0.04),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: _parseHtmlContent(_termsHtml, screenWidth),
        ),
      ),
    );
  }
}