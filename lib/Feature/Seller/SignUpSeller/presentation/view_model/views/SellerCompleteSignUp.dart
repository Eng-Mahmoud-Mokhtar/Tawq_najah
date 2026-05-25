import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:tawqalnajah/Feature/Seller/SignUpSeller/presentation/view_model/views/widgets/PaymentWebView.dart';
import 'package:tawqalnajah/core/utiles/colors.dart';
import 'package:tawqalnajah/generated/l10n.dart';
import '../../../../../../Core/utiles/Images.dart';
import '../../../../../Auth/presentation/login.dart';
import '../SellerCompleteRegisterCubit.dart';

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:tawqalnajah/core/utiles/colors.dart';
import 'package:tawqalnajah/generated/l10n.dart';
import '../../../../../../Core/Widgets/alreadyHaveAccount.dart';
import '../../../../../../Core/utiles/Images.dart';
import '../../../../../Buyer/SignUpBuyer/presentation/view_model/views/widgets/phone_field.dart';
import 'SellerCompleteSignUp.dart';

class SellerCompleteSignUp extends StatefulWidget {
  final Map<String, dynamic> basicInfo;
  final Map<String, String>? previousFieldErrors;
  final Map<String, dynamic>? savedData;

  const SellerCompleteSignUp({super.key, required this.basicInfo, this.previousFieldErrors, this.savedData});

  @override
  State<SellerCompleteSignUp> createState() => _SellerCompleteSignUpState();
}

class _SellerCompleteSignUpState extends State<SellerCompleteSignUp> {
  String? _selectedActivityCode;
  Uint8List? _commercialRegisterBytes;
  String? _commercialRegisterFilePath;
  String? _commercialRegisterFileName;

  final TextEditingController _branchesCountController = TextEditingController();
  final TextEditingController _areaController = TextEditingController();
  final TextEditingController _periodController = TextEditingController();
  final TextEditingController _socialLinkController = TextEditingController();

  final List<TextEditingController> _branchLocationControllers = [];
  final List<Map<String, dynamic>> _socialLinks = [];

  final ScrollController _scrollController = ScrollController();

  Map<String, String> _fieldErrors = {};
  SellerCompleteRegisterCubit? _cubit;
  StreamSubscription? _cubitSubscription;

  bool _isSubmitting = false;

  Map<String, dynamic>? _detectPlatform(String url) {
    if (url.contains('facebook') || url.contains('fb.com')) {
      return {'type': 'Facebook', 'icon': FontAwesomeIcons.facebook, 'color': const Color(0xFF1877F2)};
    } else if (url.contains('instagram') || url.contains('instagr.am')) {
      return {'type': 'Instagram', 'icon': FontAwesomeIcons.instagram, 'color': const Color(0xFF833AB4)};
    } else if (url.contains('whatsapp') || url.contains('wa.me')) {
      return {'type': 'WhatsApp', 'icon': FontAwesomeIcons.whatsapp, 'color': const Color(0xFF25D366)};
    } else if (url.contains('snapchat')) {
      return {'type': 'Snapchat', 'icon': FontAwesomeIcons.snapchat, 'color': Colors.amber[700]!};
    }
    return null;
  }

  Map<String, String> _activityMap(S s) => {
    'fashion': s.fashion, 'electronics': s.electronics, 'health': s.health,
    'toys': s.toys, 'furniture': s.furniture, 'kitchen': s.kitchen,
    'books': s.books, 'other': s.otherCategory,
  };

  String? _codeFromLabel(String? label, S s) {
    if (label == null || label.isEmpty) return null;
    final map = _activityMap(s);
    try {
      return map.entries.firstWhere((e) => e.value.toLowerCase().trim() == label.toLowerCase().trim()).key;
    } catch (_) {
      final lower = label.toLowerCase().trim();
      const candidates = ['fashion', 'electronics', 'health', 'toys', 'furniture', 'kitchen', 'books', 'other'];
      return candidates.contains(lower) ? lower : null;
    }
  }

