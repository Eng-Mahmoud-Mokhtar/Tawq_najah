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

class SignUpSeller extends StatefulWidget {
  final Map<String, dynamic>? savedData;
  final String? errorFieldToFocus;

  const SignUpSeller({super.key, this.savedData, this.errorFieldToFocus});

  @override
  State<SignUpSeller> createState() => _SignUpSellerState();
}

class _SignUpSellerState extends State<SignUpSeller> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _countryController = TextEditingController();
  final TextEditingController _cityController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _referralCodeController = TextEditingController();

  bool _obscurePassword = true;
  String _selectedCountryCode = '+20';
  bool _isCountryCodeSelected = true;
  Map<String, String> _fieldErrors = {};
  Map<String, dynamic>? _savedCompleteData;

  @override
  void initState() {
    super.initState();
    _selectedCountryCode = '+20';
    _isCountryCodeSelected = true;
    if (widget.savedData != null) {
      _nameController.text = widget.savedData?['name']?.toString() ?? '';
      _emailController.text = widget.savedData?['email']?.toString() ?? '';
      _passwordController.text = widget.savedData?['password']?.toString() ?? '';
      _selectedCountryCode = widget.savedData?['code_phone']?.toString() ?? '+20';
      _phoneController.text = widget.savedData?['phone']?.toString() ?? '';
      _countryController.text = widget.savedData?['country']?.toString() ?? '';
      _cityController.text = widget.savedData?['city']?.toString() ?? '';
      _addressController.text = widget.savedData?['location']?.toString() ?? '';
      _referralCodeController.text = widget.savedData?['referral_code']?.toString() ?? '';
    }

    if (widget.errorFieldToFocus != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => setState(() => _fieldErrors[widget.errorFieldToFocus!] = ''));
    }
  }

  Future<void> _validateAndNavigate() async {
    final s = S.of(context);
    _fieldErrors.clear();

    if (_nameController.text.trim().isEmpty) {
      _fieldErrors['name'] = s.nameRequired;
    } else if (_nameController.text.trim().length < 3) {
      _fieldErrors['name'] = s.nameMinLength;
    }

    if (_emailController.text.trim().isEmpty) {
      _fieldErrors['email'] = s.emailRequired;
    } else if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(_emailController.text.trim())) {
      _fieldErrors['email'] = s.emailInvalid;
    }

    if (_passwordController.text.isEmpty) {
      _fieldErrors['password'] = s.passwordRequired;
    } else if (_passwordController.text.length < 6) {
      _fieldErrors['password'] = s.passwordLength;
    }

    if (_selectedCountryCode.isEmpty) {
      _fieldErrors['code_phone'] = s.countryCodeRequired;
    }

    if (_phoneController.text.trim().isEmpty) {
      _fieldErrors['phone'] = s.phoneRequired;
    } else if (!RegExp(r'^[0-9]{7,15}$').hasMatch(_phoneController.text.trim())) {
      _fieldErrors['phone'] = s.invalidPhone;
    }

    if (_countryController.text.trim().isEmpty) {
      _fieldErrors['country'] = s.countryRequired;
    }

    if (_cityController.text.trim().isEmpty) {
      _fieldErrors['city'] = s.cityRequired;
    }

    if (_addressController.text.trim().isEmpty) {
      _fieldErrors['location'] = s.locationRequired;
    }

    if (_fieldErrors.isEmpty) {
      final basicInfo = {
        'name': _nameController.text.trim(),
        'username': _nameController.text.trim(),
        'email': _emailController.text.trim(),
        'password': _passwordController.text,
        'code_phone': _selectedCountryCode,
        'phone': _phoneController.text.trim(),
        'country': _countryController.text.trim(),
        'city': _cityController.text.trim(),
        'location': _addressController.text.trim(),
        'referral_code': _referralCodeController.text.trim(),
      };

      final result = await Navigator.push<Map<String, dynamic>?>(
        context,
        MaterialPageRoute(builder: (context) => SellerCompleteSignUp(basicInfo: basicInfo, previousFieldErrors: _fieldErrors, savedData: _savedCompleteData)),
      );

      if (result != null) setState(() => _savedCompleteData = result);
    } else {
      setState(() {});
    }
  }

  Widget _buildField(String label, String hint, {TextInputType? type, TextEditingController? controller, bool obscureText = false, Widget? suffixIcon, String? errorKey}) {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: KprimaryText, fontSize: screenWidth * 0.035, fontWeight: FontWeight.bold)),
        SizedBox(height: screenHeight * 0.01),
        SizedBox(
          height: screenWidth * 0.12,
          child: DecoratedBox(
            decoration: BoxDecoration(color: const Color(0xffFAFAFA), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xffE9E9E9))),
            child: TextField(
              controller: controller,
              obscureText: obscureText,
              keyboardType: type,
              onChanged: (value) { if (errorKey != null && _fieldErrors.containsKey(errorKey)) setState(() => _fieldErrors.remove(errorKey)); },
              style: TextStyle(fontSize: screenWidth * 0.03, color: KprimaryText, fontWeight: FontWeight.bold),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: TextStyle(fontSize: screenWidth * 0.03, fontWeight: FontWeight.bold, color: Colors.grey.shade600),
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: screenWidth * 0.035, horizontal: screenWidth * 0.035),
                suffixIcon: suffixIcon,
              ),
            ),
          ),
        ),
        if (errorKey != null && _fieldErrors.containsKey(errorKey))
          Padding(padding: const EdgeInsets.only(top: 4.0), child: Text(_fieldErrors[errorKey]!, style: TextStyle(color: const Color(0xffDD0C0C), fontSize: screenWidth * 0.03))),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final screenHeight = MediaQuery.of(context).size.height;
    final screenWidth = MediaQuery.of(context).size.width;

    return Scaffold(
      backgroundColor: SecoundColor,
      body: Stack(
        children: [
          Padding(
            padding: EdgeInsets.all(screenWidth * 0.04),
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(height: screenHeight * 0.1),
                        Center(child: Image.asset(KprimaryImage, width: screenWidth * 0.5, height: screenHeight * 0.15, fit: BoxFit.contain)),
                        SizedBox(height: screenHeight * 0.05),
                        _buildField(s.FullName, s.FullName, controller: _nameController, errorKey: 'name'),
                        SizedBox(height: screenHeight * 0.02),
                        PhoneFieldWidget(
                          screenWidth: screenWidth,
                          screenHeight: screenHeight,
                          phoneController: _phoneController,
                          selectedCountryCode: _selectedCountryCode,
                          isCountryCodeSelected: _isCountryCodeSelected,
                          onCountryCodeChanged: (code) { setState(() { _selectedCountryCode = code; _isCountryCodeSelected = true; _fieldErrors.remove('code_phone'); }); },
                          errors: _fieldErrors,
                        ),
                        SizedBox(height: screenHeight * 0.02),
                        _buildField(s.email, s.email, controller: _emailController, type: TextInputType.emailAddress, errorKey: 'email'),
                        SizedBox(height: screenHeight * 0.02),
                        _buildField(s.password, s.password, controller: _passwordController, obscureText: _obscurePassword, errorKey: 'password',
                            suffixIcon: IconButton(icon: Icon(_obscurePassword ? Icons.visibility_off : Icons.visibility, color: Colors.grey.shade600, size: screenWidth * 0.05), onPressed: () => setState(() => _obscurePassword = !_obscurePassword))),
                        SizedBox(height: screenHeight * 0.02),
                        Text(S.of(context).ReferralCode, style: TextStyle(color: KprimaryText, fontSize: screenWidth * 0.035, fontWeight: FontWeight.bold)),
                        SizedBox(height: screenHeight * 0.01),
                        SizedBox(
                          height: screenWidth * 0.12,
                          child: DecoratedBox(
                            decoration: BoxDecoration(color: const Color(0xffFAFAFA), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xffE9E9E9))),
                            child: TextField(
                              controller: _referralCodeController,
                              style: TextStyle(fontSize: screenWidth * 0.03, color: KprimaryText, fontWeight: FontWeight.bold),
                              decoration: InputDecoration(
                                hintStyle: TextStyle(fontSize: screenWidth * 0.03, fontWeight: FontWeight.bold, color: Colors.grey.shade600),
                                hintText: "#######", border: InputBorder.none,
                                contentPadding: EdgeInsets.symmetric(vertical: screenWidth * 0.035, horizontal: screenWidth * 0.035),
                              ),
                              keyboardType: TextInputType.text,
                            ),
                          ),
                        ),
                        SizedBox(height: screenHeight * 0.02),
                        Row(
                          children: [
                            Expanded(child: _buildField(s.Country, s.Country, controller: _countryController, errorKey: 'country')),
                            SizedBox(width: screenWidth * 0.04),
                            Expanded(child: _buildField(s.City, s.City, controller: _cityController, errorKey: 'city')),
                          ],
                        ),
                        SizedBox(height: screenHeight * 0.02),
                        _buildField(s.location, s.location, controller: _addressController, errorKey: 'location'),
                        SizedBox(height: screenHeight * 0.02),
                        SizedBox(
                          width: double.infinity, height: screenWidth * 0.12,
                          child: ElevatedButton(
                            onPressed: _validateAndNavigate,
                            style: ElevatedButton.styleFrom(backgroundColor: KprimaryColor, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                            child: Text(s.Next, style: TextStyle(color: Colors.white, fontSize: screenWidth * 0.03, fontWeight: FontWeight.bold)),
                          ),
                        ),
                        SizedBox(height: screenHeight * 0.03),
                        const AlreadyHaveAccount(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: screenHeight * 0.01,
            child: SafeArea(
              child: IconButton(
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.arrow_back_ios_new, color: KprimaryText, size: screenHeight * 0.03),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