  @override
  void initState() {
    super.initState();
    _periodController.text = '3';
    _branchesCountController.text = '1';
    _branchesCountController.addListener(_updateBranches);
    if (_branchLocationControllers.isEmpty) _branchLocationControllers.add(TextEditingController());
    if (widget.previousFieldErrors != null && widget.previousFieldErrors!.isNotEmpty) _fieldErrors = Map.from(widget.previousFieldErrors!);

    if (widget.savedData != null) {
      final saved = widget.savedData!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final s = S.of(context);
        final savedAct = saved['activity_type']?.toString();
        _selectedActivityCode = _codeFromLabel(savedAct, s) ?? savedAct;
        setState(() {});
      });
      _branchesCountController.text = (saved['count_branches']?.toString().isNotEmpty == true) ? saved['count_branches'].toString() : _branchesCountController.text;
      _areaController.text = (saved['area']?.toString().isNotEmpty == true) ? saved['area'].toString() : _areaController.text;
      _periodController.text = (saved['period']?.toString().isNotEmpty == true) ? saved['period'].toString() : _periodController.text;

      if (saved['branches'] is List) {
        final branches = (saved['branches'] as List);
        final locations = <String>[];
        for (final b in branches) {
          if (b is Map) { final loc = (b['location'] ?? '').toString(); if (loc.isNotEmpty) locations.add(loc); }
          else if (b is String) { final loc = b.toString(); if (loc.isNotEmpty) locations.add(loc); }
        }
        if (locations.isNotEmpty) {
          while (_branchLocationControllers.length < locations.length) _branchLocationControllers.add(TextEditingController());
          while (_branchLocationControllers.length > locations.length) _branchLocationControllers.removeLast();
          for (int i = 0; i < locations.length; i++) _branchLocationControllers[i].text = locations[i];
        }
      }

      if (saved['social_links'] is List) {
        final links = (saved['social_links'] as List).whereType<Map<String, dynamic>>().toList();
        _socialLinks.clear();
        for (final link in links) {
          final url = link['url']?.toString() ?? '';
          if (url.isNotEmpty) {
            final platform = _detectPlatform(url);
            _socialLinks.add({'url': url, 'icon': platform?['icon'] ?? Icons.link, 'color': platform?['color'] ?? Colors.grey, 'type': platform?['type'] ?? (link['type'] ?? '')});
          }
        }
      }
      if (saved['commercial_register']?.toString().isNotEmpty == true) _commercialRegisterFileName = saved['commercial_register'].toString();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateBranches());
  }

  @override
  void dispose() {
    _branchesCountController.removeListener(_updateBranches);
    _branchesCountController.dispose();
    _areaController.dispose();
    _periodController.dispose();
    _socialLinkController.dispose();
    _scrollController.dispose();
    _cubitSubscription?.cancel();
    _cubit?.close();
    for (final c in _branchLocationControllers) c.dispose();
    super.dispose();
  }

  void _updateBranches() {
    if (!mounted) return;
    int count = int.tryParse(_branchesCountController.text) ?? 1;
    if (count < 1) { count = 1; _branchesCountController.text = '1'; }
    if (count > _branchLocationControllers.length) {
      for (int i = _branchLocationControllers.length; i < count; i++) _branchLocationControllers.add(TextEditingController());
    } else if (count < _branchLocationControllers.length) {
      for (int i = _branchLocationControllers.length - 1; i >= count; i--) _branchLocationControllers.removeAt(i);
    }
    if (mounted) setState(() {});
  }

  Future<void> _pickCommercialRegisterFile() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
        allowMultiple: false,
        withData: true,
      );
      if (result != null && result.files.isNotEmpty) {
        final PlatformFile file = result.files.first;
        setState(() {
          _commercialRegisterFileName = file.name;
          if (kIsWeb) {
            _commercialRegisterBytes = file.bytes;
            _commercialRegisterFilePath = null;
          } else {
            _commercialRegisterBytes = null;
            _commercialRegisterFilePath = file.path;
          }
        });
      }
    } catch (e) {}
  }

  String _truncateFileName(String fileName, int maxLength) {
    if (fileName.length <= maxLength) return fileName;
    final extension = fileName.contains('.')
        ? fileName.substring(fileName.lastIndexOf('.'))
        : '';
    final nameWithoutExt = fileName.substring(0, fileName.length - extension.length);
    final availableLength = maxLength - extension.length - 3;
    if (availableLength <= 0) return '...$extension';
    final truncatedName = nameWithoutExt.substring(0, availableLength);
    return '$truncatedName...$extension';
  }

  Widget _buildField(String label, String hint, {TextInputType? type, String? suffix, TextEditingController? controller, Function(String)? onChanged, bool readOnly = false, String? errorKey}) {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    final hasError = errorKey != null && _fieldErrors.containsKey(errorKey);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: KprimaryText, fontSize: screenWidth * 0.035, fontWeight: FontWeight.bold)),
        SizedBox(height: screenHeight * 0.008),
        SizedBox(
          height: screenWidth * 0.12,
          child: DecoratedBox(
            decoration: BoxDecoration(color: readOnly ? Colors.grey.shade300 : const Color(0xffFAFAFA), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xffE9E9E9))),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    onChanged: (value) { if (onChanged != null) onChanged(value); if (hasError && value.isNotEmpty) setState(() => _fieldErrors.remove(errorKey!)); },
                    readOnly: readOnly,
                    keyboardType: type ?? TextInputType.text,
                    style: TextStyle(fontSize: screenWidth * 0.03, color: KprimaryText, fontWeight: FontWeight.bold),
                    decoration: InputDecoration(
                      hintText: hint,
                      hintStyle: TextStyle(fontSize: screenWidth * 0.03, fontWeight: FontWeight.bold, color: Colors.grey.shade600),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: screenWidth * 0.035, horizontal: screenWidth * 0.035),
                    ),
                  ),
                ),
                if (suffix != null) Padding(padding: EdgeInsets.symmetric(horizontal: screenWidth * 0.035), child: Text(suffix, style: TextStyle(color: Colors.grey.shade700, fontSize: screenWidth * 0.03, fontWeight: FontWeight.bold))),
              ],
            ),
          ),
        ),
        if (hasError) Padding(padding: const EdgeInsets.only(top: 4.0), child: Text(_fieldErrors[errorKey]!, style: TextStyle(color: const Color(0xffDD0C0C), fontSize: screenWidth * 0.03))),
      ],
    );
  }

  Widget _buildActivityDropdown({String? selectedValue, Function(String?)? onChanged}) {
    final s = S.of(context);
    final screenWidth = MediaQuery.of(context).size.width;
    final activityMap = _activityMap(s);
    final hasError = _fieldErrors.containsKey('activity_type');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.activityType, style: TextStyle(color: KprimaryText, fontSize: screenWidth * 0.035, fontWeight: FontWeight.bold)),
        SizedBox(height: 8),
        Container(
          height: screenWidth * 0.12,
          padding: EdgeInsets.symmetric(horizontal: screenWidth * 0.035, vertical: 4),
          decoration: BoxDecoration(color: const Color(0xffFAFAFA), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xffE9E9E9))),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: _selectedActivityCode,
              hint: Text(s.enterActivityType, style: TextStyle(fontSize: screenWidth * 0.03, color: Colors.grey.shade600, fontFamily: 'Tajawal')),
              isExpanded: true,
              icon: Icon(Icons.keyboard_arrow_down, color: Colors.grey, size: screenWidth * 0.05),
              dropdownColor: const Color(0xffFAFAFA),
              style: TextStyle(fontSize: screenWidth * 0.03, color: KprimaryText, fontWeight: FontWeight.bold, fontFamily: 'Tajawal'),
              items: activityMap.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
              onChanged: (value) {
                if (onChanged != null) onChanged(value);
                if (hasError && value != null) setState(() => _fieldErrors.remove('activity_type'));
                setState(() => _selectedActivityCode = value);
              },
            ),
          ),
        ),
        if (hasError) Padding(padding: const EdgeInsets.only(top: 4.0), child: Text(_fieldErrors['activity_type']!, style: TextStyle(color: const Color(0xffDD0C0C), fontSize: screenWidth * 0.03))),
      ],
    );
  }

  Widget _buildBranchLocationField(int index) {
    final s = S.of(context);
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    final String errorKey = 'branch_location_$index';
    final hasError = _fieldErrors.containsKey(errorKey);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${s.branch} ${index + 1}', style: TextStyle(color: KprimaryText, fontSize: screenWidth * 0.035, fontWeight: FontWeight.bold)),
        SizedBox(height: screenHeight * 0.008),
        SizedBox(
          height: screenWidth * 0.12,
          child: DecoratedBox(
            decoration: BoxDecoration(color: const Color(0xffFAFAFA), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xffE9E9E9))),
            child: TextField(
              controller: _branchLocationControllers[index],
              onChanged: (value) { if (hasError && value.isNotEmpty) setState(() => _fieldErrors.remove(errorKey)); },
              style: TextStyle(fontSize: screenWidth * 0.03, color: KprimaryText, fontWeight: FontWeight.bold),
              decoration: InputDecoration(
                hintText: s.enterBranchLocation,
                hintStyle: TextStyle(fontSize: screenWidth * 0.03, fontWeight: FontWeight.bold, color: Colors.grey.shade600),
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: screenWidth * 0.035, horizontal: screenWidth * 0.035),
              ),
            ),
          ),
        ),
        if (hasError) Padding(padding: const EdgeInsets.only(top: 4.0), child: Text(_fieldErrors[errorKey]!, style: const TextStyle(color: Color(0xffDD0C0C)))),
      ],
    );
  }

  void _validateAndSubmit() {
    final s = S.of(context);
    _fieldErrors.clear();
    if (_selectedActivityCode == null || _selectedActivityCode!.isEmpty) _fieldErrors['activity_type'] = s.pleaseSelectCategory;
    if (_branchesCountController.text.trim().isEmpty) _fieldErrors['count_branches'] = s.fieldRequired;
    else { final count = int.tryParse(_branchesCountController.text); if (count == null || count <= 0) _fieldErrors['count_branches'] = s.fieldRequired; }
    if (_areaController.text.trim().isEmpty) _fieldErrors['area'] = s.fieldRequired;
    else { final area = double.tryParse(_areaController.text); if (area == null || area <= 0) _fieldErrors['area'] = s.fieldRequired; }
    if (_periodController.text.trim().isEmpty) _fieldErrors['period'] = s.fieldRequired;
    else { final n = int.tryParse(_periodController.text.trim()); if (n == null || n <= 0) _fieldErrors['period'] = s.fieldRequired; }
    for (int i = 0; i < _branchLocationControllers.length; i++) { if (_branchLocationControllers[i].text.trim().isEmpty) _fieldErrors['branch_location_$i'] = s.fieldRequired; }
    setState(() { if (_fieldErrors.isEmpty) _submitData(); });
  }

  void _submitData() {
    final addresses = _branchLocationControllers.map((c) => c.text.trim()).where((v) => v.isNotEmpty).toList();
    final socialLinksForApi = _socialLinks.where((link) => link['url'] != null && (link['url'] as String).isNotEmpty && link['type'] != null && (link['type'] as String).isNotEmpty).map((link) => {'url': link['url'], 'type': link['type']}).toList();
    final completeData = {
      ...widget.basicInfo,
      'activity_type': _selectedActivityCode ?? '',
      'count_branches': _branchesCountController.text.trim(),
      'area': _areaController.text.trim(),
      'period': _periodController.text.trim(),
      'branches': addresses,
      'social_links': socialLinksForApi,
      'commercial_register': _commercialRegisterFileName ?? '',
    };
    _submitWithContext(completeData);
  }

  void _submitWithContext(Map<String, dynamic> completeData) {
    _cubitSubscription?.cancel();
    _cubit = SellerCompleteRegisterCubit(dio: Dio());
    _cubitSubscription = _cubit!.stream.listen((state) {
      setState(() => _isSubmitting = state.isLoading);

      if (state.isSuccess && _cubit!.lastResponseData != null) {
        final responseData = _cubit!.lastResponseData!;
        final paymentData = responseData['data'];
        print('=== Opening Payment with URL: ${paymentData?['checkout_url']}');

        if (paymentData != null && paymentData['checkout_url'] != null) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => PaymentWebView(
                checkoutUrl: paymentData['checkout_url'],
                clientSecret: paymentData['client_secret'],
                publicKey: paymentData['public_key'],
              ),
            ),
          );
        } else {
          _showSuccessDialog();
        }
      }

      if (state.shouldShowFinalDialog == true && (state.errors.isNotEmpty || state.serverError != null)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          // بناء رسالة الخطأ المفصلة
          String errorMessage = '';

          // إضافة خطأ السيرفر إذا وجد
          if (state.serverError != null && state.serverError!.isNotEmpty) {
            errorMessage = state.serverError!;
          }

          // إضافة أخطاء الحقول إذا وجدت
          if (state.errors.isNotEmpty) {
            if (errorMessage.isNotEmpty) errorMessage += '\n\n';

            // ترجمة أسماء الحقول لعرضها بشكل مفهوم للمستخدم
            final s = S.of(context);
            final Map<String, String> fieldNames = {
              'name': s.FullName,
              'email': s.email,
              'password': s.password,
              'phone': s.phoneNumber,
              'country': s.Country,
              'city': s.City,
              'location': s.location,
              'activity_type': s.activityType,
              'count_branches': s.branchesCount,
              'area': s.totalArea,
              'period': s.contractDuration,
              'commercial_register': s.uploadDocs,
            };

            // عرض أخطاء الحقل بشكل منظم
            final errorList = state.errors.entries.map((entry) {
              final fieldKey = entry.key;
              final fieldError = entry.value;
              final fieldName = fieldNames[fieldKey] ?? fieldKey;
              return '• $fieldName: $fieldError';
            }).join('\n');

            errorMessage += s.error ?? 'Validation errors:\n';
            errorMessage += errorList;

            // تحديث أخطاء الحقول في الواجهة
            setState(() => _fieldErrors = Map.from(state.errors));
          }

          // عرض الديالوج مع رسالة الخطأ المفصلة
          if (errorMessage.isNotEmpty) {
            _showErrorDialog(errorMessage);
          } else {
            // رسالة افتراضية إذا لم يتم العثور على أي خطأ محدد
            _showErrorDialog(S.of(context).error);
          }
        });
      }
    });
    _cubit!.registerSeller(completeData, context, commercialRegisterFilePath: _commercialRegisterFilePath, commercialRegisterBytes: _commercialRegisterBytes, commercialRegisterName: _commercialRegisterFileName);
  }

  // ==================== الدوال المحسنة لعرض الديالوجات ====================

  void _showSuccessDialog() {
    final s = S.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          title: Column(
            children: [
              const Icon(Icons.check_circle, color: Colors.green, size: 50),
              const SizedBox(height: 10),
              Text(s.successTitle, style: const TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          content: Text(s.registrationSuccess),
          actions: [
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: KprimaryColor),
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (context) => LoginScreen()), (route) => false);
                },
                child: Text(s.continueToLogin, style: const TextStyle(color: Colors.white)),
              ),
            ),
          ],
        ),
      );
    });
  }

  void _showErrorDialog(String message) {
    final s = S.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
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
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.failedTitle,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.red,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  message,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Colors.black87,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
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
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    const redButtonColor = Color(0xffDD0C0C);

    return Scaffold(
      backgroundColor: SecoundColor,
      body: Stack(
        children: [
          Padding(
            padding: EdgeInsets.all(screenWidth * 0.04),
            child: CustomScrollView(
              controller: _scrollController,
              slivers: [
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(height: screenHeight * 0.1),
                      Center(child: Image.asset(KprimaryImage, width: screenWidth * 0.5, height: screenHeight * 0.15, fit: BoxFit.contain)),
                      SizedBox(height: screenHeight * 0.05),
                      Row(
                        children: [
                          Expanded(child: _buildActivityDropdown(selectedValue: _selectedActivityCode, onChanged: (value) => setState(() => _selectedActivityCode = value))),
                          SizedBox(width: screenWidth * 0.03),
                          Expanded(child: _buildField(s.branchesCount, s.enterBranchesCount, type: TextInputType.number, controller: _branchesCountController, errorKey: 'count_branches', onChanged: (value) => _updateBranches())),
                        ],
                      ),
                      SizedBox(height: screenHeight * 0.02),
                      if (_branchLocationControllers.isNotEmpty)
                        Column(mainAxisSize: MainAxisSize.min, children: List.generate(_branchLocationControllers.length, (index) => Column(children: [_buildBranchLocationField(index), SizedBox(height: screenHeight * 0.02)]))),
                      Row(
                        children: [
                          Expanded(child: _buildField(s.totalArea, s.enterTotalArea, type: TextInputType.number, controller: _areaController, suffix: s.meters, errorKey: 'area')),
                          SizedBox(width: screenWidth * 0.03),
                          Expanded(child: _buildField(s.contractDuration, s.contractDuration, type: TextInputType.number, controller: _periodController, suffix: s.months, errorKey: 'period')),
                        ],
                      ),
                      SizedBox(height: screenHeight * 0.02),
                      Text(s.uploadDocs, style: TextStyle(color: KprimaryText, fontSize: screenWidth * 0.035, fontWeight: FontWeight.bold)),
                      SizedBox(height: screenHeight * 0.01),
                      SizedBox(
                        width: double.infinity, height: screenWidth * 0.12,
                        child: ElevatedButton(
                          onPressed: _pickCommercialRegisterFile,
                          style: ElevatedButton.styleFrom(backgroundColor: redButtonColor, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.cloud_upload_outlined, color: Colors.white, size: screenWidth * 0.05),
                              SizedBox(width: screenWidth * 0.02),
                              Flexible(
                                child: Text(
                                  _commercialRegisterFileName == null
                                      ? s.addFile
                                      : _truncateFileName(_commercialRegisterFileName!, 30),
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: screenWidth * 0.03,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(height: screenHeight * 0.02),
                      Text(s.socialLinks, style: TextStyle(color: KprimaryText, fontSize: screenWidth * 0.035, fontWeight: FontWeight.bold)),
                      SizedBox(height: screenHeight * 0.01),
                      Column(children: _socialLinks.map((link) => Container(
                        margin: EdgeInsets.only(bottom: screenHeight * 0.01),
                        padding: EdgeInsets.symmetric(horizontal: screenWidth * 0.03),
                        height: screenWidth * 0.12,
                        decoration: BoxDecoration(color: const Color(0xffFAFAFA), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xffE9E9E9))),
                        child: Row(
                          children: [
                            Icon(link['icon'] as IconData, color: link['color'] as Color),
                            SizedBox(width: screenWidth * 0.03),
                            Expanded(child: Text(link['url'] as String, style: TextStyle(fontWeight: FontWeight.bold, fontSize: screenWidth * 0.03, color: KprimaryText), overflow: TextOverflow.ellipsis)),
                            IconButton(onPressed: () => setState(() => _socialLinks.remove(link)), icon: const Icon(Icons.close, color: Color(0xffDD0C0C))),
                          ],
                        ),
                      )).toList()),
                      if (_socialLinks.length < 3)
                        SizedBox(
                          height: screenWidth * 0.12,
                          child: DecoratedBox(
                            decoration: BoxDecoration(color: const Color(0xffFAFAFA), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xffE9E9E9))),
                            child: TextField(
                              controller: _socialLinkController,
                              onSubmitted: (value) {
                                final platform = _detectPlatform(value.trim());
                                if (platform != null && value.trim().isNotEmpty) {
                                  setState(() {
                                    _socialLinks.add({'url': value.trim(), 'icon': platform['icon'], 'color': platform['color'], 'type': platform['type']});
                                    _socialLinkController.clear();
                                  });
                                }
                              },
                              style: TextStyle(fontSize: screenWidth * 0.03, color: KprimaryText, fontWeight: FontWeight.bold),
                              decoration: InputDecoration(
                                hintText: s.enterSocialLink,
                                hintStyle: TextStyle(fontSize: screenWidth * 0.03, fontWeight: FontWeight.bold, color: Colors.grey.shade600),
                                border: InputBorder.none,
                                contentPadding: EdgeInsets.symmetric(vertical: screenWidth * 0.035, horizontal: screenWidth * 0.035),
                              ),
                            ),
                          ),
                        ),
                      SizedBox(height: screenHeight * 0.03),
                      SizedBox(
                        width: double.infinity, height: screenWidth * 0.12,
                        child: ElevatedButton(
                          onPressed: _isSubmitting ? null : _validateAndSubmit,
                          style: ElevatedButton.styleFrom(backgroundColor: KprimaryColor, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                          child: _isSubmitting
                              ? Row(mainAxisAlignment: MainAxisAlignment.center, children: [SizedBox(width: screenWidth * 0.04, height: screenWidth * 0.04, child: const CircularProgressIndicator(strokeWidth: 2, color: Colors.white)), SizedBox(width: screenWidth * 0.02), Text(s.loading, style: TextStyle(color: Colors.white, fontSize: screenWidth * 0.03, fontWeight: FontWeight.bold))])
                              : Text(s.submitForReview, style: TextStyle(color: Colors.white, fontSize: screenWidth * 0.03, fontWeight: FontWeight.bold)),
                        ),
                      ),
                      SizedBox(height: screenHeight * 0.03),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: screenHeight * 0.01,
            child: SafeArea(
              child: IconButton(
                onPressed: () {
                  final currentData = {
                    'activity_type': _selectedActivityCode ?? '',
                    'count_branches': _branchesCountController.text.trim(),
                    'area': _areaController.text.trim(),
                    'period': _periodController.text.trim(),
                    'branches': _branchLocationControllers.map((c) => c.text.trim()).where((v) => v.isNotEmpty).toList(),
                    'social_links': _socialLinks.map((l) => {'url': l['url'], 'type': l['type']}).toList(),
                    'commercial_register': _commercialRegisterFileName ?? '',
                  };
                  Navigator.pop(context, currentData);
                },
                icon: Icon(Icons.arrow_back_ios_new, color: KprimaryText, size: screenHeight * 0.03),
              ),
            ),
          ),
        ],
      ),
    );
  }
}